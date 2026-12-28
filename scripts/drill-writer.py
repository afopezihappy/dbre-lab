"""Writes through the load balancer during a failover, then counts what was lost.

Usage: drill-writer.py <load balancer name, or pg1,pg2,pg3> <seconds>
With a list of servers the driver tries each one and keeps the one that accepts writes.
Runs on an etcd server, so the record of confirmed writes is not on a database server.
Needs DRILL_PASSWORD. The table and the user are created by ansible/drill.yml.
"""
import os
import sys
import time
from datetime import datetime, timezone

import psycopg2

host, seconds = sys.argv[1], int(sys.argv[2])
direct = "," in host
settings = dict(
    host=host, port=5432 if direct else 5000, dbname="postgres", user="drill",
    password=os.environ["DRILL_PASSWORD"],
    sslmode="verify-full", sslrootcert="/etc/pki/dbre-lab-ca.crt",
    target_session_attrs="read-write" if direct else "any", connect_timeout=2, options="-c statement_timeout=3000",
    # Give up on a dead server after 3 seconds instead of waiting for the system default.
    tcp_user_timeout=3000, keepalives_idle=1, keepalives_interval=1, keepalives_count=2,
)


def now():
    return datetime.now(timezone.utc).strftime("%H:%M:%S.%f")[:-3]


def run(sql, args=None):
    conn = psycopg2.connect(**settings)
    try:
        with conn, conn.cursor() as cur:
            cur.execute(sql, args)
            return cur.fetchall() if cur.description else None
    finally:
        conn.close()


name = datetime.now(timezone.utc).strftime("%Y%m%d-%H%M%S")
confirmed, errors, longest = {}, {}, (0.0, "", "")
last_ok, last_ok_text, server = time.monotonic(), now(), None
end, n = time.monotonic() + seconds, 0
while time.monotonic() < end:
    n += 1
    try:
        row = run("INSERT INTO failover_drill (run, n, server) VALUES (%s, %s, host(inet_server_addr())) RETURNING server", (name, n))
        t, text = time.monotonic(), now()
        confirmed[n] = row[0][0]
        if t - last_ok > longest[0]:
            longest = (t - last_ok, last_ok_text, text)
        if row[0][0] != server:
            print(f"{text} writing to {row[0][0]}", flush=True)
            server = row[0][0]
        last_ok, last_ok_text = t, text
    except psycopg2.Error as e:
        message = str(e).strip().splitlines()[-1][-90:]
        if message not in errors:
            print(f"{now()} first error of this kind: {message}", flush=True)
        errors[message] = errors.get(message, 0) + 1
    time.sleep(0.2)

stored = {r[0] for r in run("SELECT n FROM failover_drill WHERE run = %s", (name,))}
print(f"attempts={n} confirmed={len(confirmed)} failed={sum(errors.values())}")
print(f"longest gap without a confirmed write: {longest[0]:.1f} s ({longest[1]} to {longest[2]})")
print(f"confirmed but missing afterwards: {len(set(confirmed) - stored)}")
print(f"stored but never confirmed: {len(stored - set(confirmed))}")
