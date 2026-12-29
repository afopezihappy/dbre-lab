#!/bin/bash
# Runs once on the Jenkins server. It takes the code from GitHub, and jenkins/server.sh does the rest.
set -euo pipefail
for attempt in $(seq 30); do
  if dnf install -y docker git; then break; fi
  sleep 10
done
cat > /etc/jenkins-lab.env <<'SETTINGS'
${settings}
SETTINGS
git clone --branch "${branch}" "${repo}" /opt/dbre-lab
/opt/dbre-lab/jenkins/server.sh
