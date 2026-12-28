#!/bin/bash
# Stops all lab servers and RDS. Deletes nothing. Disks, addresses, load balancer, proxy and NAT gateway stay and still cost money.
#   park.sh <aws profile>
# Both sides stop together: with only the subscriber stopped, RDS would keep WAL until its disk is full.
# AWS starts a stopped RDS instance again by itself after 7 days.
set -euo pipefail
cd "$(dirname "$0")/.."
aws=(aws --profile "${1:?usage: park.sh <aws profile>}" --region us-east-1)
ids() { for name in "$@"; do jq -er --arg n "$name" '[.all.children[].hosts[$n] // empty][0].ansible_host' .lab/inventory.json; done; }
stop() { # shellcheck disable=SC2046
  "${aws[@]}" ec2 stop-instances --instance-ids $(ids "$@") --query 'length(StoppingInstances)' --output text >/dev/null
  "${aws[@]}" ec2 wait instance-stopped --instance-ids $(ids "$@"); echo "$(date -u +%T) stopped: $*"; }
echo "$(date -u +%T) start"
stop ops1 mon1            # first the writers, so the databases stop quietly
stop pg1 pg2 pg3          # then the databases, while etcd still answers
"${aws[@]}" rds stop-db-instance --db-instance-identifier "$(scripts/lab-name.sh)-app" --query DBInstance.DBInstanceStatus --output text
stop etcd1 etcd2 etcd3
until [ "$("${aws[@]}" rds describe-db-instances --db-instance-identifier "$(scripts/lab-name.sh)-app" --query 'DBInstances[0].DBInstanceStatus' --output text)" = stopped ]; do sleep 15; done
echo "$(date -u +%T) stopped: RDS"
echo "PARKED"
