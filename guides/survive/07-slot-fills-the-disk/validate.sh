#!/bin/bash
source "$(dirname "$0")/../lib.sh"
check "subscription is running" t "$(sql "SELECT pid IS NOT NULL FROM pg_stat_subscription WHERE subname = 'app_reference' AND relid IS NULL")"
state=$(scripts/play.sh replication-status.yml | grep -oE 'app_reference +\| [tf] +\| [a-z]+' | head -1 | tr -s ' ')
check "slot on RDS" "app_reference | t | reserved" "$state"
end
