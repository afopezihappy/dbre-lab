#!/bin/bash
source "$(dirname "$0")/../lib.sh"
check "subscription is running" t "$(sql "SELECT pid IS NOT NULL FROM pg_stat_subscription WHERE subname = 'app_reference' AND relid IS NULL")"
check "rows with the new value on the cluster" 3 "$(sql "SELECT count(*) FROM app.devices WHERE survive_note = 'x'")"
lines=$(scripts/play.sh rds.yml --tags compare | grep -oE '[a-z_]+\|[0-9]+\|[0-9a-f]{32}' | sort)
check "tables that are equal on both sides" 3 "$(uniq -d <<< "$lines" | wc -l | tr -d ' ')"
end
