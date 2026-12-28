#!/usr/bin/python3
"""Opens many clients at once, straight to RDS and through RDS Proxy, and counts failures.

Usage: rds-pool-test.py <clients> <seconds>      Runs on ops1. The database allows 100 connections.
"""
import subprocess
import sys
import threading
import time

import psycopg2

clients, seconds = int(sys.argv[1]), int(sys.argv[2])
conf = dict(line.strip().split("=", 1) for line in open("/etc/rds-lab.conf"))
targets = (("direct", conf["RDS_HOST"], "/etc/pki/rds-ca.pem"),
           ("proxy", conf["RDS_PROXY"], "/etc/pki/tls/certs/ca-bundle.crt"))


def worker(host, ca, token, end, out):
    errors, times = [], []
    try:
        conn = psycopg2.connect(host=host, port=5432, dbname="app", user="lab_app", password=token,
                                sslmode="verify-full", sslrootcert=ca, connect_timeout=15)
        conn.autocommit = True
        with conn.cursor() as cur:
            while time.monotonic() < end:
                t = time.monotonic()
                cur.execute("SELECT count(*) FROM app.devices WHERE site_id = 3")
                times.append(time.monotonic() - t)
                time.sleep(0.5)
        conn.close()
    except psycopg2.Error as e:
        errors.append((str(e).strip().splitlines() or [type(e).__name__])[-1][-90:])
    out.append((errors, times))


def server_connections(token):
    conn = psycopg2.connect(host=conf["RDS_HOST"], dbname="app", user="lab_app", password=token,
                            sslmode="verify-full", sslrootcert="/etc/pki/rds-ca.pem")
    with conn, conn.cursor() as cur:
        cur.execute("SELECT count(*) FROM pg_stat_activity WHERE usename = 'lab_app' AND pid <> pg_backend_pid()")
        return cur.fetchone()[0]


tokens = {name: subprocess.run(
    ["aws", "rds", "generate-db-auth-token", "--region", "us-east-1", "--hostname", host, "--port", "5432",
     "--username", "lab_app"], check=True, capture_output=True, text=True).stdout.strip() for name, host, _ in targets}
for name, host, ca in targets:
    out, end = [], time.monotonic() + seconds
    threads = [threading.Thread(target=worker, args=(host, ca, tokens[name], end, out)) for _ in range(clients)]
    for t in threads:
        t.start()
    if name == "proxy":
        time.sleep(seconds * 0.7)
        print(f"proxy: connections on the database during the test: {server_connections(tokens['direct'])}")
    for t in threads:
        t.join()
    errors = {}
    for e, _ in out:
        for k in e:
            errors[k] = errors.get(k, 0) + 1
    times = sorted(x for _, ts in out for x in ts)
    p95 = times[int(len(times) * 0.95)] * 1000 if times else 0
    print(f"{name}: clients={clients} refused={sum(errors.values())} queries={len(times)} p95={p95:.0f} ms")
    for k, v in errors.items():
        print(f"   {v} x {k}")
    time.sleep(3)
