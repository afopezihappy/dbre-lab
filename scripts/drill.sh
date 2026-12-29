#!/bin/bash
# One failure drill from start to end: checks that the lab is healthy, breaks it, measures, repairs and checks again.
#   drill.sh <aws profile> <scenario>     scenarios: see the list below
#   drill.sh <aws profile> repair         only repairs what a stopped drill left behind
# Only for a lab. It repairs in every case, also when a step fails or somebody stops the job.
# The report is in .lab/drill-report.txt. Its last line is the result.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
export profile=${1:?usage: drill.sh <aws profile> <scenario>}
scenario=${2:?usage: drill.sh <aws profile> <scenario>}
survive=guides/survive
source "$survive/lib.sh"
# Jenkins starts servers with the deploy role of the lab, which can touch only servers with the tag of that lab.
power=$(cat .lab/power-profile 2> /dev/null || echo "$profile")
report=.lab/drill-report.txt
: > "$report"
say() { echo "$*" | tee -a "$report"; }
broken='' bad=0

stopped_servers() { # names of the lab servers that have no power
  local ids
  ids=$(jq -r '[.all.children[].hosts[].ansible_host] | join(" ")' .lab/inventory.json)
  # shellcheck disable=SC2086
  aws ec2 describe-instances --profile "$power" --region us-east-1 --instance-ids $ids \
    --filters Name=instance-state-name,Values=stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text | tr '\t' '\n' |
    while read -r id; do [ -z "$id" ] || jq -r --arg id "$id" '.all.children[].hosts | to_entries[] | select(.value.ansible_host == $id) | .key' .lab/inventory.json; done
}
repair_power() {
  local names
  names=$(stopped_servers) || return 1
  [ -n "$names" ] || { echo "no server is off"; return 0; }
  # shellcheck disable=SC2086
  scripts/power-on.sh "$power" $names
}
start_etcd() { for n in 1 2 3; do on "etcd$n" 'systemctl start etcd'; done; }
drop_note() { # the drill's column: first on the publisher, then on the copy
  on ops1 "/usr/local/bin/rds-sql lab_migrator -q -c 'ALTER TABLE app.devices DROP COLUMN IF EXISTS survive_note'"
  sql 'ALTER TABLE app.devices DROP COLUMN IF EXISTS survive_note'
}
add_note() { sql 'ALTER TABLE app.devices ADD COLUMN IF NOT EXISTS survive_note text'; }
no_write_lost() { # the client's own count, in the output of the drill
  local gap
  gap=$(sed -nE 's/.*longest gap without a confirmed write: ([0-9.]+) s.*/\1/p' "$1")
  check "confirmed writes that are missing" 0 "$(sed -nE 's/.*confirmed but missing afterwards: ([0-9]+).*/\1/p' "$1")"
  if awk -v g="${gap:-999}" -v max="$2" 'BEGIN { exit !(g <= max) }'; then echo "PASS  without a confirmed write: $gap s, goal $2 s or less"
  else echo "FAIL  without a confirmed write: ${gap:-unknown} s, goal $2 s or less"; failed=1; fi
}

