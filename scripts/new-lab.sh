#!/bin/bash
# Builds a second, separate lab from zero: account base, network, servers, RDS, data, monitoring, checks.
#   new-lab.sh <aws profile> <name> plan    prepares the folder and shows the first plan. Creates nothing on AWS
#   new-lab.sh <aws profile> <name> base    only the folder, the account base and the settings. A pipeline builds the rest
#   new-lab.sh <aws profile> <name>         builds everything. After an error start the same command again
# The new lab lives in its own folder next to this one and has its own state, keys, roles, network and passwords.
# It takes the account settings from this lab's infra/bootstrap/terraform.tfvars.
set -euo pipefail
cd "$(dirname "$0")/.."
profile=${1:?usage: new-lab.sh <aws profile> <name> [plan | base]}
name=${2:?usage: new-lab.sh <aws profile> <name> [plan | base]}
mode=${3:-build}
case $mode in plan | base | build) ;; *) echo "unknown mode $mode" >&2; exit 2 ;; esac
[[ $name =~ ^[a-z][a-z0-9-]{2,14}$ ]] || { echo "name: 3 to 15 small letters, digits or dashes"; exit 2; }
[[ $name != "$(scripts/lab-name.sh)"* ]] || { echo "the name must not start with the name of this lab"; exit 2; }
if [ -z "${AWAKE:-}" ] && command -v caffeinate > /dev/null; then AWAKE=1 exec caffeinate -i -s "$0" "$@"; fi
from=$(pwd)
to=$(dirname "$from")/$name
say() { echo "$(date -u +%T) $*"; }
SECONDS=0

# ---------- the folder ----------
if [ ! -d "$to" ]; then
  [ -z "$(git status --porcelain)" ] || { echo "commit your changes first, the new folder gets the last commit"; exit 1; }
  git clone -q "$from" "$to"
  git -C "$to" remote remove origin
  mkdir -m 700 "$to/.lab"
  echo "$name" > "$to/.lab/name"
  say "new folder $to"
fi
cd "$to"
[ "$(cat .lab/name 2> /dev/null)" = "$name" ] || { echo "$to is not a folder made by this script"; exit 1; }
umask 077
if [ ! -f infra/bootstrap/terraform.tfvars ]; then
  { echo "project = \"$name\""; grep -vE '^(project|monthly_cap_usd)' "$from/infra/bootstrap/terraform.tfvars"; } > infra/bootstrap/terraform.tfvars
fi

# ---------- account base ----------
out() { terraform -chdir=infra/bootstrap output -raw "$1"; }
if [ ! -f .lab/base.done ]; then
  # The bucket for the state is made in this step, so the state starts on this Mac and moves afterwards.
  [ -f .lab/backend.tf ] || mv infra/bootstrap/backend.tf .lab/backend.tf
  [ -f infra/bootstrap/backend.hcl ] || {
    say "account base: keys, roles, buckets, budget"
    terraform -chdir=infra/bootstrap init -input=false > /dev/null
    scripts/tf.sh plan bootstrap base
    [ "$mode" != plan ] || { say "Nothing was created. Start without 'plan' to build."; exit 0; }
    scripts/tf.sh apply bootstrap base
    printf 'bucket     = "%s"\nkms_key_id = "%s"\nprofile    = "%s"\n' "$(out state_bucket)" "$(out state_kms_key_arn)" "$profile" > .lab/backend.hcl
    mv .lab/backend.hcl infra/bootstrap/backend.hcl
  }
  cp .lab/backend.tf infra/bootstrap/backend.tf
  say "the Terraform state moves into its bucket"
  terraform -chdir=infra/bootstrap init -input=false -migrate-state -force-copy -backend-config=backend.hcl > /dev/null
  # Not grep -q: it stops reading early, Terraform then fails, and pipefail reports an error that is none.
  terraform -chdir=infra/bootstrap state list | grep aws_kms_key > /dev/null || { echo "the state did not arrive in the bucket"; exit 1; }
  touch .lab/base.done
fi
[ "$mode" != plan ] || { say "The account base exists already. Start without 'plan' to go on."; exit 0; }

# ---------- settings of the two other stacks ----------
value() { sed -nE "s/^$1 *= *\"(.*)\"/\1/p" infra/bootstrap/terraform.tfvars; }
for stack in foundations cluster; do
  { cat infra/bootstrap/backend.hcl; printf 'assume_role = {\n  role_arn = "%s"\n}\n' "$(out deploy_role_arn)"; } > infra/$stack/backend.hcl
  {
    printf 'project          = "%s"\naws_profile      = "%s"\naccount_id       = "%s"\n' "$name" "$profile" "$(value account_id)"
    printf 'deploy_role_arn  = "%s"\ndata_kms_key_arn = "%s"\n' "$(out deploy_role_arn)" "$(out data_kms_key_arn)"
  } > infra/$stack/terraform.tfvars
done
printf 'nat_enabled       = true\nendpoints_enabled = false\n' >> infra/foundations/terraform.tfvars
printf 'state_bucket        = "%s"\nssh_public_key_file = "../../.lab/id_ed25519.pub"\nrds_proxy_role_arn  = "%s"\nalert_email         = "%s"\n' \
  "$(out state_bucket)" "$(out rds_proxy_role_arn)" "$(value alert_email)" >> infra/cluster/terraform.tfvars

say "account base is ready after $((SECONDS / 60)) min $((SECONDS % 60)) s"
umask 022
if [ "$mode" = base ]; then
  # The empty network costs nothing. The access rules name it, and only an admin can write those.
  scripts/build-all.sh "$profile" phase base
  say "Next: jenkins/lab-files.sh push $name, then build it in Jenkins"
  exit 0
fi
scripts/build-all.sh "$profile"
say "TOTAL: $((SECONDS / 60)) min $((SECONDS % 60)) s. The new lab is in $to"
