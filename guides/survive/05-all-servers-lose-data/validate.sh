#!/bin/bash
source "$(dirname "$0")/../lib.sh"
healthy_cluster
check "backup status code" 0 "$(on "$(primary)" "sudo -u postgres pgbackrest --stanza=dbre-lab info --output=json" | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["status"]["code"])')"
check "devices" 100 "$(sql 'SELECT count(*) FROM app.devices')"
lines=$(scripts/play.sh rds.yml --tags compare | grep -oE '[a-z_]+\|[0-9]+\|[0-9a-f]{32}' | sort)
check "tables that are equal on both sides" 3 "$(uniq -d <<< "$lines" | wc -l | tr -d ' ')"
end