# Each scenario has: break_, measure_ (gets the output of break_), repair_, validate_
case $scenario in
  primary-failover | zone-loss)
    [ "$scenario" = zone-loss ] && folder=02-zone-loss || folder=01-primary-failover
    break_() { "$survive/$folder/inject.sh"; }
    measure_() { no_write_lost "$1" 60; }
    repair_() { repair_power; }
    validate_() { "$survive/$folder/validate.sh"; } ;;
  etcd-majority-lost)
    break_() { "$survive/03-etcd-majority-lost/inject.sh"; }
    measure_() { no_write_lost "$1" 5; }
    repair_() { start_etcd; }
    validate_() { "$survive/03-etcd-majority-lost/validate.sh"; } ;;
  dropped-table)
    break_() { scripts/play.sh drill-d5.yml; }
    measure_() { check "every row is back" 1 "$(grep -c 'RESULT: PASS' "$1")"; }
    repair_() { sql 'DROP TABLE IF EXISTS drill_customers' postgres; }
    validate_() { healthy_cluster; left=0; for s in pg1 pg2 pg3; do left=$((left + $(on $s 'ls -d /pgdata/d5 2>/dev/null | wc -l'))); done
      check "restored copies left on the servers" 0 "$left"; end; } ;;
  broken-replication)
    break_() { drop_note; "$survive/06-broken-replication/inject.sh"; sleep 20; scripts/play.sh replication-status.yml; }
    measure_() { check "replication stopped, with the reason in the log" yes "$(grep -q 'missing replicated column' "$1" && echo yes || echo no)"; }
    repair_() { add_note; }
    validate_() { "$survive/06-broken-replication/validate.sh"; }
    clean_() { drop_note; } ;;
  slot-fills-disk)
    break_() { "$survive/07-slot-fills-the-disk/inject.sh"; scripts/play.sh replication-status.yml; }
    measure_() { check "subscriber is off and the slot is still usable" yes "$(grep -qE 'app_reference +\| f +\| (reserved|extended)' "$1" && echo yes || echo no)"; }
    repair_() { scripts/play.sh subscription.yml -e do=enable > /dev/null; }
    validate_() { "$survive/07-slot-fills-the-disk/validate.sh"; } ;;
  too-many-connections)
    break_() { scripts/play.sh pool-test.yml -e client=etcd3; }
    measure_() { check "clients refused through PgBouncer" 0 "$(grep -iE 'pgbouncer|6432|pool' "$1" | sed -nE 's/.*refused=([0-9]+).*/\1/p' | tail -1)"; }
    repair_() { :; }
    validate_() { "$survive/01-primary-failover/validate.sh"; } ;;
  rds-failover)
    break_() { scripts/play.sh drill-d7.yml -e "aws_profile=$power"; }
    measure_() { check "same rows on RDS and on the cluster" 1 "$(grep -c '| PASS' "$1")"; }
    repair_() { :; }
    validate_() { "$survive/07-slot-fills-the-disk/validate.sh" | sed '/^RESULT/d' || failed=1
      check "RDS is seen by the monitoring" 1 "$(on mon1 "curl -s '127.0.0.1:9090/api/v1/query?query=up%7Binstance%3D%22rds%22%7D'" | grep -oE '"[01]"\]' | tr -dc 01)"
      [ $failed = 0 ]; }
    clean_() { scripts/play.sh drill-clean.yml > /dev/null; } ;;
  repair)
    repair_power 2>&1 | tee -a "$report"; start_etcd; scripts/play.sh subscription.yml -e do=enable > /dev/null
    for _ in 1 2 3 4 5 6 7 8 9; do (ready_to_break) > /dev/null 2>&1 && break; sleep 10; repair_power 2>&1 | tee -a "$report"; done # AWS shows a lost server late
    healthy_cluster 2>&1 | tee -a "$report"; "$survive/07-slot-fills-the-disk/validate.sh" 2>&1 | tee -a "$report"
    grep -q '^FAIL' "$report" && { say "RESULT: FAIL, the lab still needs a person"; exit 1; }
    rm -f .lab/drill-open; say "RESULT: PASS, the lab is healthy"; exit 0 ;;
  *) echo "scenarios: primary-failover zone-loss etcd-majority-lost dropped-table broken-replication slot-fills-disk too-many-connections rds-failover repair"; exit 2 ;;
esac

always() { # the last chance to repair, if the drill ended early
  [ -z "$broken" ] || { trap - EXIT; echo "The drill ended early. Repairing."; repair_; say "RESULT: FAIL, the drill ended early. Repair was tried, start 'repair' to check it"; }
}
trap always EXIT
trap 'exit 1' INT TERM HUP

say "DRILL $scenario on $(scripts/lab-name.sh), $(date -u +'%F %T') UTC"
export failed=0
(ready_to_break) || { say "RESULT: NOT STARTED, the lab is not healthy"; exit 1; }
[ -z "$(stopped_servers)" ] || { say "RESULT: NOT STARTED, a server of the lab is off"; exit 1; }

say "--- break it"
out=$(mktemp)
broken=yes
touch .lab/drill-open # Jenkins looks for it, and starts the repair if the drill could not end
break_ 2>&1 | tee "$out" | tee -a "$report"
[ "${PIPESTATUS[0]}" = 0 ] || { say "FAIL  the drill itself reported an error"; bad=1; }
say "--- measured"
export failed=0
measure_ "$out" > "$out.m"; tee -a "$report" < "$out.m"
grep -q '^FAIL' "$out.m" && bad=1

say "--- repair, $(date -u +%T) UTC"
start=$SECONDS
repair_ 2>&1 | tee -a "$report"
for try in 1 2 3 4 5 6; do # a server needs some seconds to come back
  if (validate_) > "$out.v" 2>&1; then break; fi
  sleep 10
done
broken=''
sed '/^RESULT/d' "$out.v" | tee -a "$report"
grep -q '^FAIL' "$out.v" || rm -f .lab/drill-open
if grep -q '^FAIL' "$out.v" || ! grep -q '^PASS' "$out.v"; then bad=1; else say "healthy again after $((SECONDS - start)) s, try $try"; fi
if declare -F clean_ > /dev/null; then clean_ > /dev/null 2>&1 || { say "FAIL  could not remove what the drill made"; bad=1; }; fi
rm -f "$out" "$out.m" "$out.v"
[ $bad = 0 ] && say "RESULT: PASS" || say "RESULT: FAIL"
exit $bad
