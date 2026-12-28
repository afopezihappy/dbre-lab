#!/bin/bash
# Writes the Ansible inventory from the Terraform outputs. Usage: make-inventory.sh <aws profile>
# Ansible reaches each server by SSH inside a Session Manager tunnel, so no port is open.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$(pwd)
profile=${1:?usage: make-inventory.sh <aws profile>}
proxy="aws ssm start-session --target %h --document-name AWS-StartSSHSession --parameters portNumber=%p --profile $profile --region us-east-1"
ssh="-o ProxyCommand='$proxy' -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$root/.lab/known_hosts"
bucket=$(terraform -chdir=infra/bootstrap output -raw backup_bucket)
# Each build keeps its backups in its own folder. The first lab has no build ID and uses the plain one.
path=/pgbackrest$([ -f .lab/build-id ] && echo "-$(cat .lab/build-id)" || true)
terraform -chdir=infra/cluster output -json | jq --arg ssh "$ssh" --arg bucket "$bucket" --arg path "$path" --arg project "$(scripts/lab-name.sh)" '
  .servers.value as $s | .disks.value as $d | (.load_balancer.value // "") as $lb
  | (.rds.value // {}) as $rds
  | def hosts(k): $s | to_entries | map(select(.value.kind == k)) | map({
      key: .key,
      value: ({ansible_host: .value.id, private_ip: .value.ip}
        + (if k == "db" then {data_volume: $d[.key + "-data"], wal_volume: $d[.key + "-wal"]} else {} end))
    }) | from_entries;
  {all: {vars: {ansible_ssh_common_args: $ssh, load_balancer: $lb, backup_bucket: $bucket, backup_path: $path, project: $project,
                alert_topic: (.alert_topic.value // ""),
                rds_host: ($rds.host // ""), rds_proxy: ($rds.proxy // ""), rds_master_secret: ($rds.secret // "")},
         children: {db: {hosts: hosts("db")}, etcd: {hosts: hosts("etcd")}, ops: {hosts: hosts("ops")}, mon: {hosts: hosts("mon")}}}}' > .lab/inventory.json
echo "inventory written for: $(jq -r '.all.children[].hosts | keys[]' .lab/inventory.json | xargs)"
