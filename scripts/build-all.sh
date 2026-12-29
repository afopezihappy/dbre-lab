#!/bin/bash
# Builds the whole lab with one command, on top of the account base (infra/bootstrap).
#   build-all.sh <aws profile>          build, or go on after an error
#   build-all.sh <aws profile> check    only the checks, on a lab that runs
#   build-all.sh <aws profile> phase <name>    one part of the build, for a pipeline that shows each part (see phases below)
# Every finished step is written to .lab/build.done, so a second start goes on where the first one stopped.
# Terraform steps stop by themselves if a plan wants to delete or replace something.
set -euo pipefail
cd "$(dirname "$0")/.."
profile=${1:?usage: build-all.sh <aws profile> [check | phase <name>]}
mode=${2:-build}
# A Mac that falls asleep stops the build in the middle.
if [ -z "${AWAKE:-}" ] && command -v caffeinate > /dev/null; then AWAKE=1 exec caffeinate -i -s "$0" "$@"; fi
aws=(aws --profile "$profile" --region us-east-1)
mkdir -p .lab/build-logs && chmod 700 .lab
done_file=.lab/build.done
began=$SECONDS
say() { echo "$(date -u +%T) +$(((SECONDS - began) / 60))m$(((SECONDS - began) % 60))s  $*"; }
rds_job=''
stop() {
  say "STOPPED: $*"
  # Never leave Terraform alone in the middle of a change.
  if [ -n "$rds_job" ]; then say "waiting until RDS is finished"; wait "$rds_job" || true; fi
  exit 1
}

step() { # name, command... : runs it once, keeps its output, stops at the first error
  local name=$1 start=$SECONDS; shift
  if grep -qx "$name" "$done_file" 2> /dev/null; then say "done before  $name"; return; fi
  say "start        $name"
  if ! "$@" > ".lab/build-logs/$name.log" 2>&1; then
    tail -15 ".lab/build-logs/$name.log"
    stop "$name. Full output: .lab/build-logs/$name.log. Fix it and start the same command again."
  fi
  echo "$name" >> "$done_file"
  say "ok           $name ($((SECONDS - start))s)"
}
play() { scripts/play.sh "$@"; }

apply() { # stack [options]: plan, refuse any deletion, apply. New roles and rules need a moment until AWS accepts them.
  local try gone stack=$1; shift
  for try in 1 2 3 4; do
    [ "$try" = 1 ] || { echo "try $((try - 1)) failed, waiting 20 s"; sleep 20; }
    terraform -chdir="infra/$stack" init -input=false -no-color -backend-config=backend.hcl 2>&1 | grep -A3 Error && continue
    scripts/tf.sh plan "$stack" build "$@" || continue
    gone=$(terraform -chdir="infra/$stack" show -json build.tfplan |
      jq -r '.resource_changes[]? | select(.change.actions | index("delete")) | .address') || return 1
    [ -z "$gone" ] || { echo "The plan deletes or replaces:"; echo "$gone"; return 1; }
    scripts/tf.sh apply "$stack" build && return 0
  done
  return 1
}
no_changes() { # stack: the code and AWS must agree
  local code=0 changes
  terraform -chdir="infra/$1" plan -input=false -no-color -lock=false -detailed-exitcode -out=check.tfplan > /dev/null 2>&1 || code=$?
  [ $code = 0 ] && return 0
  [ $code = 2 ] || { echo "terraform plan $1 failed"; return 1; }
  changes=$(terraform -chdir="infra/$1" show -json check.tfplan | jq -r '.resource_changes[] | select(.change.actions != ["no-op"] and .change.actions != ["read"]) | .address')
  echo "$changes"
  # AWS deletes a mail subscription that nobody confirmed. The lab works without it, but no alert arrives.
  [ "$changes" = aws_sns_topic_subscription.email ] || return 1
  echo "NOTE: the alert mail was never confirmed"
}
access_rules() { # the roles name the network. Jenkins may not change roles, so there new-lab.sh has done this before
  no_changes bootstrap || apply bootstrap
}
preflight() {
  local tool file image quota used name
  for tool in terraform ansible aws session-manager-plugin jq openssl python3 docker; do
    command -v $tool > /dev/null || { echo "missing tool: $tool"; return 1; }
  done
  docker info > /dev/null 2>&1 || { echo "Docker is not running"; return 1; }
  "${aws[@]}" sts get-caller-identity --query Arn --output text > /dev/null || { echo "not signed in to AWS"; return 1; }
  for file in infra/{bootstrap,foundations,cluster}/{terraform.tfvars,backend.hcl}; do
    [ -f "$file" ] || { echo "missing settings file: $file"; return 1; }
  done
  for file in infra/{bootstrap,foundations,cluster}/terraform.tfvars; do
    name=$(sed -nE 's/^project *= *"(.*)"/\1/p' "$file")
    [ "${name:-dbre-lab}" = "$(scripts/lab-name.sh)" ] || { echo "$file belongs to another lab"; return 1; }
  done
  grep -qE '^nat_enabled *= *true' infra/foundations/terraform.tfvars || { echo "nat_enabled must be true"; return 1; }
  image=$(grep -oE 'ami-[0-9a-f]{17}' infra/cluster/variables.tf | head -1)
  [ "$("${aws[@]}" ec2 describe-images --image-ids "$image" --query 'Images[0].State' --output text)" = available ] ||
    { echo "the server image $image is gone"; return 1; }
  if [ "$mode" = build ] && ! terraform -chdir=infra/foundations state list 2> /dev/null | grep '^aws_eip' > /dev/null; then
    quota=$("${aws[@]}" service-quotas get-service-quota --service-code ec2 --quota-code L-0263D0A3 --query 'Quota.Value' --output text)
    used=$("${aws[@]}" ec2 describe-addresses --query 'length(Addresses)' --output text)
    [ "$used" -lt "${quota%.*}" ] || { echo "no free public IP: $used of ${quota%.*} in use"; return 1; }
  fi
  scripts/check-packages.sh
}
lab_key() { [ -f .lab/id_ed25519 ] || ssh-keygen -q -t ed25519 -N '' -C "$(scripts/lab-name.sh)" -f .lab/id_ed25519; }
lab_image() { # loads packages from three sites, so it tries twice
  docker image inspect dbre-lab/patroni-timescaledb:16 > /dev/null 2>&1 && return 0
  for _ in 1 2; do docker build --progress plain -t dbre-lab/patroni-timescaledb:16 docker/patroni && return 0; sleep 10; done
  return 1
}
no_drift() { lab_image && expect 1 NO.DRIFT scripts/play.sh drift.yml; }
answer() { # every server, over SSH inside Session Manager
  local n=0 want
  want=$(jq '[.all.children[].hosts | keys[]] | length' .lab/inventory.json)
  for _ in $(seq 60); do
    n=$(cd ansible && ANSIBLE_TIMEOUT=15 ansible all -m ping -o 2> /dev/null | grep -c SUCCESS || true)
    [ "$n" = "$want" ] && { echo "$n of $want servers answer"; return 0; }
    sleep 5
  done
  echo "only $n of $want servers answer"; return 1
}
complete() { # three members, one leader, two replicas that stream
  local list=''
  for _ in $(seq 60); do
    list=$(cd ansible && ansible pg1 -b -m command -a "/usr/local/bin/pctl list" 2> /dev/null || true)
    [ "$(grep -cE 'streaming|Leader' <<< "$list")" = 3 ] && { grep '^|' <<< "$list"; return 0; }
    sleep 5
  done
  echo "$list"; return 1
}
full_backup() { (cd ansible && ansible db -b -m command -a "sudo -u postgres /usr/local/bin/pg-backup full"); }

