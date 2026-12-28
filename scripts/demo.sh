#!/bin/bash
# The 15-minute demo. The words to say are in docs/demo.md, with the same step numbers.
#   demo.sh prepare <aws profile>   10 minutes before: checks AWS, builds the local database with the fault
#   demo.sh run                     the show. Press Enter to go to the next step
#   demo.sh run 5 6                 only these steps, to practise them. Steps 2 to 4 need each other
#   demo.sh finish <aws profile>    afterwards: powers the stopped server on, removes the local database
# AUTO=1 demo.sh run                runs without waiting, to measure the commands
set -euo pipefail
cd "$(dirname "$0")/.."
db=lesson-show
state=.lab/demo-victim
began=$SECONDS
sql() { docker exec -i $db psql -X -P footer=off -d telemetry "$@"; }
members() { (cd ansible; for s in pg1 pg2 pg3; do ansible "$s" -b -m command -a "/usr/local/bin/pctl list" 2>/dev/null | grep '^|' && break; done); }
step() {
  if [ -n "${shown:-}" ] && [ -z "${AUTO:-}" ]; then read -rp $'\n[Enter] ' _; fi
  shown=1
  printf '\n\033[1m=== %s. %s   (%d:%02d)\033[0m\n' "$1" "$2" $(((SECONDS - began) / 60)) $(((SECONDS - began) % 60))
}
gap() {
  sql -c "SELECT count(*) FILTER (WHERE hours_wrong > 0) AS devices_wrong, sum(hours_wrong) AS hours_wrong, round(sum(raw_kwh) FILTER (WHERE device_id <= 10), 1) AS made_kwh,
    round(sum(shown_kwh) FILTER (WHERE device_id <= 10), 1) AS shown_kwh FROM monitor.aggregate_gap()"
}
run_jobs() {
  sql -At -c "SELECT format('CALL run_job(%s);', job_id) FROM timescaledb_information.jobs WHERE proc_name = 'policy_refresh_continuous_aggregate'
    ORDER BY hypertable_name = 'readings_1h', job_id" | sql -q -v ON_ERROR_STOP=1
  echo "every refresh job finished without an error"
}
old() { sql -At -c "SELECT count(*) || ' hourly totals older than 90 days' FROM telemetry.readings_1h WHERE bucket < now() - interval '90 days'"; }

s1() {
  step 1 "The platform: three database servers, one primary"
  members
}
s2() {
  step 2 "Break it: a site was offline for 5 days and sends everything"
  gap
  sql -c "INSERT INTO telemetry.readings SELECT * FROM not_sent ON CONFLICT DO NOTHING"
  run_jobs
  sql -c "SELECT j.hypertable_name, config ->> 'start_offset' AS looks_back FROM timescaledb_information.jobs j WHERE proc_name = 'policy_refresh_continuous_aggregate' ORDER BY job_id"
}
s3() {
  step 3 "Find it: compare the totals with the raw readings"
  gap
}
s4() {
  step 4 "Fix it: a second refresh policy"
  grep -v '^--' sql/migrations/V14__late_readings.sql
  old
  sql -q < sql/migrations/V14__late_readings.sql > /dev/null
  run_jobs
  gap
  old
}
s5() {
  step 5 "The obvious fix, stopped before production"
  grep -E '^(DROP|CREATE)' pipeline/examples/rebuild_totals.sql
  python3 pipeline/check.py pipeline/examples/rebuild_totals.sql || true
}
s6() {
  step 6 "On AWS: cut the power of the primary while a client writes"
  list=$(members); echo "$list"
  victim=$(awk -F'|' '/Leader/ { gsub(/ /, "", $2); print $2 }' <<< "$list")
  [ "$(grep -cE 'streaming|Leader' <<< "$list")" = 3 ] && [[ $victim =~ ^pg[123]$ ]] && grep -q 'Sync Standby' <<< "$list" ||
    { echo "STOPPED: the cluster is not complete. Run: scripts/demo.sh finish <aws profile>"; exit 1; }
  echo "$victim" > $state
  echo "the power of $victim goes off 20 seconds after the writes start"
  scripts/play.sh drill.yml -e client=etcd3 -e event=power -e path=direct -e "{\"victims\":[\"$victim\"]}" | grep -E '^ +"' || true
  members
}
s7() {
  step 7 "Still correct: the totals on AWS"
  scripts/play.sh run-sql.yml -e file=simulation/live-gap.sql | grep '|'
}

case ${1:-} in
prepare)
  profile=${2:?usage: demo.sh prepare <aws profile>}
  python3 simulation/lesson/setup.py show &
  list=$(members); echo "$list"
  passed=$(scripts/play.sh pooler-primary-test.yml | grep -c PASS || true)
  running=$(aws ec2 describe-instances --profile "$profile" --region us-east-1 --filters Name=tag:Project,Values="$(scripts/lab-name.sh)" Name=instance-state-name,Values=running --query 'length(Reservations[].Instances[])' --output text)
  wait $!
  echo "servers running: $running of 8, in the cluster: $(grep -cE 'streaming|Leader' <<< "$list") of 3, PgBouncer tests passed: $passed of 3"
  [ "$running" = 8 ] && [ "$passed" = 3 ] && [ "$(grep -cE 'streaming|Leader' <<< "$list")" = 3 ] || { echo "NOT READY"; exit 1; }
  echo "READY"
  ;;
run)
  shift
  for n in ${*:-1 2 3 4 5 6 7}; do "s$n"; done
  printf '\n\033[1m=== END   (%d:%02d)\033[0m\n' $(((SECONDS - began) / 60)) $(((SECONDS - began) % 60))
  ;;
finish)
  profile=${2:?usage: demo.sh finish <aws profile>}
  if [ -f $state ]; then scripts/power-on.sh "$profile" "$(cat $state)" | grep -E '^\||powered|checked'; rm $state; fi
  docker rm -f $db
  ;;
*) sed -n '2,8p' "$0"; exit 2 ;;
esac
