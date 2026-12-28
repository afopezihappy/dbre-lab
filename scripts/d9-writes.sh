#!/bin/bash
# D9, on ops1: normal business writes on RDS. $1 = the new column, $2 = the value.
set -euo pipefail
/usr/local/bin/rds-sql lab_app -qAt \
  -c "UPDATE app.devices SET $1 = '$2' WHERE device_id <= 3" \
  -c "UPDATE app.sites SET name = 'Site 1 after $1' WHERE site_id = 1"
echo "$(date -u +%H:%M:%S) three devices and one site changed on RDS"
