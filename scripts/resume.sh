#!/bin/bash
# Starts everything that park.sh stopped, and checks that the lab works again.
#   resume.sh <aws profile>
set -euo pipefail
cd "$(dirname "$0")/.."
aws=(aws --profile "${1:?usage: resume.sh <aws profile>}" --region us-east-1)
began=$SECONDS
rds="$(scripts/lab-name.sh)-app"
say() { echo "$(date -u +%T) +$((SECONDS - began))s $*"; }
status() { "${aws[@]}" rds describe-db-instances --db-instance-identifier "$rds" --query 'DBInstances[0].DBInstanceStatus' --output text; }
[ "$(status)" = stopped ] && "${aws[@]}" rds start-db-instance --db-instance-identifier "$rds" --query DBInstance.DBInstanceStatus --output text
# shellcheck disable=SC2046
"${aws[@]}" ec2 start-instances --instance-ids $(jq -r '.all.children[].hosts | to_entries[].value.ansible_host' .lab/inventory.json) --query 'length(StartingInstances)' --output text
say "servers and RDS told to start"
cd ansible
export ANSIBLE_TIMEOUT=15 # a connection that hangs must not stop the wait below
for _ in $(seq 60); do [ "$(ansible all -m ping -o 2>/dev/null | grep -c SUCCESS)" = 8 ] && break; sleep 5; done
say "servers that answer: $(ansible all -m ping -o 2>/dev/null | grep -c SUCCESS) of 8"
for _ in $(seq 36); do
  list=$(ansible pg1 -b -m command -a "/usr/local/bin/pctl list" 2>/dev/null || true)
  [ "$(grep -cE 'streaming|Leader' <<< "$list")" = 3 ] && break; sleep 5
done
say "cluster:"; grep '^|' <<< "$list"
until [ "$(status)" = available ]; do sleep 10; done
say "RDS is available"
# The canary and the live feed get new one-time passwords here. The old ones were in memory only.
../scripts/play.sh monitoring.yml > ../.lab/resume.log 2>&1 || true
grep -E "fatal|failed=" ../.lab/resume.log | grep -vE "unreachable=0 +failed=0" && { say "PROBLEM: monitoring.yml, see .lab/resume.log"; exit 1; }
say "live feed and monitoring are set up again"
../scripts/play.sh replication-status.yml | grep '^  *"' || true
[ "$(grep -cE 'streaming|Leader' <<< "$list")" = 3 ] || { say "PROBLEM: the cluster is not complete"; exit 1; }
[ "$(../scripts/play.sh pooler-primary-test.yml | grep -c PASS)" = 3 ] || { say "PROBLEM: PgBouncer tests"; exit 1; }
say "RESUMED: 3 of 3 in the cluster, 3 of 3 PgBouncer tests"
