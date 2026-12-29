#!/bin/bash
# Sends a mail through the alert topic of the lab: tell.sh <lab> <text>
set -euo pipefail
cd "$(dirname "$0")/.."
topic=$(jq -er '.all.vars.alert_topic | select(. != "")' .lab/inventory.json)
aws sns publish --topic-arn "$topic" --subject "${2:0:99}" --message "$2. See the job in Jenkins." > /dev/null
echo "mail sent for $1"
