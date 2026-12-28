"""A site goes offline, comes back and sends everything late and partly twice. Are the totals right?

  late_site.py --days 5 --twice 10              one run
  late_site.py --matrix --out reports/x         all runs, three at a time

Each run has its own new database. Site 1 comes back while the old policies are in place, then migration V14
is applied, then site 2 comes back. "Before" is site 1 before V14, "repaired" the same site after it, and
"after" is site 2, which never knew the old policies. The jobs are the real policies, started by run_job().
"""
import argparse
import concurrent.futures
import contextlib
import csv
import json
import os
import pathlib
import sys
import tempfile
import time

from lab import Lab, ROOT

sys.path.insert(0, str(ROOT / "simulator"))
import simulator  # noqa: E402

HISTORY = 21
SITES = 4
MATRIX = [(1, 0), (2, 10), (3, 5), (4, 0), (5, 0), (5, 10), (5, 50), (7, 5), (8, 10), (10, 5), (12, 20), (14, 10)]


def devices(site):
    return range(site * 10 - 9, site * 10 + 1)


def make_readings(path):
    """One reading a minute for all devices, up to the last full hour."""
    profile, end = simulator.load_profile(), int(time.time()) // 3600 * 3600
    with open(path, "w", newline="") as f:
        out = csv.writer(f)
        for device in range(1, SITES * 10 + 1):
            for ts in range(end - HISTORY * 86400, end, 60):
                if row := simulator.reading(profile, device, ts):
                    out.writerow(row)
    return end


def run_policies(cur, expected):
    """Starts each refresh policy once, the 5 minute totals first, because the hourly totals read them."""
    cur.execute("""SELECT job_id FROM timescaledb_information.jobs WHERE proc_name = 'policy_refresh_continuous_aggregate'
                   ORDER BY hypertable_name = 'readings_1h', job_id""")
    jobs = [r[0] for r in cur.fetchall()]
    if len(jobs) != expected:  # a run without jobs would look like a very bad result
        raise RuntimeError(f"found {len(jobs)} refresh policies, expected {expected}")
    began = time.monotonic()
    for job in jobs:
        cur.execute("CALL run_job(%s)", (job,))
    return time.monotonic() - began


def gap(cur, site):
    cur.execute("""SELECT sum(hours_wrong)::int, sum(readings_missing)::int, sum(raw_kwh)::float, sum(shown_kwh)::float
                   FROM monitor.aggregate_gap('30 days') WHERE device_id = ANY (%s)""", (list(devices(site)),))
    hours, readings, raw, shown = cur.fetchone()
    return {"hours_wrong": hours, "readings_missing": readings, "raw_kwh": round(raw, 2), "shown_kwh": round(shown, 2),
            "off_percent": round((shown - raw) / raw * 100, 2)}


def size(cur):
    cur.execute("SELECT pg_size_bytes(pg_size_pretty(hypertable_size('telemetry.readings')))")
    return cur.fetchone()[0]



def reconnect(lab, cur, rows, site, twice):
    """Sends the whole outage through the simulator's own code, oldest first, in batches of 5000."""
    mine = [r for r in rows if r[1] in devices(site)]
    mine.sort(key=lambda r: r[0])
    sent, conn = 0, lab.connect("simulator")
    conn.autocommit = False
    cur.execute("SELECT count(*) FROM telemetry.readings")
    had, began = cur.fetchone()[0], time.monotonic()
    for i in range(0, len(mine), 5000):
        batch = mine[i:i + 5000]
        batch = batch + [r for r in batch if simulator.pick("again", r[1], r[0]) < twice * 100]
        simulator.send(conn, batch)
        sent += len(batch)
    took = time.monotonic() - began
    conn.close()
    cur.execute("SELECT count(*) FROM telemetry.readings")
    stored = cur.fetchone()[0] - had
    if stored != len(mine):
        raise RuntimeError(f"stored {stored} of {len(mine)} different readings")
    return {"sent": sent, "stored": stored, "seconds": round(took, 1)}


