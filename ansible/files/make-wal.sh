#!/bin/bash
# D10, on ops1: writes about 260 MB of WAL per round into a table that is not published.
#   make-wal <rounds>
set -euo pipefail
/usr/local/bin/rds-sql lab_migrator -q -c "CREATE TABLE IF NOT EXISTS app.load (id int, filler text)"
for i in $(seq "$1"); do
  /usr/local/bin/rds-sql lab_migrator -q -c "INSERT INTO app.load SELECT g, repeat('x', 1000) FROM generate_series(1, 240000) g" -c "TRUNCATE app.load"
  echo "$(date -u +%H:%M:%S) round $i: $(/usr/local/bin/rds-sql master -At -F ' ' -c "SELECT wal_status, pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) || ' kept', pg_size_pretty(safe_wal_size) || ' until the cap' FROM pg_replication_slots WHERE slot_name = 'app_reference'")"
done
