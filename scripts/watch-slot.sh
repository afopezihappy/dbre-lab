#!/bin/bash
# D10: shows the alarm and the WAL that RDS keeps for the slot, every 15 s until the alarm
# reaches the wanted state.   watch-slot.sh <profile> ALARM|OK [max seconds]
set -euo pipefail
end=$((SECONDS + ${3:-900}))
aws() { command aws --profile "$profile" --region us-east-1 "$@"; }
profile=$1
while [ $SECONDS -lt $end ]; do
  state=$(aws cloudwatch describe-alarms --alarm-names dbre-lab-app-slot-wal --query 'MetricAlarms[0].StateValue' --output text)
  from=$(date -u -v-5M +%Y-%m-%dT%H:%M:%SZ) to=$(date -u +%Y-%m-%dT%H:%M:%SZ) line=
  for m in OldestReplicationSlotLag TransactionLogsDiskUsage FreeStorageSpace; do
    v=$(aws cloudwatch get-metric-statistics --namespace AWS/RDS --metric-name $m --dimensions Name=DBInstanceIdentifier,Value=dbre-lab-app \
      --start-time "$from" --end-time "$to" --period 60 --statistics Maximum --query 'sort_by(Datapoints,&Timestamp)[-1].Maximum' --output text)
    line+=" $m=$(awk -v v="$v" 'BEGIN { if (v == "None") print "none"; else printf "%.2fGB", v / 1024^3 }')"
  done
  echo "$(date -u +%H:%M:%S) alarm=$state$line"
  [ "$state" = "$2" ] && exit 0
  sleep 15
done
echo "not reached"; exit 1
