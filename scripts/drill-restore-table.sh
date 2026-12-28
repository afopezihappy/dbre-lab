#!/bin/bash
# Drill D5: a table is dropped by mistake. Restores to just before the drop in a separate
# PostgreSQL on this replica, copies the one table back, and compares it with the original.
# Run as postgres on a REPLICA. Production keeps running. Usage: drill-restore-table.sh <primary>
set -euo pipefail
primary=${1:?usage: drill-restore-table.sh <primary>}
side=/pgdata/d5
bin=/usr/pgsql-16/bin
[ "$(psql -XAtc 'SELECT pg_is_in_recovery()')" = t ] || { echo "run this on a replica"; exit 1; }
[ ! -e "$side" ] || { echo "$side already exists, look at it first"; exit 1; }

# The password goes from memory into this process only and is never printed.
PGPASSWORD=$(sed -n 's/^PATRONI_SUPERUSER_PASSWORD=//p' /run/patroni/secrets.env)
export PGPASSWORD
prod() { psql "host=$primary dbname=postgres user=postgres sslmode=verify-full sslrootcert=/etc/pki/dbre-lab-ca.crt" -XAtq -v ON_ERROR_STOP=1 "$@"; }
copy() { psql -h /run/postgresql -p 5433 -d postgres -XAtq -v ON_ERROR_STOP=1 "$@"; }
sum="SELECT count(*) || ' rows, checksum ' || md5(string_agg(id || ':' || note, ',' ORDER BY id)) FROM drill_customers"
since() { echo "$(( $(date +%s) - start )) s  $1"; }
cleanup() {
  [ -f "$side/postmaster.pid" ] && "$bin/pg_ctl" -D "$side" -m immediate -s stop
  rm -rf "$side"
}
trap cleanup EXIT

prod -c "CREATE TABLE drill_customers (id int PRIMARY KEY, note text NOT NULL)" \
     -c "INSERT INTO drill_customers SELECT g, md5(g::text) FROM generate_series(1, 200000) g"
prod -c "INSERT INTO drill_customers VALUES (200001, 'last row before the mistake')"
before=$(prod -c "$sum")
target=$(prod -c "SELECT clock_timestamp()")
sleep 2
prod -c "DROP TABLE drill_customers"
start=$(date +%s)
echo "dropped. before: $before"
echo "restore to:      $target"

prod -c "SELECT pg_switch_wal()" > /dev/null   # do not wait a minute for the last WAL file
mkdir -m 700 "$side"
pgbackrest --stanza=dbre-lab --pg1-path="$side" --type=time --target="$target" \
  --target-action=promote --archive-mode=off --log-level-console=warn restore
since "files restored"
"$bin/pg_ctl" -D "$side" -w -t 600 -s -l /var/log/pgbackrest/d5-postgres.log \
  -o "-c port=5433 -c listen_addresses= -c shared_buffers=128MB -c max_connections=100 -c max_worker_processes=8 -c max_wal_senders=10 -c cluster_name=d5 -c max_logical_replication_workers=0" start
for _ in $(seq 300); do
  [ "$(copy -c 'SELECT pg_is_in_recovery()')" = f ] && break
  sleep 1
done
since "separate copy open at the chosen time"
"$bin/pg_dump" -h /run/postgresql -p 5433 -d postgres -t drill_customers | prod > /dev/null
after=$(prod -c "$sum")
since "table back in production and checked (RTO)"
echo "after:           $after"
[ "$before" = "$after" ] && echo "RESULT: PASS, every row is back" || { echo "RESULT: FAIL, the table differs"; exit 1; }
prod -c "DROP TABLE drill_customers"
