"""Opens many clients at once, straight to PostgreSQL and through PgBouncer, and counts failures.

Usage: pool-test.py <host,host,host> <clients> <seconds>     Needs DRILL_PASSWORD.
"""
import os
import sys
import threading
import time

import psycopg2

hosts, clients, seconds = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])


def worker(port, end, out):
    done, errors, times = 0, {}, []
    try:
        conn = psycopg2.connect(
            host=hosts, port=port, dbname="postgres", user="drill", password=os.environ["DRILL_PASSWORD"],
            sslmode="verify-full", sslrootcert="/etc/pki/dbre-lab-ca.crt",
            target_session_attrs="read-write", connect_timeout=10)
        conn.autocommit = True
        with conn.cursor() as cur:
            while time.monotonic() < end:
                t = time.monotonic()
                cur.execute("SELECT count(*) FROM failover_drill WHERE n < 50")
                times.append(time.monotonic() - t)
                done += 1
                time.sleep(0.5)
        conn.close()
    except psycopg2.Error as e:
        errors[str(e).strip().splitlines()[-1][-80:]] = 1
    out.append((done, errors, times))


for name, port in (("direct", 5432), ("pooler", 6432)):
    out, end = [], time.monotonic() + seconds
    threads = [threading.Thread(target=worker, args=(port, end, out)) for _ in range(clients)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    errors = {}
    for _, e, _ in out:
        for k in e:
            errors[k] = errors.get(k, 0) + 1
    times = sorted(x for _, _, ts in out for x in ts)
    p95 = times[int(len(times) * 0.95)] * 1000 if times else 0
    print(f"{name}: clients={clients} refused={sum(errors.values())} queries={len(times)} p95={p95:.0f} ms")
    for k, v in errors.items():
        print(f"   {v} x {k}")
