"""Does a chunk that got late readings after it was compressed become small again?"""
import contextlib, pathlib, sys, tempfile, time
from lab import Lab
from late_site import make_readings, size

LATE = "ts > now() - interval '14 days' AND d <= 20"
with tempfile.TemporaryDirectory() as tmp, Lab("recompress") as lab:
    lab.flyway("migrate")
    path = pathlib.Path(tmp) / "r.csv"
    make_readings(path)
    with contextlib.closing(lab.connect()) as conn, conn.cursor() as cur:
        cur.execute("CREATE TEMP TABLE load (ts timestamptz, d int, w int, v real, t real, i real, s jsonb)")
        cur.execute("CREATE TEMP TABLE raw (ts bigint, d int, w int, v real, t real, i real, s jsonb)")
        with open(path) as f:
            cur.copy_expert("COPY raw FROM STDIN WITH (FORMAT csv)", f)
        cur.execute("INSERT INTO load SELECT to_timestamp(ts), d, w, v, t, i, s FROM raw")
        cur.execute("SELECT job_id FROM timescaledb_information.jobs WHERE proc_name = 'policy_compression' AND hypertable_name = 'readings'")
        job = cur.fetchone()
        def show(step, began):
            print(f"{step:45} {size(cur) / 1048576:5.0f} MB  {cur.fetchone()[0] if False else ''} {time.monotonic() - began:5.1f} s", flush=True)
        for name, first in (("all in time", "true"), ("two sites 14 days late", f"NOT ({LATE})")):
            cur.execute("TRUNCATE telemetry.readings")
            t = time.monotonic(); cur.execute(f"INSERT INTO telemetry.readings SELECT * FROM load WHERE {first}"); cur.execute("CALL run_job(%s)", job); show(f"{name}: loaded, compressed", t)
            if first == "true": continue
            t = time.monotonic(); cur.execute(f"INSERT INTO telemetry.readings SELECT * FROM load WHERE {LATE} ON CONFLICT DO NOTHING"); show("late readings stored", t)
            t = time.monotonic(); cur.execute("CALL run_job(%s)", job); show("compression policy", t)
            t = time.monotonic(); cur.execute("VACUUM telemetry.readings"); show("vacuum", t)
            cur.execute("SELECT format('%I.%I', chunk_schema, chunk_name) FROM timescaledb_information.chunks WHERE hypertable_name = 'readings' AND is_compressed")
            chunks = [r[0] for r in cur]
            t = time.monotonic()
            for c in chunks: cur.execute("CALL convert_to_columnstore(%s, recompress => true)", (c,))
            show(f"full recompression of {len(chunks)} chunks", t)
