"""Decides if a new migration may go to production. Exit code 0 means yes.

  check.py sql/migrations/V14__late_readings.sql        a real one, on top of all lower versions
  check.py pipeline/examples/rebuild_totals.sql         any other file, on top of all migrations

1. files    released migrations were not edited, no lower version was added late
2. lint     Squawk, and one rule of our own that Squawk cannot know
3. load     runs the migration with Flyway in a throwaway database that has compressed chunks, old totals,
            devices that write, a dashboard that reads and a long report. Measures who had to wait.
"""
import contextlib
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "simulation"))
from lab import Lab  # noqa: E402
from late_site import make_readings  # noqa: E402
import simulator  # noqa: E402

SQUAWK = "ghcr.io/sbdchd/squawk@sha256:e309ddcd78a866a98fedcc959b61ea5b48ec35f60a5fd48c0dc20f17e4cb3061"
MIGRATIONS = ROOT / "sql/migrations"
LONGEST_WAIT = 1.0  # seconds that a device or a dashboard may wait
REPORT_SECONDS = 8  # a long query that is running when the migration arrives
TRIES = 8


def version(path):
    m = re.match(r"V(\d+)__", path.name)
    return int(m.group(1)) if m else None


def git(*args):
    return subprocess.run(["git", "-C", ROOT, *args], check=True, capture_output=True, text=True).stdout


def check_files(new):
    changed = [line.split("\t") for line in git("diff", "--name-status", "main", "--", "sql/migrations").splitlines()]
    problems = [f"{c[1]} is released and was changed. Write a new migration instead" for c in changed if c[0] != "A"]
    released = [version(pathlib.Path(p)) for p in git("ls-tree", "--name-only", "main", "sql/migrations/").splitlines()]
    if version(new) and version(new) not in released and version(new) < max(released):
        problems.append(f"version {version(new)} is lower than the released version {max(released)}")
    return problems


def check_lint(new):
    text = new.read_text()
    done = subprocess.run(["docker", "run", "--rm", "-i", "--platform", "linux/amd64", "-v", f"{ROOT}/pipeline:/w:ro", SQUAWK,
                           "--config", "/w/squawk.toml", "--reporter", "gcc"], input=text, capture_output=True, text=True)
    problems = re.findall(r"(?:warning|error): (.+)", done.stdout)
    if done.returncode and not problems:
        problems = [f"Squawk failed: {(done.stdout + done.stderr).strip()[-200:]}"]
    code = re.sub(r"--.*", "", text)
    for index in re.findall(r"CREATE\s+(?:UNIQUE\s+)?INDEX[^;]*\bON\s+telemetry\.readings\b[^;]*;", code, re.I):
        if "transaction_per_chunk" not in index:
            problems.append("an index on a hypertable stops all writes. Add WITH (timescaledb.transaction_per_chunk)")
    return problems


class Client(threading.Thread):
    """Repeats one action and remembers the longest time it took."""

    def __init__(self, conn, action, pause):
        super().__init__(daemon=True)
        self.conn, self.action, self.pause = conn, action, pause
        self.longest, self.count, self.error, self.stop = 0.0, 0, None, threading.Event()

    def run(self):
        while not self.stop.is_set():
            began = time.monotonic()
            try:
                self.action(self.conn)
                self.count += 1
            except Exception as e:  # reported as a finding
                self.error = str(e).strip().splitlines()[0]
                with contextlib.suppress(Exception):
                    self.conn.rollback()
            self.longest = max(self.longest, time.monotonic() - began)
            time.sleep(self.pause)

    def finish(self):
        self.stop.set()
        self.join(60)
        self.conn.close()


def write(conn):
    now = int(time.time() * 1000)
    ts = now / 1000
    rows = [(ts, d, 500, 240.0, 40.0, 700.0, '{"state": "producing"}') for d in range(1, 41)]
    simulator.send(conn, [(round(r[0]), *r[1:]) for r in rows])


def read(conn):
    with conn, conn.cursor() as cur:
        cur.execute("SELECT device_id, sum(sum_power_w) FROM telemetry.readings_1h WHERE bucket > now() - interval '14 days' GROUP BY 1")
        cur.fetchall()


def report(conn):
    with conn, conn.cursor() as cur:
        cur.execute("SELECT max(ac_power_w), pg_sleep(%s) FROM telemetry.readings WHERE ts > now() - interval '1 hour'", (REPORT_SECONDS,))
    time.sleep(3600)


