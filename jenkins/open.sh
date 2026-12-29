#!/bin/bash
# Opens a private way to Jenkins: open.sh <aws profile>
# Then open http://localhost:8090 in the browser. Ctrl-C closes it. No port of Jenkins is open to anyone.
set -euo pipefail
cd "$(dirname "$0")/.."
id=$(terraform -chdir=infra/jenkins output -raw server_id)
echo "User admin. Password: AWS console, Secrets Manager, dbre-jenkins/admin-password"
exec aws ssm start-session --profile "${1:?usage: open.sh <aws profile>}" --region us-east-1 --target "$id" \
  --document-name AWS-StartPortForwardingSession --parameters '{"portNumber":["8080"],"localPortNumber":["8090"]}'
