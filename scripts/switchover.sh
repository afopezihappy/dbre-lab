#!/bin/bash
# Planned move of the primary role: switchover.sh <from> <to>
set -euo pipefail
cd "$(dirname "$0")/../ansible"
ansible "$1" -b -m command -a "/usr/local/bin/pctl switchover dbre-lab --leader $1 --candidate $2 --force" | tail -8
sleep 8
