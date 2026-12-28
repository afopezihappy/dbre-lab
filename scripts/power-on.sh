#!/bin/bash
# Powers lab servers back on after a drill and waits until all three databases are in the cluster.
# Usage: power-on.sh <aws profile> <server> [<server> ...]
set -euo pipefail
cd "$(dirname "$0")/../ansible"
aws=(aws --profile "${1:?usage: power-on.sh <aws profile> <server> ...}" --region us-east-1)
shift
ids=()
for name in "$@"; do
  ids+=("$(jq -er --arg n "$name" '[.all.children[].hosts[$n] // empty][0].ansible_host' ../.lab/inventory.json)")
done
"${aws[@]}" ec2 wait instance-stopped --instance-ids "${ids[@]}"
"${aws[@]}" ec2 start-instances --instance-ids "${ids[@]}" --query 'StartingInstances[].CurrentState.Name' --output text
echo "powered on $* at $(date -u +%T)"
# Ask a server that stayed up.
for asker in pg1 pg2 pg3; do [[ " $* " == *" $asker "* ]] || break; done
ansible "$asker" -b -m shell -a '
  for i in $(seq 1 11); do
    [ "$(/usr/local/bin/pctl list | grep -cE "streaming|Leader")" = 3 ] && break
    sleep 5
  done
  echo "checked at $(date -u +%T)"; /usr/local/bin/pctl list'
