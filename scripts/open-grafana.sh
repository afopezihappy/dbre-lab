#!/bin/bash
# Opens a private way to Grafana on mon1: open-grafana.sh <aws profile>
# Then open http://localhost:3000 in the browser. Ctrl-C closes it. No port of mon1 is open to anyone.
set -euo pipefail
cd "$(dirname "$0")/.."
id=$(jq -er '[.all.children[].hosts.mon1 // empty][0].ansible_host' .lab/inventory.json)
exec aws ssm start-session --profile "${1:?usage: open-grafana.sh <aws profile>}" --region us-east-1 --target "$id" \
  --document-name AWS-StartPortForwardingSession --parameters '{"portNumber":["3000"],"localPortNumber":["3000"]}'
