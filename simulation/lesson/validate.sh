#!/bin/bash
# Checks the practice task in the database lesson-practice. Changes nothing.   validate.sh [container]
set -uo pipefail
db=${1:-lesson-practice}; failed=0
ask() { docker exec -i "$db" psql -XAtq -d telemetry -c "$1" 2>&1; }
check() { if [ "$2" = "$3" ]; then echo "PASS  $1: $3"; else echo "FAIL  $1: wanted $2, found $3"; failed=1; fi; }
policies() { ask "SELECT count(*) FROM timescaledb_information.jobs WHERE proc_name = 'policy_refresh_continuous_aggregate' AND hypertable_name = '$1'
  AND (config ->> 'start_offset')::interval BETWEEN interval '30 days' AND interval '89 days'"; }
check "late readings that are not stored" 0 "$(ask "SELECT count(*) FROM not_sent n WHERE NOT EXISTS (SELECT FROM telemetry.readings r WHERE r.device_id = n.device_id AND r.ts = n.ts)")"
check "hours with wrong totals" 0 "$(ask "SELECT coalesce(sum(hours_wrong), 0) FROM monitor.aggregate_gap()")"
check "policy for late readings, 5 minute totals" 1 "$(policies readings_5m)"
check "policy for late readings, hourly totals" 1 "$(policies readings_1h)"
old=$(ask "SELECT count(*) FROM telemetry.readings_1h WHERE bucket < now() - interval '90 days'")
# The oldest total leaves the 90 days while you work, so a few more are fine. Fewer than at the start means loss.
if [ "$old" -ge 3590 ]; then echo "PASS  hourly totals older than 90 days: $old"; else echo "FAIL  hourly totals older than 90 days: wanted about 3600, found $old"; failed=1; fi
[ $failed = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL"
exit $failed
