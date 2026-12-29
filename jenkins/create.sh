#!/bin/bash
# Creates Jenkins in AWS, or changes it after a change to infra/jenkins: create.sh <aws admin profile> [plan]
# A new key for the workers: delete .lab/jenkins/worker.pub, run this, then jenkins/update.sh.
# It costs about 2.50 USD a day (estimate). Settings: infra/jenkins/terraform.tfvars and backend.hcl.
set -euo pipefail
cd "$(dirname "$0")/.."
profile=${1:?usage: create.sh <aws admin profile> [plan]}
umask 077
mkdir -p .lab/jenkins
for file in infra/jenkins/{terraform.tfvars,backend.hcl}; do [ -f "$file" ] || { echo "missing settings file: $file"; exit 1; }; done
key=$(mktemp -d); trap 'rm -rf "$key"' EXIT
if [ ! -f .lab/jenkins/worker.pub ]; then
  # RSA in PEM form: the EC2 plugin of Jenkins reads no other kind
  ssh-keygen -q -t rsa -b 4096 -m PEM -N '' -C dbre-jenkins-worker -f "$key/id"
  cp "$key/id.pub" .lab/jenkins/worker.pub
fi
terraform -chdir=infra/jenkins init -input=false -backend-config=backend.hcl > /dev/null
scripts/tf.sh plan jenkins jenkins
if [ "${2:-}" = plan ]; then
  [ ! -f "$key/id" ] || rm .lab/jenkins/worker.pub # its private half ends with this script
  echo "Nothing was created."; exit 0
fi
gone=$(terraform -chdir=infra/jenkins show -json jenkins.tfplan | jq -r '.resource_changes[]? | select(.change.actions | index("delete")) | .address | select(. != "aws_key_pair.worker")')
[ -z "$gone" ] || { echo "STOPPED. The plan deletes or replaces:"; echo "$gone"; exit 1; }
# The two secrets first. The server waits for their values.
terraform -chdir=infra/jenkins apply -input=false -no-color jenkins.tfplan > .lab/jenkins/apply.log 2>&1 &
apply=$!
[ ! -f "$key/id" ] || python3 jenkins/set-secrets.py "$profile" "$key/id"
wait $apply || { grep -A8 Error .lab/jenkins/apply.log | sed -E 's/[0-9]{12}/XXXX/g'; exit 1; }
grep 'Apply complete' .lab/jenkins/apply.log
echo "Jenkins needs about 5 minutes for its first start. Then: jenkins/open.sh $profile"
