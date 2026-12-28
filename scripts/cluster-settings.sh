#!/bin/bash
# Writes the private settings of the cluster stack from the other two stacks. Git ignores both files.
set -euo pipefail
cd "$(dirname "$0")/../infra"
umask 077
cp foundations/backend.hcl cluster/backend.hcl
bucket=$(sed -n 's/^bucket *= *"\(.*\)"/\1/p' foundations/backend.hcl)
{
  cat foundations/terraform.tfvars
  printf 'state_bucket        = "%s"\n' "$bucket"
  printf 'ssh_public_key_file = "../../.lab/id_ed25519.pub"\n'
} > cluster/terraform.tfvars
git check-ignore cluster/backend.hcl cluster/terraform.tfvars
