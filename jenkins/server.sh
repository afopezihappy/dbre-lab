#!/bin/bash
# Runs on the Jenkins server as root: takes the newest code and the secrets, and starts Jenkins with them.
# first-boot.sh calls it once. Later: jenkins/update.sh from outside. Jobs and their history stay.
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; . /etc/jenkins-lab.env; set +a
export HOME=/root
systemctl enable --now docker
git fetch -q origin "$REPO_BRANCH" && git reset -q --hard FETCH_HEAD
umask 077
mkdir -p /opt/jenkins-secrets
for name in admin-password worker-key; do
  for _ in $(seq 60); do # create.sh writes the values while this server starts
    aws secretsmanager get-secret-value --region "$AWS_REGION" --secret-id "dbre-jenkins/$name" --query SecretString --output text \
      > "/opt/jenkins-secrets/$name" 2> /dev/null && break
    sleep 5
  done
  [ -s "/opt/jenkins-secrets/$name" ] || { echo "the secret $name has no value"; exit 1; }
done
printf '%s' "$(cat /opt/jenkins-secrets/admin-password)" > /opt/jenkins-secrets/admin-password # without the line end
chown -R 1000:1000 /opt/jenkins-secrets # the user of the container
docker build -q -t dbre-jenkins jenkins
docker rm -f jenkins > /dev/null 2>&1 || true
docker run -d --name jenkins --restart unless-stopped -p 127.0.0.1:8080:8080 --env-file /etc/jenkins-lab.env \
  -v jenkins-home:/var/jenkins_home -v /opt/jenkins-secrets:/run/lab:ro dbre-jenkins > /dev/null
for _ in $(seq 100); do curl -sf -o /dev/null http://127.0.0.1:8080/login && { echo "RESULT: Jenkins runs, code $(git rev-parse --short HEAD)"; exit 0; }; sleep 2; done
docker logs --tail 40 jenkins
echo "RESULT: Jenkins did not start"; exit 1
