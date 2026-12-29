#!/bin/bash
# Terraform with short output and account IDs masked. The full plan stays in the plan file.
#   tf.sh plan <stack> <name> [terraform options]      tf.sh apply <stack> <name>
set -euo pipefail
cd "$(dirname "$0")/../infra/$2"
action=$1 name=$3; shift 3
live=-l; ! sed --version > /dev/null 2>&1 || live=-u # line by line: macOS and Linux name this option differently
case $action in
  plan) terraform plan -input=false -no-color -out="$name.tfplan" "$@" ;;
  apply) terraform apply -input=false -no-color "$name.tfplan" ;;
  *) echo "usage: tf.sh plan|apply <stack> <name>" >&2; exit 2 ;;
esac 2>&1 | grep --line-buffered -E "will be (created|updated|destroyed)|must be|Plan:|No changes|(Creation|Modifications|Destruction) complete after|Still creating.*[05]m0s|Error|denied|not authorized|Apply complete" |
  sed $live -E 's/[0-9]{12}/XXXX/g; s/\[id=.*\]//'
