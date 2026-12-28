"""A throwaway database in Docker with the same versions and migrations as the cluster."""
import pathlib
import re
import subprocess
import time

import psycopg2

ROOT = pathlib.Path(__file__).resolve().parent.parent
IMAGE = "dbre-lab/patroni-timescaledb:16"
FLYWAY = re.search(r"flyway_image: (\S+)", (ROOT / "ansible/group_vars/all.yml").read_text()).group(1)
START = """initdb -D /tmp/d -A trust >/dev/null && cat >> /tmp/d/postgresql.conf <<X
shared_preload_libraries = 'timescaledb,pg_stat_statements'
listen_addresses = '*'
fsync = off
shared_buffers = '512MB'
max_wal_size = '4GB'
timescaledb.max_background_workers = 0  # jobs run only when the simulation says so
timescaledb.telemetry_level = off
X
echo 'host all all all trust' >> /tmp/d/pg_hba.conf && exec postgres -D /tmp/d >/tmp/log 2>&1"""


def run(*command, **more):
    return subprocess.run(command, check=True, capture_output=True, text=True, **more).stdout


class Lab:
    def __init__(self, name):
        self.name = f"dbre-sim-{name}"

    def __enter__(self):
        subprocess.run(["docker", "rm", "-f", self.name], capture_output=True)
        run("docker", "run", "-d", "--name", self.name, "--user", "postgres", "-p", "127.0.0.1::5432",
            "--shm-size", "1g", "--entrypoint", "bash", IMAGE, "-c", START)
        self.port = run("docker", "port", self.name, "5432").strip().rsplit(":", 1)[1]
        for _ in range(60):
            try:
                self.connect("postgres", database="postgres").close()
                break
            except psycopg2.Error:
                time.sleep(0.5)
        else:
            raise RuntimeError(f"{self.name} did not start")
        self.psql("postgres", "CREATE DATABASE telemetry")
        self.psql("telemetry", (ROOT / "sql/roles.sql").read_text())
        return self

    def __exit__(self, *_):
        subprocess.run(["docker", "rm", "-f", self.name], capture_output=True)

    def dsn(self, user, database="telemetry"):
        return f"host=127.0.0.1 port={self.port} user={user} dbname={database}"

    def connect(self, user="postgres", database="telemetry"):
        conn = psycopg2.connect(self.dsn(user, database))
        conn.autocommit = True
        return conn

    def psql(self, database, sql):
        return run("docker", "exec", "-i", self.name, "psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-d", database, input=sql)

    def flyway(self, *args, folder=ROOT / "sql/migrations", check=True):
        """Runs Flyway like ansible/schema.yml does. Returns its exit code and output."""
        done = subprocess.run(
            ["docker", "run", "--rm", "--network", f"container:{self.name}", "-v", f"{folder}:/flyway/sql:ro", FLYWAY,
             "-url=jdbc:postgresql://127.0.0.1:5432/telemetry", "-user=migrator", "-password=none", "-schemas=flyway",
             "-connectRetries=5", *args], capture_output=True, text=True)
        if check and done.returncode:
            raise RuntimeError(done.stdout + done.stderr)
        return done.returncode, done.stdout + done.stderr
