#!/bin/bash
# Runs once on first boot. CentOS has no Session Manager agent, and without it there is no way
# in, because no port is open. Everything else is installed later by Ansible.
set -euo pipefail
url=https://s3.us-east-1.amazonaws.com/amazon-ssm-us-east-1/latest/linux_amd64/amazon-ssm-agent.rpm
for attempt in $(seq 1 30); do
  if dnf install -y "$url"; then break; fi
  echo "attempt $attempt failed, network may not be ready"
  sleep 10
done
systemctl enable --now amazon-ssm-agent
