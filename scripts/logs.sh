#!/bin/bash
# Shows the logs of the lab: logs.sh <server or all> <service or all> <minutes> <problems|everything>
# Services: postgresql patroni pgbouncer pgbackrest etcd alerts. Reads only.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
server=${1:-all} service=${2:-all} minutes=${3:-60} level=${4:-problems}
[[ $server =~ ^(all|pg[1-3]|etcd[1-3]|ops1|mon1)$ && $service =~ ^(all|postgresql|patroni|pgbouncer|pgbackrest|etcd|alerts)$ && $minutes =~ ^[0-9]{1,4}$ && $level =~ ^(problems|everything)$ ]] ||
  { sed -n '2,3s/^# //p' "$0"; exit 2; }
if [ "$level" = problems ]; then filter='ERROR|FATAL|PANIC|WARN|CRITICAL|"level":"(warn|error|fatal)"|failed|promoted|demoted|leader' skip='no action\. I am'; else filter='.' skip='^$'; fi
hide='s/([Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd] +)(E?'"'"')[^'"'"']*/\1\2***/g; s/(SCRAM-SHA-256)[^ '"'"']*/\1***/g'
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
show() { # server, title, command
  local text
  text=$(cd ansible && ansible "$1" -b -m shell -a "cd / && { $3 ; } 2>&1 | grep -E '$filter' | grep -vE '$skip' | tail -40; true" 2>&1) || { echo "== $1 $2: no answer"; return 1; }
  text=$(sed -E '1,/ rc=[0-9]+ >>$/d' <<< "$text" | sed -E "$hide" | cut -c1-260)
  echo "== $1 $2, last $minutes min"
  echo "${text:-   nothing}"
}
wants() { [ "$service" = all ] || [ "$service" = "$1" ]; }
one_server() {
  local s=$1 bad=0
  case $s in
    pg*)
      wants postgresql && { show "$s" postgresql "find \$(sudo -u postgres psql -XAtc \"SELECT current_setting('data_directory')\")/log -type f -mmin -$minutes -exec awk -v from=\"\$(date -u -d '$minutes min ago' '+%F %T')\" 'substr(\$0,1,19) >= from' {} +" || bad=1; }
      wants patroni && { show "$s" patroni "journalctl -u patroni --no-pager -o cat --since '$minutes min ago'" || bad=1; }
      wants pgbouncer && { show "$s" pgbouncer "awk -v from=\"\$(date -u -d '$minutes min ago' '+%F %T')\" 'substr(\$0,1,19) >= from' /var/log/pgbouncer/pgbouncer.log" || bad=1; }
      wants pgbackrest && { show "$s" pgbackrest "find /var/log/pgbackrest -name '*.log' -mmin -$minutes -exec tail -n 60 {} +" || bad=1; } ;;
    etcd*) wants etcd && { show "$s" etcd "journalctl -u etcd --no-pager -o cat --since '$minutes min ago'" || bad=1; } ;;
    mon1) wants alerts && scripts/play.sh ops-run.yml -e on=mon1 -e script=monitoring/status.py | grep -E 'TARGETS|DOWN|RULE|FIRED|  yes' ;;
    ops1) wants alerts && { show "$s" services "journalctl -p warning --no-pager --since '$minutes min ago'" || bad=1; } ;;
  esac
  return $bad
}
servers=$([ "$server" = all ] && jq -r '.all.children[].hosts | keys[]' .lab/inventory.json | sort || echo "$server")
for s in $servers; do (one_server "$s" > "$work/$s" 2>&1 || touch "$work/failed") & done # all servers at the same time
wait
for s in $servers; do cat "$work/$s"; done
[ ! -e "$work/failed" ] || { echo "One server or more did not answer."; exit 1; }
