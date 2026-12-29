#!/bin/bash
# The settings and keys of a lab are not in git. They wait in an encrypted bucket between two jobs.
#   lab-files.sh pull <lab>            on a worker: fetches them and connects Terraform to its state
#   lab-files.sh push <lab> [log name] stores them, and the logs of this job
# Needs FILES_BUCKET. AWS_PROFILE is needed only outside a worker.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
action=${1:?usage: lab-files.sh pull|push <lab>}
lab=${2:?usage: lab-files.sh pull|push <lab>}
: "${FILES_BUCKET:?name of the bucket}"
[[ $lab =~ ^[a-z][a-z0-9-]{2,14}$ ]] || { echo "lab: 3 to 15 small letters, digits or dashes"; exit 2; }
store="s3://$FILES_BUCKET/labs/$lab.tar.gz"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
case $action in
  push)
    [ "$(scripts/lab-name.sh)" = "$lab" ] || { echo "this folder belongs to $(scripts/lab-name.sh), not to $lab"; exit 1; }
    files=()
    for f in .lab/{name,build-id,build.done,base.done,id_ed25519,id_ed25519.pub,known_hosts,inventory.json,rds-ca.pem,pki} \
      infra/{bootstrap,foundations,cluster}/{terraform.tfvars,backend.hcl}; do [ ! -e "$f" ] || files+=("$f"); done
    # shellcheck disable=SC2012
    [ "$(ls infra/*/terraform.tfvars | grep -cE 'bootstrap|foundations|cluster')" = 3 ] || { echo "settings are missing, nothing stored"; exit 1; }
    tar -czf "$work/lab.tar.gz" "${files[@]}"
    aws s3 cp --only-show-errors "$work/lab.tar.gz" "$store"
    [ -z "${3:-}" ] || [ ! -d .lab/build-logs ] || aws s3 cp --only-show-errors --recursive .lab/build-logs "s3://$FILES_BUCKET/logs/$lab/$3/"
    echo "stored the files of $lab"
    ;;
  pull)
    [ ! -e .lab/id_ed25519 ] || { echo "this folder has the files of a lab already"; exit 1; }
    aws s3 cp --only-show-errors "$store" "$work/lab.tar.gz" || { echo "no files for $lab. Make its account base first, see docs/build-runbook.md"; exit 1; }
    tar -xzf "$work/lab.tar.gz"
    [ "$(scripts/lab-name.sh)" = "$lab" ] || { echo "the stored files belong to another lab"; exit 1; }
    chmod 700 .lab
    for f in .lab/pki/ca.crt .lab/rds-ca.pem; do [ ! -f "$f" ] || chmod 644 "$f"; done # certificates, no secrets. Containers read them
    # The scripts want an AWS profile. On a worker it holds no key: the role of the server answers.
    profile=$(sed -nE 's/^aws_profile *= *"(.*)"/\1/p' infra/foundations/terraform.tfvars)
    echo "$profile" > .lab/profile
    mkdir -p ~/.aws
    printf '[profile %s]\nregion = us-east-1\n' "$profile" >> ~/.aws/config
    for stack in bootstrap foundations cluster; do
      terraform -chdir=infra/$stack init -input=false -no-color -backend-config=backend.hcl > "$work/$stack.log" 2>&1 &
      echo "$! $stack" >> "$work/jobs"
    done
    while read -r job stack; do wait "$job" || { cat "$work/$stack.log"; exit 1; }; done < "$work/jobs"
    # Drills start servers again. Only the deploy role of the lab may do that, and only for servers of that lab.
    printf '[profile %s-power]\nregion = us-east-1\nrole_arn = %s\ncredential_source = Ec2InstanceMetadata\n' \
      "$lab" "$(terraform -chdir=infra/bootstrap output -raw deploy_role_arn)" >> ~/.aws/config
    echo "$lab-power" > .lab/power-profile
    # The inventory names paths of the computer that wrote it.
    [ ! -f .lab/inventory.json ] || scripts/make-inventory.sh "$profile"
    echo "files of $lab are here, build $(cat .lab/build-id 2> /dev/null || echo 'without a number')"
    ;;
  *) echo "usage: lab-files.sh pull|push <lab>"; exit 2 ;;
esac
