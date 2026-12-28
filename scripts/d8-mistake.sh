#!/bin/bash
# D8, step 1, on ops1: a table with 5,000 rows, then somebody drops it.
set -euo pipefail
sql() { /usr/local/bin/rds-sql lab_migrator -qAt "$@"; }
sql -c "CREATE TABLE app.service_notes AS SELECT g AS id, 1 + g % 100 AS device_id, 'note ' || g AS note FROM generate_series(1, 5000) g"
echo "before: $(sql -c "SELECT count(*), md5(string_agg(t::text, ',' ORDER BY id)) FROM app.service_notes t")"
sleep 5; echo "restore to: $(date -u +%Y-%m-%dT%H:%M:%SZ)"; sleep 5
sql -c "DROP TABLE app.service_notes"
echo "dropped at: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