expect() { # how many lines, pattern, command... : no FAIL line allowed
  local want=$1 pattern=$2 out; shift 2
  out=$("$@" 2>&1) || { echo "$out"; return 1; }
  echo "$out"
  [ "$(grep -cE "$pattern" <<< "$out")" -ge "$want" ] && ! grep -qE '\bFAIL\b' <<< "$out"
}
same_rows() { # both databases print the same three fingerprints
  local lines
  lines=$(scripts/play.sh rds.yml --tags compare | grep -oE '[a-z_]+\|[0-9]+\|[0-9a-f]{32}' | sort | uniq -c)
  echo "$lines"
  [ "$(wc -l <<< "$lines" | tr -d ' ')" = 3 ] && [ -z "$(awk '$1 != 2' <<< "$lines")" ]
}
monitoring_up() { # Prometheus needs a minute or two before every target has answered
  local out='' n
  n=$(($(jq '[.all.children[].hosts | keys[]] | length' .lab/inventory.json) * 3))
  for _ in $(seq 12); do
    out=$(scripts/play.sh ops-run.yml -e on=mon1 -e script=monitoring/status.py 2>&1 || true)
    grep -qE "TARGETS $n of $n up" <<< "$out" && grep -q 'RULE ERRORS none' <<< "$out" && { echo "$out"; return 0; }
    sleep 10
  done
  echo "$out"; return 1
}
checks=(
  "complete-cluster|complete"
  "terraform-bootstrap|no_changes bootstrap"
  "terraform-foundations|no_changes foundations"
  "terraform-cluster|no_changes cluster"
  "permissions-cluster|expect 15 PASS scripts/play.sh run-sql.yml -e file=tests/permissions.sql"
  "permissions-rds|expect 10 PASS scripts/play.sh ops-run.yml -e script=tests/rds-permissions.sh"
  "pooler|expect 3 PASS scripts/play.sh pooler-primary-test.yml"
  "same-rows-on-rds|same_rows"
  "schema-drift|no_drift"
  "monitoring|monitoring_up"
)
run_checks() { # all of them at the same time. They do not depend on each other
  local entry name jobs='' job bad=0
  for entry in "${checks[@]}"; do
    name=${entry%%|*}
    (
      # shellcheck disable=SC2086
      if ${entry#*|} > ".lab/build-logs/check-$name.log" 2>&1; then echo "PASS  $name$(sed -n 's/^NOTE: / - /p' ".lab/build-logs/check-$name.log")"
      else echo "FAIL  $name, see .lab/build-logs/check-$name.log"; exit 1; fi
    ) &
    jobs="$jobs $!"
  done
  for job in $jobs; do wait "$job" || bad=1; done
  return $bad
}

if [ "$mode" = check ]; then
  preflight > .lab/build-logs/preflight.log 2>&1 && echo "PASS  preflight" || { echo "FAIL  preflight"; tail -3 .lab/build-logs/preflight.log; exit 1; }
  # First alone: next to ten checks it takes the whole small worker, and connections time out
  lab_image > .lab/build-logs/image.log 2>&1 && echo "PASS  image" || { echo "FAIL  image"; grep -E 'E: |ERROR' .lab/build-logs/image.log | tail -5; }
  run_checks && say "RESULT: PASS" || { say "RESULT: FAIL"; exit 1; }
  exit 0
fi
# ---------- the parts of a build, in this order. rds runs next to software ----------
phase_base() { # by an admin, before Jenkins builds the rest: the network without its NAT gateway, and the access rules
  apply foundations -var nat_enabled=false > .lab/build-logs/base.log 2>&1 || { tail -15 .lab/build-logs/base.log; stop "network"; }
  access_rules >> .lab/build-logs/base.log 2>&1 || { tail -15 .lab/build-logs/base.log; stop "access rules"; }
  say "ok           empty network and access rules"
}
phase_prepare() {
  step 01-preflight preflight
  step 02-lab-key lab_key
}
phase_network() {
  step 03-network apply foundations
  step 04-access-rules access_rules
  step 05-secrets python3 scripts/set-secrets.py "$profile"
}
# RDS needs about 17 minutes. The servers come first, and RDS is made while they are set up.
phase_servers() { step 06-servers apply cluster -var rds_enabled=false -var proxy_enabled=false; }
phase_rds() { step 06-rds apply cluster; }
phase_software() {
  step 07-certificates scripts/make-pki.sh
  step 08-inventory scripts/make-inventory.sh "$profile"
  step 09-servers-answer answer
  step 10-etcd play etcd.yml
  step 11-postgresql play db.yml
  step 12-cluster-complete complete
  step 13-pgbouncer play pgbouncer.yml
  step 14-backups play backup.yml
  step 15-schema play schema.yml
}
phase_data() {
  step 16-inventory-with-rds scripts/make-inventory.sh "$profile"
  step 16-rds play rds.yml
  step 17-data play simulator.yml -e "run='backfill --days 21'"
  step 18-data-check expect 1 'RESULT: PASS' scripts/play.sh simulator.yml -e run=verify
  step 19-first-backup full_backup
}
phase_monitoring() {
  step 20-monitoring play monitoring.yml
  step 21-local-image lab_image
}
phase_proof() {
  say "checks:"
  run_checks || stop "the lab is built, but a check failed. After the fix start the same command again."
  grep -qx FINISHED "$done_file" || echo FINISHED >> "$done_file"
  say "RESULT: PASS. The lab is built."
  echo "By hand: click the link in the mail 'AWS Notification'. Without it no alert reaches you."
}
new_build() { # a new build, or the rest of one
  local servers
  [ ! -f "$done_file" ] || return 0
  servers=$(terraform -chdir=infra/cluster state list 2> /dev/null | grep -c '^aws_instance' || true)
  [ "$servers" = 0 ] || stop "the lab exists already ($servers servers). Use: build-all.sh $profile check"
  # A new cluster has a new identity. pgBackRest refuses to mix its backups with those of the old one.
  date -u +%Y%m%d-%H%M%S > .lab/build-id
  : > "$done_file"
}

if [ "$mode" = phase ]; then # the pipeline decides the order and runs rds next to software
  phase=${3:?which phase? prepare network servers rds software data monitoring proof}
  [ "$phase" != prepare ] || { mode=build; new_build; }
  [ "$phase" != base ] || [ ! -s "$done_file" ] || stop "this lab has more than its base already"
  [ "$phase" = base ] || [ -f "$done_file" ] || stop "start with: build-all.sh $profile phase prepare"
  case $phase in
    base | prepare | network | servers | rds | software | data | monitoring | proof) "phase_$phase" ;;
    *) stop "unknown phase $phase" ;;
  esac
  exit 0
fi
[ "$mode" = build ] || stop "unknown mode $mode"
new_build
! grep -qx FINISHED "$done_file" || stop "this build is finished. Use: build-all.sh $profile check"
say "lab $(scripts/lab-name.sh), build $(cat .lab/build-id). It creates 8 servers, RDS, a load balancer and a NAT gateway: about \$13 a day (estimate)."
phase_prepare
phase_network
phase_servers
phase_rds &
rds_job=$!
phase_software
say "waiting for RDS"
wait "$rds_job" || { rds_job=''; stop "RDS could not be created"; }
rds_job=''
phase_data
phase_monitoring
phase_proof
