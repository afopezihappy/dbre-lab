#!/bin/bash
# ansible-playbook with short output, run from anywhere: play.sh <playbook> [options]
set -o pipefail # a failed playbook must not look like a good one
live=-l; ! sed --version > /dev/null 2>&1 || live=-u # line by line: macOS and Linux name this option differently
cd "$(dirname "$0")/../ansible" && ansible-playbook "$@" 2>&1 | sed $live -E 's/ *\*{4,}//' | grep --line-buffered -vE '^$|^skipping:|^ok: \[[a-z0-9]+\]$'
