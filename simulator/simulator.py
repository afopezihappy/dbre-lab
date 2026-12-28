"""Telemetry simulator. Commands: backfill, replay, verify.

  simulator.py backfill --days 21        past data, ends at midnight UTC today
  simulator.py replay --seconds 300      live data, one reading per device every 5 seconds
  simulator.py verify                    compares the database with what was sent

The power, voltage, temperature and sunlight values are real: NREL PVDAQ system 10, 21 days in
June 2015, one reading a minute. The fleet of 100 devices is invented: each device replays those
days with its own shift and size. Fault codes and firmware versions are invented too.

Every value is a pure function of device and time, so verify can work out what must be stored.
It sends duplicates and late readings on purpose, and leaves gaps where a device was off.
What was sent is remembered in a file on this machine, not on the database servers.
Needs SIM_PASSWORD.
"""
import argparse
import csv
import gzip
import io
import json
import os
import pathlib
import sys
import time
import zlib
from collections import defaultdict

import psycopg2

DEVICES = 100
DAY = 86400
STATE = pathlib.Path(os.environ.get("SIM_STATE", "/var/lib/simulator/sent.json"))
PROFILE = pathlib.Path(__file__).with_name("pvdaq_system10_2015-06.csv.gz")
FAULTS = ("over_temperature", "grid_frequency", "insulation", "fan")


def worth_retrying(error):
    """True when the same rows can succeed later: the connection broke or the server cannot write.

    psycopg2 reports a lost server as OperationalError, InterfaceError or plain DatabaseError,
    depending on where it notices. They have one thing in common: no SQLSTATE, because no server
    answered. An error with a SQLSTATE came from a server, so its code decides.
    """
    if error.pgcode is None:
        return type(error) in (psycopg2.DatabaseError, psycopg2.OperationalError, psycopg2.InterfaceError)
    # 08 connection, 57 shutting down or cancelled, 53 out of connections, 25006 now a replica
    return error.pgcode[:2] in ("08", "57", "53") or error.pgcode == "25006"


LOAD = """
CREATE TEMP TABLE batch (ts bigint, device_id int, w int, v real, t real, i real, status jsonb) ON COMMIT DROP;
"""
STORE = """
WITH stored AS (
  INSERT INTO telemetry.readings
  SELECT to_timestamp(ts), device_id, w, v, t, i, status::jsonb FROM batch
  ORDER BY device_id, ts
  ON CONFLICT (device_id, ts) DO NOTHING RETURNING device_id
), counts AS (SELECT device_id, count(*) AS n FROM stored GROUP BY 1),
received AS (SELECT device_id, max(ts) AS last_ts, count(*) AS n FROM batch GROUP BY 1)
INSERT INTO telemetry.ingest_checkpoint AS c
SELECT r.device_id, to_timestamp(r.last_ts), r.n, coalesce(s.n, 0)
FROM received r LEFT JOIN counts s USING (device_id) ORDER BY r.device_id
ON CONFLICT (device_id) DO UPDATE SET last_ts = greatest(c.last_ts, excluded.last_ts),
  received = c.received + excluded.received, stored = c.stored + excluded.stored
"""
# Small live batches travel as one JSON value. A new temporary table each time would make every batch
# a new statement in pg_stat_statements, and push the useful ones out of it.
COLUMNS = ("ts", "device_id", "w", "v", "t", "i", "status")
STORE_JSON = STORE.replace("WITH stored", """WITH batch AS (
  SELECT * FROM json_to_recordset(%s) AS b(ts bigint, device_id int, w int, v real, t real, i real, status text)
), stored""", 1)


def load_profile():
    days = defaultdict(dict)
    with gzip.open(PROFILE, "rt") as f:
        for r in csv.DictReader(f):
            days[int(r["day"])][int(r["minute"])] = tuple(
                float(r[k]) for k in ("ac_power_w", "ac_voltage_v", "inverter_temp_c", "irradiance_wm2"))
    return [days[d] for d in sorted(days)]


def pick(*parts):
    """A number from 0 to 9999 that is always the same for the same input."""
    return zlib.crc32(":".join(map(str, parts)).encode()) % 10000


def reading(profile, device, ts):
    """The reading of one device at one time, or None when the device was off."""
    day, second = divmod(ts, DAY)
    minute = second // 60
    if pick("off", device, day) < 200:  # about 2% of device days have a 90 minute gap
        start = pick("start", device, day) % 1350
        if start <= minute < start + 90:
            return None
    source = profile[(day + device) % len(profile)].get(minute)
    if source is None:  # the original data has a gap here too
        return None
    size = 0.7 + pick("size", device) / 10000 * 0.6
    watts = round(source[0] * size)
    status = {"state": "producing" if watts > 0 else "idle", "fw": f"3.{device % 4}.{device % 7}"}
    if pick("fault", device, ts) < 30:  # 0.3%
        status.update(state="fault", fault=FAULTS[pick("code", device, ts) % 4])
    return (ts, device, watts, source[1], source[2], source[3], json.dumps(status))


def connect():
    direct = os.environ.get("SIM_DSN")
    if direct:
        return psycopg2.connect(direct)
    return psycopg2.connect(
        host=options.hosts, port=6432, dbname="telemetry", user=os.environ.get("SIM_USER", "simulator"), password=os.environ["SIM_PASSWORD"],
        sslmode="verify-full", sslrootcert="/etc/pki/dbre-lab-ca.crt", target_session_attrs="read-write",
        connect_timeout=2, tcp_user_timeout=5000, keepalives_idle=1, keepalives_interval=1, keepalives_count=3)


