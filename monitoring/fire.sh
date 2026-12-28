#!/bin/bash
# Causes one real fault on the server it runs on, waits until the alert must have fired, and repairs it.
# Started by scripts/fire-alerts.sh. The repair also runs when the test is interrupted.
set -uo pipefail
sql() { sudo -u postgres psql -Xq -v ON_ERROR_STOP=1 "$@"; }
say() { echo "$(date -u +%T) $*"; }
undo() { :; }
trap 'undo; say "$test repaired"' EXIT
test=${1:?which test}
say "$test starts on $(hostname)"
case $test in
  locks)          # IdleInTransaction, BlockedSessions: one forgets to commit, one waits for it
    undo() { kill $(jobs -p) 2>/dev/null; sql -c "SELECT count(pg_terminate_backend(pid)) FROM pg_stat_activity WHERE application_name = 'fire'" >/dev/null; sql -d telemetry -c "DROP TABLE IF EXISTS public.fire_lock" ; }
    sql -d telemetry -c "CREATE TABLE IF NOT EXISTS public.fire_lock (id int)"
    export PGAPPNAME=fire
    { echo "BEGIN; LOCK TABLE public.fire_lock;"; sleep 110; } | sudo -u postgres PGAPPNAME=fire psql -Xq -d telemetry & sleep 2
    sudo -u postgres PGAPPNAME=fire psql -Xq -d telemetry -c "SELECT * FROM public.fire_lock" & sleep 100 ;;
  job)            # TimescaleJobFailed
    undo() { sql -d telemetry -c "SELECT delete_job(job_id) FROM timescaledb_information.jobs WHERE proc_name = 'fire_job'" >/dev/null; sql -d telemetry -c "DROP PROCEDURE IF EXISTS public.fire_job"; }
    sql -d telemetry -c "CREATE OR REPLACE PROCEDURE public.fire_job(job_id int, config jsonb) LANGUAGE plpgsql AS \$\$ BEGIN RAISE EXCEPTION 'test failure'; END \$\$"
    sql -d telemetry -c "SELECT add_job('public.fire_job', '1 hour', initial_start => now())" >/dev/null
    sleep 60 ;;
  slow)           # WritesSlow: a lock on the canary's table, 200 ms at a time
    end=$((SECONDS + 100))
    while [ $SECONDS -lt $end ]; do printf 'BEGIN; LOCK TABLE monitor.canary IN EXCLUSIVE MODE; SELECT pg_sleep(0.2); COMMIT;\n%.0s' {1..20} | sql -d telemetry >/dev/null; done ;;
  archive)        # WalArchiveFailing: the backup settings are gone
    undo() { [ -f /etc/pgbackrest/fire.saved ] && mv /etc/pgbackrest/fire.saved /etc/pgbackrest/pgbackrest.conf; }
    mv /etc/pgbackrest/pgbackrest.conf /etc/pgbackrest/fire.saved
    sql -c "SELECT pg_switch_wal()" >/dev/null; sleep 75 ;;
  connections)    # ConnectionsNearLimit, LongQuery. Runs on a replica
    undo() { sql -c "SELECT count(pg_terminate_backend(pid)) FROM pg_stat_activity WHERE application_name = 'fire'" >/dev/null; }
    n=$(sudo -u postgres psql -XAtc "SELECT ceil(current_setting('max_connections')::int * 0.85) - count(*) FROM pg_stat_activity WHERE backend_type = 'client backend'")
    say "opens $n connections"
    for _ in $(seq "$n"); do sudo -u postgres PGAPPNAME=fire psql -Xq -c "SELECT pg_sleep(200)" >/dev/null 2>&1 & done
    sleep 150 ;;
  behind)         # ReplicaBehind. Runs on a replica while the driver makes WAL on the primary
    # Not pg_wal_replay_pause(): Patroni resumes it within 10 seconds. A frozen process stays frozen.
    pid=$(pgrep -f 'postgres: .*startup recovering'); undo() { kill -CONT "$pid"; }
    kill -STOP "$pid"; sleep 75 ;;
  wal)            # 100 MB of WAL on the primary
    sleep 5; sql -d telemetry -c "CREATE TABLE public.fire_wal AS SELECT i, repeat('x', 900) AS t FROM generate_series(1, 110000) i"
    sql -d telemetry -c "DROP TABLE public.fire_wal" ;;
  disk)           # DiskAlmostFull, DiskFillsSoon
    undo() { rm -f /fire.img; }
    read -r size used < <(df -B1 --output=size,used / | tail -1); fallocate -l $((size * 85 / 100 - used)) /fire.img; df -h / | tail -1; sleep 60 ;;
  certificate)    # CertificateEnds: a test certificate for 5 days
    undo() { rm -f /etc/monitoring/certs.d/fire.crt; /usr/local/bin/host-metrics; }
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout /dev/null -out /etc/monitoring/certs.d/fire.crt -days 5 -subj /CN=fire 2>/dev/null
    chmod 644 /etc/monitoring/certs.d/fire.crt; /usr/local/bin/host-metrics; sleep 45 ;;
  rdswal)         # SlotKeepsWal, SlotLost: about 5 GB of changes on RDS that nobody fetches. Runs on ops1
    /usr/local/bin/rds-sql lab_migrator -q -c "CREATE TABLE IF NOT EXISTS app.load (id int, filler text)"
    for i in $(seq 20); do
      /usr/local/bin/rds-sql lab_migrator -q -c "INSERT INTO app.load SELECT g, repeat('x', 1000) FROM generate_series(1, 240000) g" -c "TRUNCATE app.load" || exit 1
      [ $((i % 5)) = 0 ] && say "round $i of 20"
    done ;;
  stop)           # stop <service> <seconds>
    svc=$2; undo() { systemctl start "$svc"; }
    systemctl stop "$svc"; say "$svc stopped"; sleep "$3" ;;
  *) echo "unknown test"; exit 1 ;;
esac
