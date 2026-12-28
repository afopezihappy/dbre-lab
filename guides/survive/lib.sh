#!/bin/bash
# Shared by all scenarios. Source it, do not run it.
set -uo pipefail
root=$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)
cd "$root" || exit 1
failed=0
on() { (cd ansible && ansible "$1" -b -m shell -a "cd / && $2" 2>/dev/null) | sed -n '/ | CHANGED | /,$p' | tail -n +2; }
members() { local out; for s in pg1 pg2 pg3; do out=$(on "$s" "/usr/local/bin/pctl list" | grep '^|') && { echo "$out"; return; }; done; }
primary() { members | awk -F'|' '/Leader/ { gsub(/ /, "", $2); print $2 }'; }
sql() { on "$(primary)" "sudo -u postgres psql -XAt -d ${2:-telemetry} -c \"$1\""; }
check() { # check "what" "wanted" "found"
  if [ "$2" = "$3" ]; then echo "PASS  $1: $3"; else echo "FAIL  $1: wanted $2, found ${3:-nothing}"; failed=1; fi
}
healthy_cluster() {
  local list; list=$(members)
  check "servers in the cluster" 3 "$(grep -cE 'streaming|Leader' <<< "$list")"
  check "primary" 1 "$(grep -c Leader <<< "$list")"
  check "synchronous replica" 1 "$(grep -c 'Sync Standby' <<< "$list")"
}
ready_to_break() { # stops unless the cluster is complete, so that two failures never add up
  victim=$(primary)
  healthy_cluster > /dev/null
  for n in 1 2 3; do [ "$(on etcd$n 'systemctl is-active etcd')" = active ] || failed=1; done
  [[ $failed = 0 && $victim =~ ^pg[123]$ ]] || { echo "Nothing done: the cluster is not complete. Repair it first."; exit 1; }
}
end() { [ $failed = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL"; exit $failed; }