def send(conn, rows):
    """One transaction, so it works through transaction pooling. Large batches use COPY."""
    if len(rows) <= 1000:
        with conn, conn.cursor() as cur:
            cur.execute(STORE_JSON, (json.dumps([dict(zip(COLUMNS, r)) for r in rows]),))
        return
    text = io.StringIO()
    csv.writer(text).writerows(rows)
    text.seek(0)
    with conn, conn.cursor() as cur:
        cur.execute(LOAD)
        cur.copy_expert("COPY batch FROM STDIN WITH (FORMAT csv)", text)
        cur.execute(STORE)


def send_until_confirmed(conn, rows):
    """Sends again after an error. A repeat is harmless, because duplicates are dropped."""
    errors, first = 0, time.monotonic()
    while True:
        try:
            if conn is None or conn.closed:
                conn = connect()
            send(conn, rows)
            return conn, errors, time.monotonic() - first
        except psycopg2.Error as e:
            if not worth_retrying(e):
                raise
            errors += 1
            if errors == 1:
                print(f"  {time.strftime('%H:%M:%S', time.gmtime())} retrying: {str(e).strip().splitlines()[-1][-90:]}", flush=True)
            if conn is not None:
                conn.close()
            conn = None
            time.sleep(0.5)


def connect_when_ready(seconds=90):
    end = time.monotonic() + seconds
    while True:
        try:
            return connect()
        except psycopg2.Error as e:
            if not worth_retrying(e) or time.monotonic() > end:
                raise
            time.sleep(1)


def remember(start, end, step):
    ranges = json.loads(STATE.read_text()) if STATE.exists() else []
    # The end of a running replay moves, so replace its earlier entry.
    ranges = [r for r in ranges if (r[0], r[2]) != (start, step)] + [[start, end, step]]
    STATE.parent.mkdir(parents=True, exist_ok=True)
    STATE.write_text(json.dumps(ranges))


def backfill(args):
    profile, conn, late = load_profile(), None, []
    end = int(time.time()) // DAY * DAY
    start, sent, began = end - args.days * DAY, 0, time.monotonic()
    remember(start, end, 60)
    for day in range(start, end, DAY):
        for first in range(1, DEVICES + 1, 10):
            rows = [r for d in range(first, first + 10) for ts in range(day, day + DAY, 60)
                    if (r := reading(profile, d, ts))]
            now = [r for r in rows if pick("late", r[1], r[0]) >= 300]  # 3% arrive later
            late += [r for r in rows if pick("late", r[1], r[0]) < 300]
            now += [r for r in now if pick("twice", r[1], r[0]) < 200]  # 2% are sent twice
            conn, _, _ = send_until_confirmed(conn, now)
            sent += len(now)
        if len(late) > 20000 or day == end - DAY:  # late readings, a few days behind, 10% of them twice
            late += late[::10]
            conn, _, _ = send_until_confirmed(conn, late)
            sent, late = sent + len(late), []
    took = time.monotonic() - began
    print(f"sent {sent} readings in {took:.0f} s, {sent / took:.0f} a second")


def replay(args):
    profile, conn, sent, errors, longest = load_profile(), None, 0, 0, 0.0
    first = ts = (int(time.time()) // 5 + 1) * 5
    while ts < first + args.seconds:
        time.sleep(max(0.0, ts - time.time()))
        rows = [r for d in range(1, DEVICES + 1) if (r := reading(profile, d, ts))]
        rows += rows[::20]  # 5% are sent twice
        conn, failed, took = send_until_confirmed(conn, rows)
        remember(first, ts + 5, 5)
        errors, longest, sent, ts = errors + failed, max(longest, took), sent + len(rows), ts + 5
    print(f"sent {sent} readings, failed tries {errors}, slowest confirmed batch {longest:.1f} s")


def verify(args):
    profile, bad, total = load_profile(), 0, 0
    conn = connect_when_ready()
    for start, end, step in json.loads(STATE.read_text()):
        with conn, conn.cursor() as cur:
            cur.execute("""SELECT device_id, count(*), count(DISTINCT ts), sum(extract(epoch FROM ts))::bigint, sum(ac_power_w)
                           FROM telemetry.readings WHERE ts >= to_timestamp(%s) AND ts < to_timestamp(%s) GROUP BY 1""", (start, end))
            found = {r[0]: r[1:] for r in cur}
        missing = duplicate = different = 0
        for d in range(1, DEVICES + 1):
            rows = [r for ts in range(start, end, step) if (r := reading(profile, d, ts))]
            n, unique, times, watts = found.get(d, (0, 0, 0, 0))
            missing += max(0, len(rows) - unique)
            duplicate += n - unique
            if (unique, times, watts) != (len(rows), sum(r[0] for r in rows), sum(r[2] for r in rows)):
                different += 1
            total += len(rows)
        print(f"{time.strftime('%Y-%m-%d %H:%M', time.gmtime(start))} to {time.strftime('%Y-%m-%d %H:%M', time.gmtime(end))}: "
              f"missing={missing} duplicate={duplicate} devices that differ={different}")
        bad += missing + duplicate + different
    print(f"expected {total} readings. RESULT: {'PASS' if not bad else 'FAIL'}")
    sys.exit(bool(bad))


def main():
    global options
    options = read_options()
    {"backfill": backfill, "replay": replay, "verify": verify}[options.command](options)


def read_options():
    parser = argparse.ArgumentParser()
    parser.add_argument("command", choices=["backfill", "replay", "verify"])
    parser.add_argument("--hosts", default="pg1,pg2,pg3")
    parser.add_argument("--days", type=int, default=21)
    parser.add_argument("--seconds", type=int, default=60)
    return parser.parse_args()


if __name__ == "__main__":
    main()
