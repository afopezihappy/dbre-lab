"""Builds one lesson database that still has the fault: setup.py demo | practice | show

A site is offline. What it has not sent yet waits in the table public.not_sent.
Background jobs do not start by themselves here, so nothing changes while you think.
"""
import contextlib
import pathlib
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
from lab import Lab, ROOT  # noqa: E402

sys.path.insert(0, str(ROOT / "pipeline"))
from check import facts, prepare  # noqa: E402
from late_site import make_readings  # noqa: E402

SITES = {"demo": (1, 5), "practice": (3, 8), "show": (1, 5)}  # site, days offline. show is for scripts/demo.sh
kind = sys.argv[1]
site, days = SITES[kind]
first, last = site * 10 - 9, site * 10

lab = Lab(kind)
lab.name = f"lesson-{kind}"
lab.__enter__()
lab.flyway("-target=13", "migrate")
with tempfile.TemporaryDirectory() as tmp:
    path = pathlib.Path(tmp) / "all.csv"
    end = make_readings(path)
    kept, waiting = pathlib.Path(tmp) / "kept.csv", pathlib.Path(tmp) / "waiting.csv"
    with open(path) as f, open(kept, "w") as k, open(waiting, "w") as w:
        for line in f:
            ts, device = line.split(",", 2)[:2]
            (w if first <= int(device) <= last and int(ts) >= end - days * 86400 else k).write(line)
    prepare(lab, kept)
    with contextlib.closing(lab.connect()) as conn, conn.cursor() as cur:
        cur.execute("CREATE TEMP TABLE load (ts bigint, d int, w int, v real, t real, i real, s jsonb)")
        with open(waiting) as f:
            cur.copy_expert("COPY load FROM STDIN WITH (FORMAT csv)", f)
        cur.execute("CREATE TABLE public.not_sent AS SELECT to_timestamp(ts) AS ts, d AS device_id, w AS ac_power_w, v AS ac_voltage_v, "
                    "t AS inverter_temp_c, i AS irradiance_wm2, s AS status FROM load")
        cur.execute("SELECT count(*) FROM public.not_sent")
        print(f"{lab.name}: site {site} is offline for {days} days, {cur.fetchone()[0]} readings wait in not_sent, "
              f"{facts(lab)['old hourly totals']} old hourly totals")
