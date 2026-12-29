#!/bin/bash
# Gives the Jenkins server the newest code from GitHub and starts it again: update.sh <aws admin profile>
# Needed after a change to jenkins.yaml, jobs.groovy, plugins.txt or worker.sh. A running job is lost.
set -euo pipefail
cd "$(dirname "$0")/.."
aws=(aws --profile "${1:?usage: update.sh <aws admin profile>}" --region us-east-1)
id=$(terraform -chdir=infra/jenkins output -raw server_id)
command=$("${aws[@]}" ssm send-command --instance-ids "$id" --document-name AWS-RunShellScript \
  --parameters '{"commands":[". /etc/jenkins-lab.env && cd /opt/dbre-lab && git fetch -q origin $REPO_BRANCH && git reset -q --hard FETCH_HEAD && jenkins/server.sh"],"executionTimeout":["900"]}' --query Command.CommandId --output text)
for _ in $(seq 180); do
  sleep 5
  state=$("${aws[@]}" ssm get-command-invocation --command-id "$command" --instance-id "$id" --query Status --output text 2> /dev/null || true)
  case $state in Success | Failed | TimedOut | Cancelled) break ;; esac
done
"${aws[@]}" ssm get-command-invocation --command-id "$command" --instance-id "$id" --query '[StandardOutputContent,StandardErrorContent]' --output text | tail -15
[ "$state" = Success ]
