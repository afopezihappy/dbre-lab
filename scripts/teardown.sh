#!/bin/bash
# Deletes the lab: servers, disks, RDS, load balancer, network and secrets.
# Keeps the account base (infra/bootstrap): state, keys, roles, budget and the backup buckets.
#   teardown.sh <aws profile> list    only shows what would go. Changes nothing
#   teardown.sh <aws profile>         shows it, asks, makes a last backup, deletes
set -euo pipefail
cd "$(dirname "$0")/.."
profile=${1:?usage: teardown.sh <aws profile> [list]}
mode=${2:-delete}
case $mode in list | delete) ;; *) echo "unknown mode $mode" >&2; exit 2 ;; esac
if [ -z "${AWAKE:-}" ] && command -v caffeinate > /dev/null; then AWAKE=1 exec caffeinate -i -s "$0" "$@"; fi
aws=(aws --profile "$profile" --region us-east-1)
mkdir -p .lab/build-logs
project=$(scripts/lab-name.sh)
say() { echo "$(date -u +%T) $*"; }

plan() { # stack
  terraform -chdir="infra/$1" init -input=false -backend-config=backend.hcl > /dev/null
  terraform -chdir="infra/$1" plan -destroy -input=false -no-color -out=teardown.tfplan > ".lab/build-logs/teardown-$1.log" 2>&1 ||
    { tail -5 ".lab/build-logs/teardown-$1.log" | sed -E 's/[0-9]{12}/XXXX/g'; exit 1; }
}
show() { # stack: how many of each kind
  echo "== $1"
  terraform -chdir="infra/$1" show -json teardown.tfplan |
    jq -r '.resource_changes[]? | select(.change.actions == ["delete"]) | .type' | sort | uniq -c
}
plan cluster; plan foundations
show cluster; show foundations
cat <<'T'

LOST FOR GOOD   the RDS database (no final snapshot), all disks, the monitoring history, the lab passwords
KEPT            infra/bootstrap: Terraform state, keys, roles, budget, both backup buckets. Everything on this Mac
T
[ "$mode" = list ] && { say "Nothing was deleted."; exit 0; }

read -r -p "Type 'delete $project' to delete all of this: " words
[ "$words" = "delete $project" ] || { say "Nothing was deleted."; exit 1; }

say "last backup of the cluster, into the bucket that stays"
if ! (cd ansible && ANSIBLE_TIMEOUT=15 ansible db -b -m command -a "sudo -u postgres /usr/local/bin/pg-backup full") > .lab/build-logs/teardown-backup.log 2>&1 ||
  ! grep -q 'backup command end: completed successfully' .lab/build-logs/teardown-backup.log; then
  read -r -p "The backup failed. Type 'without backup' to go on: " words
  [ "$words" = "without backup" ] || { say "Nothing was deleted."; exit 1; }
fi
plan cluster # the plan from above may be old by now
say "deleting servers, RDS and load balancer"
scripts/tf.sh apply cluster teardown
plan foundations
say "deleting network and secrets"
scripts/tf.sh apply foundations teardown

# From here on no script may believe that the old lab still exists.
stamp=$(date -u +%Y%m%d-%H%M%S)
for file in inventory.json build.done build-id known_hosts; do
  if [ -f ".lab/$file" ]; then mkdir -p ".lab/old-$stamp"; mv ".lab/$file" ".lab/old-$stamp/"; fi
done

say "what is left with the lab tag and costs money:"
f=(--filters Name=tag:Project,Values="$project")
left=$({
  "${aws[@]}" ec2 describe-instances "${f[@]}" Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text
  "${aws[@]}" ec2 describe-volumes "${f[@]}" --query 'Volumes[].VolumeId' --output text
  "${aws[@]}" ec2 describe-addresses "${f[@]}" --query 'Addresses[].AllocationId' --output text
  "${aws[@]}" ec2 describe-nat-gateways --filter Name=tag:Project,Values="$project" Name=state,Values=pending,available --query 'NatGateways[].NatGatewayId' --output text
  "${aws[@]}" elbv2 describe-load-balancers --query "LoadBalancers[?contains(LoadBalancerName,'$project-')].LoadBalancerName" --output text
  "${aws[@]}" rds describe-db-instances --query "DBInstances[?starts_with(DBInstanceIdentifier,'$project-')].DBInstanceIdentifier" --output text
  "${aws[@]}" rds describe-db-proxies --query "DBProxies[?contains(DBProxyName,'$project-')].DBProxyName" --output text
  "${aws[@]}" rds describe-db-snapshots --query "DBSnapshots[?starts_with(DBInstanceIdentifier,'$project-')].DBSnapshotIdentifier" --output text
} | tr '\t' '\n' | sed '/^$/d')
[ -z "$left" ] || { echo "$left"; say "RESULT: FAIL, these are still there"; exit 1; }
say "RESULT: PASS, nothing. Build again with: scripts/build-all.sh $profile"
