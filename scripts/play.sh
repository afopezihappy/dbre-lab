#!/bin/bash
# ansible-playbook with short output, run from anywhere: play.sh <playbook> [options]
set -o pipefail # a failed playbook must not look like a good one
cd "$(dirname "$0")/../ansible" && ansible-playbook "$@" 2>&1 | sed -l -E 's/ *\*{4,}//' | grep --line-buffered -vE '^$|^skipping:|^ok: \[[a-z0-9]+\]$'
