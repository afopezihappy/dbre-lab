#!/bin/bash
# DESTROYS THE DATA of all three database servers. Lab only. Ask for it with: inject.sh yes-destroy-the-data
source "$(dirname "$0")/../lib.sh"
[ "${1:-}" = yes-destroy-the-data ] || { echo "Nothing done. Read the first line of this script."; exit 1; }
last=$(on "$(primary)" "sudo -u postgres pgbackrest --stanza=dbre-lab info --output=json" | python3 -c 'import json,sys; print(json.load(sys.stdin)[0]["status"]["code"])')
[ "$last" = 0 ] || { echo "Nothing done: the backups are not healthy."; exit 1; }
ready_to_break
scripts/play.sh drill.yml -e client=etcd3 -e event=lose_data -e delay=100 -e seconds=150 -e '{"victims":["pg1","pg2","pg3"]}' | grep -E '^ +"'