def simulate(path, end, days, twice, name):
    with Lab(name) as lab:
        lab.flyway("-target=13", "migrate")
        cut = end - days * 86400
        kept, late = [], []
        with open(path) as f:
            for r in csv.reader(f):
                row = (int(r[0]), int(r[1]), int(r[2]), float(r[3]), float(r[4]), float(r[5]), r[6])
                (late if row[1] <= 20 and row[0] >= cut else kept).append(row)
        conn = lab.connect("simulator")
        conn.autocommit = False
        simulator.send(conn, kept)
        conn.close()
        with contextlib.closing(lab.connect()) as conn, conn.cursor() as cur:
            # What the policies did over the last weeks, day by day, while the site was silent.
            for view in ("readings_5m", "readings_1h"):
                cur.execute(f"CALL refresh_continuous_aggregate('telemetry.{view}', NULL, now() - interval '1 hour')")
            cur.execute("SELECT job_id FROM timescaledb_information.jobs WHERE proc_name = 'policy_compression' AND hypertable_name = 'readings'")
            compress = cur.fetchone()[0]
            cur.execute("CALL run_job(%s)", (compress,))
            cur.execute("SELECT count(*) FILTER (WHERE is_compressed), count(*) FROM timescaledb_information.chunks WHERE hypertable_name = 'readings'")
            result = {"days": days, "twice_percent": twice, "chunks_compressed": "%d of %d" % cur.fetchone()}
            start = gap(cur, 3)
            if start["hours_wrong"]:
                raise RuntimeError(f"the healthy site is already wrong: {start}")
            result["bytes_start"] = size(cur)
            result["late"] = reconnect(lab, cur, late, 1, twice)
            result["bytes_late"] = size(cur)
            run_policies(cur, 2)
            run_policies(cur, 2)  # twice, so nobody can say it only needed more time
            result["before"] = gap(cur, 1)
            cur.execute("SELECT count(*) FROM timescaledb_information.job_stats WHERE last_run_status = 'Failed'")
            result["jobs_failed"] = cur.fetchone()[0]
            lab.flyway("-target=14", "migrate")
            result["repair_seconds"] = round(run_policies(cur, 4), 1)
            result["repaired"] = gap(cur, 1)
            result["late_2"] = reconnect(lab, cur, late, 2, twice)
            run_policies(cur, 4)
            result["after"] = gap(cur, 2)
            result["idle_seconds"] = round(run_policies(cur, 4), 2)
            cur.execute("CALL run_job(%s)", (compress,))
            result["bytes_recompressed"] = size(cur)
            result["healthy_site"] = gap(cur, 3)
        return result


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--days", type=int, default=5)
    p.add_argument("--twice", type=int, default=10, help="percent of the late readings that are sent twice")
    p.add_argument("--matrix", action="store_true")
    p.add_argument("--out", help="folder for results.json")
    args = p.parse_args()
    runs = MATRIX if args.matrix else [(args.days, args.twice)]
    with tempfile.TemporaryDirectory() as tmp:
        path = pathlib.Path(tmp) / "readings.csv"
        end = make_readings(path)
        with concurrent.futures.ProcessPoolExecutor(3) as pool:
            jobs = [pool.submit(simulate, path, end, d, t, f"{os.getpid()}-{i}") for i, (d, t) in enumerate(runs)]
            print("offline  sent twice | BEFORE: hours wrong  energy shown | REPAIRED hours wrong | AFTER hours wrong  energy shown | failed jobs", flush=True)
            results = []
            for job in jobs:
                r = job.result()
                results.append(r)
                print(f"{r['days']:>4} days {r['twice_percent']:>9}% | {r['before']['hours_wrong']:>19} {r['before']['off_percent']:>12}% | "
                      f"{r['repaired']['hours_wrong']:>20} | {r['after']['hours_wrong']:>17} {r['after']['off_percent']:>12}% | {r['jobs_failed']}", flush=True)
    if args.out:
        out = pathlib.Path(args.out)
        out.mkdir(parents=True, exist_ok=True)
        (out / "results.json").write_text(json.dumps(results, indent=1) + "\n")
    elif len(results) == 1:
        print(json.dumps(results[0], indent=1))
    bad = [r for r in results if any(r[k]["hours_wrong"] for k in ("repaired", "after", "healthy_site"))]
    print(f"RESULT: {'PASS' if not bad else 'FAIL'}. {sum(1 for r in results if r['before']['hours_wrong'])} of {len(results)} runs were wrong before the fix, {len(bad)} after it")
    sys.exit(bool(bad))


if __name__ == "__main__":
    main()
