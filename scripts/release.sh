#!/bin/bash
# The only way for a migration to production: check it, apply it, compare the server with the files.
#   release.sh sql/migrations/V14__late_readings.sql
# It stops at the first step that fails, so a refused migration never reaches a server.
set -euo pipefail
cd "$(dirname "$0")/.."
file=$1; name=$(basename "$file")
version=$(sed -nE 's/^V([0-9]+)__.*/\1/p' <<< "$name")
python3 pipeline/check.py "$file" || { echo "RELEASE STOPPED: nothing was changed on the servers"; exit 1; }
[ -n "$version" ] && [ -f "sql/migrations/$name" ] || { echo "RELEASE STOPPED: $name is not in sql/migrations"; exit 1; }
cd ansible
echo "APPLY version $version"
ansible-playbook schema.yml -e target="$version" > ../.lab/release.log 2>&1 || { tail -20 ../.lab/release.log; echo "RELEASE FAILED"; exit 1; }
grep -oE 'Migrating schema.*[^",\\]|Successfully applied [0-9]+ migration|up to date' ../.lab/release.log
echo "COMPARE"
ansible-playbook drift.yml -e target="$version" > ../.lab/release.log 2>&1 || { tail -20 ../.lab/release.log; echo "RELEASE FAILED"; exit 1; }
grep -oE '(only (on|in) the|compared).*[^",]' ../.lab/release.log
grep -q "NO DRIFT" ../.lab/release.log && echo "RELEASED $name" || { echo "RELEASED WITH DRIFT"; exit 1; }
