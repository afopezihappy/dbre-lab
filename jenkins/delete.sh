#!/bin/bash
# Deletes Jenkins with its job history: delete.sh <aws admin profile>. The labs stay as they are.
# The bucket with the settings and keys of the labs stays, and so does its encryption key.
set -euo pipefail
cd "$(dirname "$0")/.."
aws=(aws --profile "${1:?usage: delete.sh <aws admin profile>}" --region us-east-1)
workers=$("${aws[@]}" ec2 describe-instances --filters Name=tag:Name,Values=dbre-jenkins-worker Name=instance-state-name,Values=pending,running \
  --query 'length(Reservations)' --output text)
[ "$workers" = 0 ] || { echo "$workers worker still runs a job. Wait until it is gone."; exit 1; }
read -r -p "Type 'delete jenkins' to delete the Jenkins server, its network and its history: " answer
[ "$answer" = "delete jenkins" ] || { echo "Nothing was deleted."; exit 1; }
targets=()
while read -r item; do targets+=("-target=$item"); done < <(terraform -chdir=infra/jenkins state list | grep -vE '^data\.|aws_s3_bucket|aws_kms_key|random_id')
terraform -chdir=infra/jenkins destroy -input=false -auto-approve -no-color "${targets[@]}" | grep -E 'Destruction complete|Error|Destroy complete' || true
rm -f .lab/jenkins/worker.pub
echo "Left on purpose: the encrypted bucket with the lab files, and its key."
