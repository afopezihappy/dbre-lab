#!/bin/bash
# Adds a column on RDS only, then changes some rows, as a normal application would.
source "$(dirname "$0")/../lib.sh"
on ops1 "/usr/local/bin/rds-sql lab_migrator -q -c 'ALTER TABLE app.devices ADD COLUMN IF NOT EXISTS survive_note text'"
scripts/play.sh ops-run.yml -e '{"script":"scripts/d9-writes.sh","script_args":"survive_note x"}' | grep -oE '[0-9:]+ three devices.*RDS'
echo "The migration on RDS reported success."
