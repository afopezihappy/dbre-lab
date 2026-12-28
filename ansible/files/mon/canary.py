#!/usr/bin/python3
"""Writes one row every second, the way an application does, and counts what it sees.

The service levels come from here, not from the database's own opinion about itself.
Every second since the start counts. A second is good when its write was confirmed. While a write
hangs, the seconds go on counting, so an outage is not hidden behind one slow request.
Needs CANARY_PASSWORD.
"""
import os
import threading
import time

import psycopg2

OUT = "/var/lib/node_exporter/canary.prom"
BUCKETS = (0.0025, 0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0)
start = time.time()
good = 0
total_latency = 0.0
counts = [0] * len(BUCKETS)


def report():
    while True:
        seconds = int(time.time() - start)
        lines = [f"canary_seconds_total {seconds}", f"canary_good_seconds_total {min(good, seconds)}"]
        lines += [f'canary_latency_seconds_bucket{{le="{b}"}} {c}' for b, c in zip(BUCKETS, counts)]
        lines += [f'canary_latency_seconds_bucket{{le="+Inf"}} {good}', f"canary_latency_seconds_sum {total_latency}",
                  f"canary_latency_seconds_count {good}"]
        with open(OUT + ".tmp", "w") as f:
            f.write("# TYPE canary_latency_seconds histogram\n" + "\n".join(lines) + "\n")
        os.chmod(OUT + ".tmp", 0o644)
        os.replace(OUT + ".tmp", OUT)
        time.sleep(5)


def connect():
    conn = psycopg2.connect(
        host="pg1,pg2,pg3", port=6432, dbname="telemetry", user="canary", password=os.environ["CANARY_PASSWORD"],
        sslmode="verify-full", sslrootcert="/etc/pki/dbre-lab-ca.crt", target_session_attrs="read-write",
        connect_timeout=2, tcp_user_timeout=3000, keepalives_idle=1, keepalives_interval=1, keepalives_count=3)
    conn.autocommit = True
    return conn


threading.Thread(target=report, daemon=True).start()
db = None
while True:
    time.sleep(1 - time.time() % 1)
    try:
        db = db or connect()
        began = time.monotonic()
        with db.cursor() as cur:
            cur.execute("INSERT INTO monitor.canary VALUES (1, now()) ON CONFLICT (id) DO UPDATE SET ts = excluded.ts")
        took = time.monotonic() - began
        good += 1
        total_latency += took
        for i, limit in enumerate(BUCKETS):
            counts[i] += took <= limit
    except psycopg2.Error as e:
        print(time.strftime("%H:%M:%S", time.gmtime()), str(e).strip().splitlines()[-1][-100:] if str(e).strip() else type(e).__name__, flush=True)
        if db is not None:
            db.close()
        db = None
