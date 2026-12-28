"""Writes to RDS once every 0.2 s and reports the longest gap and any lost write.

Usage: rds-writer.py <direct|proxy> <seconds> <run name>      Runs on ops1.
Each write uses a new connection and an IAM token, as a small service would.
"""
import subprocess
import sys
import time
from datetime import datetime, timezone

import psycopg2

path, seconds, name = sys.argv[1], int(sys.argv[2]), sys.argv[3]
conf = dict(line.strip().split("=", 1) for line in open("/etc/rds-lab.conf"))
host = conf["RDS_HOST"] if path == "direct" else conf["RDS_PROXY"]
# A token opens connections for 15 minutes. No run here is longer.
token = subprocess.run(
    ["aws", "rds", "generate-db-auth-token", "--region", "us-east-1", "--hostname", host,
     "--port", "5432", "--username", "lab_app"], check=True, capture_output=True, text=True).stdout.strip()

# Without these a client that waits for an answer from the lost server waits for 2 hours, the
# Linux default. Seen in the first run of D7: RDS was back in 30 s, this client never came back.
KEEPALIVES = dict(keepalives_idle=1, keepalives_interval=1, keepalives_count=3)


def now():
    return datetime.now(timezone.utc).strftime("%H:%M:%S.%f")[:-3]


def run(sql, args=None):
    # RDS Proxy uses a certificate from Amazon's public list, the database one from the RDS list.
    ca = "/etc/pki/rds-ca.pem" if path == "direct" else "/etc/pki/tls/certs/ca-bundle.crt"
    conn = psycopg2.connect(
        host=host, port=5432, dbname="app", user="lab_app", password=token, sslmode="verify-full",
        sslrootcert=ca, connect_timeout=3, tcp_user_timeout=3000, **KEEPALIVES)
    try:
        with conn, conn.cursor() as cur:
            cur.execute(sql, args)
            return cur.fetchall() if cur.description else None
    finally:
        conn.close()


confirmed, errors, longest = set(), {}, (0.0, "", "")
last, last_text, n = time.monotonic(), now(), 0
end = last + seconds
while time.monotonic() < end:
    n += 1
    try:
        run("INSERT INTO app.failover_drill (run, n) VALUES (%s, %s)", (name, n))
        t, text = time.monotonic(), now()
        confirmed.add(n)
        if t - last > longest[0]:
            longest = (t - last, last_text, text)
        last, last_text = t, text
    except psycopg2.Error as e:
        message = (str(e).strip().splitlines() or [type(e).__name__])[-1][-100:]
        if message not in errors:
            print(f"{now()} first error of this kind: {message}", flush=True)
        errors[message] = errors.get(message, 0) + 1
    time.sleep(0.2)

stored = {r[0] for r in run("SELECT n FROM app.failover_drill WHERE run = %s", (name,))}
print(f"{path}: attempts={n} confirmed={len(confirmed)} failed={sum(errors.values())}")
print(f"{path}: longest gap without a confirmed write: {longest[0]:.1f} s ({longest[1]} to {longest[2]})")
print(f"{path}: confirmed but missing on RDS: {len(confirmed - stored)}")
