#!/bin/bash
# Patroni calls this with: <action> <role> <cluster>.
# PgBouncer remembers what PostgreSQL told it when it first connected, such as "I am a replica", and
# repeats that to new clients. After a promotion that is wrong. RECONNECT makes it ask again.
set -uo pipefail
log() { logger -t pooler-role-change "$*"; }
systemctl is-active -q pgbouncer || exit 0
[ "${2:-}" = primary ] && want=f || want=t
for _ in $(seq 60); do  # wait until PostgreSQL really has the new role
  [ "$(psql -XAt -h /run/postgresql -d postgres -c 'SELECT pg_is_in_recovery()' 2>/dev/null)" = "$want" ] && break
  sleep 0.5
done
if sudo -n -u pgbouncer /usr/bin/psql -X -h /run/pgbouncer -p 6432 -U pgbouncer pgbouncer -c RECONNECT >/dev/null; then
  log "role is now ${2:-unknown}, PgBouncer asked to reconnect"
else
  log "ERROR: role is now ${2:-unknown}, but PgBouncer could not be told"; exit 1
fi
