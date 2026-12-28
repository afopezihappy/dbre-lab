"""Why the second policy stops at 80 days: what a refresh does to totals whose readings were deleted."""
import contextlib
import pathlib
import sys
import tempfile

from lab import Lab, ROOT

sys.path.insert(0, str(ROOT / "pipeline"))
from check import facts, prepare  # noqa: E402
from late_site import make_readings  # noqa: E402

with tempfile.TemporaryDirectory() as tmp, Lab("retention") as lab:
    lab.flyway("migrate")
    path = pathlib.Path(tmp) / "readings.csv"
    make_readings(path)
    prepare(lab, path)
    print(f"totals older than 90 days, readings deleted: {facts(lab)['old hourly totals']}")
    left = []
    with contextlib.closing(lab.connect()) as conn, conn.cursor() as cur:
        for start in ("now() - interval '80 days'", "NULL"):
            for view in ("readings_5m", "readings_1h"):
                cur.execute(f"CALL refresh_continuous_aggregate('telemetry.{view}', {start}, now() - interval '3 days')")
            left.append(facts(lab)["old hourly totals"])
            print(f"after a refresh from {start:28}: {left[-1]}")
