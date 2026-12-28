#!/bin/bash
# Removes the column again: publisher first, subscriber second. The other way round would break replication again.
source "$(dirname "$0")/../lib.sh"
running() { sql "SELECT pid IS NOT NULL FROM pg_stat_subscription WHERE subname = 'app_reference' AND relid IS NULL"; }
[ "$(running)" = t ] || { echo "Nothing done: replication is not running. Repair it first."; exit 1; }
on ops1 "/usr/local/bin/rds-sql lab_app -q -c \"UPDATE app.sites SET name = 'Site 1' WHERE site_id = 1\""
sleep 3
on ops1 "/usr/local/bin/rds-sql lab_migrator -q -c 'ALTER TABLE app.devices DROP COLUMN IF EXISTS survive_note'"
on "$(primary)" "sudo -u postgres psql -Xq -d telemetry -c 'ALTER TABLE app.devices DROP COLUMN IF EXISTS survive_note'"
check "column on the cluster" 0 "$(sql "SELECT count(*) FROM information_schema.columns WHERE column_name = 'survive_note'")"
check "subscription is running" t "$(running)"
end
