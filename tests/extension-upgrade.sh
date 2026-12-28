#!/bin/bash
# Upgrades TimescaleDB 2.32.2 to 2.32.3 on a throwaway primary and replica in Docker.
# First in the wrong order, to see what breaks, then the fix. Leaves nothing behind.
set -euo pipefail
image=dbre-lab/patroni-timescaledb:16 net=dbre-upgrade p=dbre-up-primary r=dbre-up-replica
old='2.32.2~debian12-1616' new='2.32.3~debian12-1616'
clean() { docker rm -f $p $r >/dev/null 2>&1 || true; docker network rm $net >/dev/null 2>&1 || true; }
trap clean EXIT
clean
docker network create $net >/dev/null
packages() { docker exec -u root "$1" sh -c "apt-get update -qq && apt-get install -y -qq --allow-downgrades timescaledb-2-postgresql-16='$2' timescaledb-2-loader-postgresql-16='$2'" >/dev/null 2>&1; }
sql() { docker exec "$1" psql -XAt -d postgres -c "$2" 2>&1; }
ready() { for _ in $(seq 60); do docker exec "$1" pg_isready -q -h 127.0.0.1 && return; sleep 0.5; done; exit 1; }
for c in $p $r; do docker run -d --name $c --network $net --user postgres --entrypoint sleep $image 3600 >/dev/null; done
packages $p "$old" & packages $r "$old" & wait
docker exec $p sh -c "initdb -D /tmp/d >/dev/null && printf \"shared_preload_libraries='timescaledb'\nlisten_addresses='*'\nlog_min_messages=fatal\n\" >> /tmp/d/postgresql.conf && printf 'host all all all trust\nhost replication all all trust\n' >> /tmp/d/pg_hba.conf && pg_ctl -D /tmp/d -w -l /tmp/log start >/dev/null"
ready $p
sql $p "CREATE EXTENSION timescaledb" >/dev/null 2>&1
sql $p "CREATE TABLE t (ts timestamptz NOT NULL, v int) WITH (tsdb.hypertable, tsdb.partition_column='ts')" >/dev/null
sql $p "INSERT INTO t SELECT now() - g * interval '1 minute', g FROM generate_series(1, 5000) g" >/dev/null
docker exec $r sh -c "pg_basebackup -h $p -U postgres -D /tmp/d -R -X stream && pg_ctl -D /tmp/d -w -l /tmp/log start >/dev/null"
ready $r
show() { for c in $p $r; do echo "  ${c#dbre-up-}: $(sql $c "SELECT extversion FROM pg_extension WHERE extname='timescaledb'" | tail -1) | rows: $(sql $c 'SELECT count(*) FROM t' | tail -1 | cut -c1-130)"; done; }
echo "start"; show
echo "WRONG ORDER: new package on the primary only, then update the extension"
packages $p "$new"
echo "  $(docker exec $p psql -X -d postgres -c "ALTER EXTENSION timescaledb UPDATE TO '2.32.3'" 2>&1 | tail -1)"
sleep 2; show
echo "FIX: new package on the replica, no restart"
packages $r "$new"; show
