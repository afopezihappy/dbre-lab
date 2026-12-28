#!/bin/bash
# D10, on ops1: waits until the slot is used again and holds almost nothing.
set -euo pipefail
for _ in $(seq 60); do
  line=$(/usr/local/bin/rds-sql master -At -F ' ' -c "SELECT active, wal_status, pg_wal_lsn_diff(pg_current_wal_lsn(), confirmed_flush_lsn)::bigint / 1048576 FROM pg_replication_slots WHERE slot_name = 'app_reference'")
  echo "$(date -u +%H:%M:%S) active=${line%% *} status=$(cut -d' ' -f2 <<<"$line") MB behind=${line##* }"
  [[ $line == t\ *\ 0 ]] && exit 0
  sleep 1
done
exit 1
