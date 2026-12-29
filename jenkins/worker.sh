#!/bin/bash
# Installs the tools on a new worker. Jenkins runs this over SSH before the first job. Versions are pinned.
# No curly braces around variables here: Jenkins would replace them with nothing.
set -euo pipefail
exec > >(tee /tmp/worker-setup.log) 2>&1
terraform_version=1.17.3
terraform_sha256=c020da3e2b9e6ab1484119034bfe4233aa2b1669fc10e2455edded020ccd0510
# cloud-init may still be busy with the package lock
sudo cloud-init status --wait > /dev/null || true
sudo dnf install -y -q java-21-amazon-corretto-headless git docker jq unzip tar gzip xz zstd openssl openssh-clients python3.13 python3.13-pip acl \
  https://s3.amazonaws.com/session-manager-downloads/plugin/latest/linux_64bit/session-manager-plugin.rpm
sudo systemctl start docker
sudo setfacl -m u:ec2-user:rw /var/run/docker.sock
sudo install -d -o ec2-user /opt/tools /home/ec2-user/jenkins
curl -fsSL -o /tmp/terraform.zip "https://releases.hashicorp.com/terraform/$terraform_version/terraform_$terraform_version"_linux_amd64.zip &
download=$!
# The full Ansible package brings its collections along, so nothing depends on the Galaxy site.
python3.13 -m venv /opt/tools
/opt/tools/bin/pip install -q --no-compile ansible==14.0.0 ansible-core==2.21.0 boto3 psycopg2-binary==2.9.13
wait $download
echo "$terraform_sha256  /tmp/terraform.zip" | sha256sum -c -
unzip -q -o /tmp/terraform.zip terraform -d /opt/tools/bin
echo "worker is ready"
