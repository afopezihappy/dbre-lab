#!/bin/bash
# Started by a timer on all three servers. Only the primary goes on, so one backup runs
# and it still runs after a failover. Full on Sunday, incremental on other days.
set -euo pipefail
if [ "$(psql -XAtc 'SELECT pg_is_in_recovery()')" != f ]; then
  echo "not the primary, nothing to do"
  exit 0
fi
type=${1:-$([ "$(date +%u)" = 7 ] && echo full || echo incr)}
exec pgbackrest --stanza=dbre-lab --type="$type" backup
