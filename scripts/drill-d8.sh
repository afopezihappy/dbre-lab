#!/bin/bash
# D8, point-in-time restore of RDS. A restore always makes a second instance, production stays up.
#   drill-d8.sh restore <profile> <UTC time, 2026-12-26T01:02:03Z>    drill-d8.sh delete <profile>
set -euo pipefail
name=dbre-lab-app-restore
rds() { aws rds "$1" --profile "$profile" --region us-east-1 "${@:2}"; }
now() { date -u +%H:%M:%S; }
profile=$2
if [ "$1" = delete ]; then
  rds delete-db-instance --db-instance-identifier $name --skip-final-snapshot --delete-automated-backups \
    --query DBInstance.DBInstanceStatus --output text
  exit
fi
at=$3 start=$SECONDS
until [[ "$(rds describe-db-instances --db-instance-identifier dbre-lab-app --query 'DBInstances[0].LatestRestorableTime' --output text)" > "${at%Z}" ]]; do
  echo "$(now) RDS cannot restore to that moment yet"; sleep 20
done
echo "$(now) restorable after $((SECONDS - start)) s"
group=$(rds describe-db-instances --db-instance-identifier dbre-lab-app --query 'DBInstances[0].VpcSecurityGroups[0].VpcSecurityGroupId' --output text)
rds restore-db-instance-to-point-in-time --source-db-instance-identifier dbre-lab-app \
  --target-db-instance-identifier $name --restore-time "$at" --db-instance-class db.t4g.medium --no-multi-az \
  --db-subnet-group-name dbre-lab-app --db-parameter-group-name dbre-lab-app-pg16 --vpc-security-group-ids "$group" \
  --no-publicly-accessible --enable-iam-database-authentication --tags Key=Project,Value=dbre-lab \
  --query DBInstance.DBInstanceStatus --output text
last=
while :; do
  s=$(rds describe-db-instances --db-instance-identifier $name --query 'DBInstances[0].DBInstanceStatus' --output text)
  [ "$s" = "$last" ] || { echo "$(now) $s, $((SECONDS - start)) s"; last=$s; }
  [ "$s" = available ] && break
  sleep 10
done
