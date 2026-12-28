#!/bin/bash
# Fires alerts with real faults. Tests of one step run at the same time.
#   fire-alerts.sh sessions | services | replicas | limits
#   fire-alerts.sh slot                    the copy from RDS stops, loses its slot and is rebuilt, about 8 minutes
#   fire-alerts.sh rest <profile>          everything except "sessions", independent steps together
#   fire-alerts.sh power|silence <profile>  cuts the power of the primary; stops Prometheus
set -uo pipefail
cd "$(dirname "$0")/../ansible"
primary=$(ansible db -b -m command -a "sudo -u postgres psql -XAtc 'SELECT pg_is_in_recovery()'" | awk '/CHANGED/ {h=$1} $1=="f" {print h}')
[ -n "$primary" ] || { echo "no primary found"; exit 1; }
replicas=(); for s in pg1 pg2 pg3; do [ "$s" = "$primary" ] || replicas+=("$s"); done
sync=$(ansible "$primary" -b -m command -a "/usr/local/bin/pctl list" | awk -F'|' '/Sync Standby/ {gsub(/ /,"",$2); print $2}')
for async in "${replicas[@]}"; do [ "$async" = "$sync" ] || break; done
echo "primary $primary, synchronous $sync, other $async"
fire() { ansible "$1" -b -m script -a "../monitoring/fire.sh $2" | grep -oE '"[0-9]{2}:[0-9]{2}:[0-9]{2} [^"]*"|(ERROR|FATAL|unreachable|UNREACHABLE).*' | grep -vF '\r' & }
case ${1:?which step} in
  rest)     ../scripts/fire-alerts.sh slot & ../scripts/fire-alerts.sh services; ../scripts/fire-alerts.sh limits; wait
            ../scripts/fire-alerts.sh replicas; sleep 30; ../scripts/fire-alerts.sh power "$2"; exec ../scripts/fire-alerts.sh silence "$2" ;;
  sessions) fire "$primary" locks; fire "$primary" job; fire "$primary" archive; fire "$async" connections; fire ops1 disk; fire ops1 certificate; wait
            fire "$primary" slow ;;
  services) fire ops1 "stop simulator-live 110"; fire etcd3 "stop etcd 70"; fire "$async" "stop pgbouncer 60"; fire "$async" behind; fire "$primary" wal ;;
  again)    fire "$primary" locks; fire "$primary" job; fire "$async" behind; fire "$primary" wal ;;  # these passed only after a fix
  replicas) fire "$sync" "stop patroni 100"; fire "$async" "stop patroni 100" ;;
  limits)   ./../scripts/play.sh monitoring.yml --tags rules -e limit_xid_age=1 -e limit_backup_hours=0 -e limit_rds_free_gb=100 | grep -E "failed="
            sleep 40; ./../scripts/play.sh monitoring.yml --tags rules | grep -E "failed=" ;;
  slot)     ../scripts/play.sh subscription.yml -e do=disable | grep failed=[1-9]
            fire ops1 rdswal; wait
            for _ in $(seq 24); do  # RDS drops the slot at its next checkpoint, at most 5 minutes later
              ansible mon1 -m command -a "curl -s http://127.0.0.1:9090/api/v1/query?query=ALERTS%7Balertname=%22SlotLost%22%7D" | grep -q firing && { echo "slot lost $(date -u +%T)"; break; }; sleep 15
            done
            sleep 15; ../scripts/play.sh subscription.yml -e do=rebuild | grep -E "fatal|failed=[1-9]"; ../scripts/play.sh rds.yml --tags compare | grep -E "\|" ;;
  power)    ansible "$primary" -b -m command -a "systemd-run --on-active=2 /bin/sh -c 'echo o > /proc/sysrq-trigger'" >/dev/null; echo "power of $primary cut at about $(date -u +%T)"
            sleep 60; ../scripts/power-on.sh "${2:?aws profile}" "$primary" ;;
  silence)  state() { aws cloudwatch describe-alarms --profile "${1:?aws profile}" --region us-east-1 --alarm-names "$(../scripts/lab-name.sh)-monitoring-down" --query 'MetricAlarms[0].StateValue' --output text; }
            echo "before: $(state "$2")"; fire mon1 "stop prometheus 330"
            for want in ALARM OK; do for _ in $(seq 36); do sleep 15; [ "$(state "$2")" = $want ] && { echo "$want at $(date -u +%T)"; break; }; done; done ;;
esac
wait; echo "STEP DONE $(date -u +%T)"