def prepare(lab, path):
    """Three weeks of readings, compressed as in production, and one week of totals whose readings are gone."""
    with contextlib.closing(lab.connect()) as conn, conn.cursor() as cur:
        with open(path) as f:
            cur.execute("CREATE TEMP TABLE load (ts bigint, d int, w int, v real, t real, i real, s jsonb)")
            cur.copy_expert("COPY load FROM STDIN WITH (FORMAT csv)", f)
        cur.execute("INSERT INTO telemetry.readings SELECT to_timestamp(ts), d, w, v, t, i, s FROM load")
        cur.execute("""INSERT INTO telemetry.readings SELECT to_timestamp(ts) - interval '95 days', d, w, v, t, i, s
                       FROM load WHERE to_timestamp(ts) > now() - interval '5 days'""")
        for view in ("readings_5m", "readings_1h"):
            cur.execute(f"CALL refresh_continuous_aggregate('telemetry.{view}', NULL, now() - interval '1 hour')")
        for policy in ("policy_retention", "policy_compression"):
            cur.execute("SELECT job_id FROM timescaledb_information.jobs WHERE proc_name = %s AND hypertable_name = 'readings'", (policy,))
            cur.execute("CALL run_job(%s)", cur.fetchone())
        cur.execute("ANALYZE telemetry.readings")


FACTS = {
    "readings": "SELECT count(*) FROM telemetry.readings WHERE ts < now() - interval '1 day'",
    "old hourly totals": "SELECT count(*) FROM telemetry.readings_1h WHERE bucket < now() - interval '90 days'",
}


def facts(lab):
    with contextlib.closing(lab.connect()) as conn, conn.cursor() as cur:
        out = {}
        for name, sql in FACTS.items():
            cur.execute(sql)
            out[name] = cur.fetchone()[0]
        cur.execute("SELECT count(*) FROM pg_index WHERE NOT indisvalid")
        out["invalid indexes"] = cur.fetchone()[0]
        return out


def check_load(new):
    problems = []
    with tempfile.TemporaryDirectory() as tmp, Lab(f"pipeline-{new.stem.lower()[:30]}") as lab:
        tmp = pathlib.Path(tmp)
        make_readings(tmp / "readings.csv")
        folder = tmp / "sql"
        folder.mkdir()
        below = version(new) or 10 ** 6
        for f in MIGRATIONS.glob("V*.sql"):
            if version(f) < below:
                shutil.copy(f, folder)
        lab.flyway("migrate", folder=folder)
        prepare(lab, tmp / "readings.csv")
        before = facts(lab)
        print(f"           database: {before['readings']} readings, {before['old hourly totals']} hourly totals whose readings are deleted")
        shutil.copy(new, folder / (new.name if version(new) else f"V{below}__candidate.sql"))
        users = {"device writes": ("simulator", write, 0.05), "dashboard reads": ("dashboard_ro", read, 0.05), "report": ("dashboard_ro", report, 0)}
        clients = {}
        for name, (user, action, pause) in users.items():
            conn = lab.connect(user)
            conn.autocommit = False
            clients[name] = Client(conn, action, pause)
        for name in ("device writes", "dashboard reads"):
            clients[name].start()
        time.sleep(3)
        normal = {n: clients[n].longest for n in ("device writes", "dashboard reads")}
        clients["report"].start()
        time.sleep(0.5)
        for n in normal:
            clients[n].longest = 0.0
        began = time.monotonic()
        for attempt in range(1, TRIES + 1):
            code, out = lab.flyway("migrate", folder=folder, check=False)
            waited = "canceling statement due to lock timeout" in out
            if code == 0 or not waited:
                break
            time.sleep(1)
        took = time.monotonic() - began
        time.sleep(1)
        for n in normal:
            clients[n].finish()
        if code:
            message = re.search(r"Message\s*:\s*(?:ERROR: )?(.+)", out)
            problems.append(f"the migration failed: {message.group(1).strip() if message else out.strip()[-200:]}")
        print(f"           migration: {'applied' if not code else 'failed'}, {attempt} tries, {took:.1f} s with the starts of Flyway")
        for n, usual in normal.items():
            c = clients[n]
            print(f"           {n}: longest {c.longest * 1000:.0f} ms, normally up to {usual * 1000:.0f} ms, {c.count} done")
            if c.longest > LONGEST_WAIT:
                problems.append(f"{n} waited {c.longest:.1f} s, the limit is {LONGEST_WAIT:.0f} s")
            if c.error:
                problems.append(f"{n} failed: {c.error}")
        after = facts(lab)
        for name in FACTS:
            if after[name] < before[name]:
                problems.append(f"{before[name] - after[name]} of {before[name]} {name} are lost")
        if after["invalid indexes"] > before["invalid indexes"]:
            problems.append("an invalid index was left behind")
    return problems


def main():
    new = pathlib.Path(sys.argv[1]).resolve()
    print(f"CHECK {new.name}")
    failed = False
    for name, step in (("files", check_files), ("lint", check_lint), ("load", check_load)):
        problems = step(new)
        failed |= bool(problems)
        print(f"  {name:6} {'REFUSED' if problems else 'ok'}", flush=True)
        for p in problems:
            print(f"           - {p}", flush=True)
    print(f"RESULT {new.name}: {'REFUSED' if failed else 'ACCEPTED'}")
    sys.exit(failed)


if __name__ == "__main__":
    main()
