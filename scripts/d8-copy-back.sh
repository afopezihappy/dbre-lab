#!/bin/bash
# D8, step 3, on ops1: copy the lost table from the restored copy.   d8-copy-back.sh <restored host>
set -euo pipefail
source /etc/rds-lab.conf
sql() { RDS_HOST=$1 /usr/local/bin/rds-sql lab_migrator -qAt "${@:2}"; }
PGPASSWORD=$(aws rds generate-db-auth-token --region us-east-1 --hostname "$1" --port 5432 --username lab_migrator) \
  /usr/pgsql-16/bin/pg_dump "host=$1 dbname=app user=lab_migrator sslmode=verify-full sslrootcert=/etc/pki/rds-ca.pem" \
  -t app.service_notes | sql "$RDS_HOST" -o /dev/null
echo "after: $(sql "$RDS_HOST" -c "SELECT count(*), md5(string_agg(t::text, ',' ORDER BY id)) FROM app.service_notes t")"
echo "slots on the restored copy: $(sql "$1" -c "SELECT count(*) FROM pg_replication_slots")"
sql "$RDS_HOST" -c "DROP TABLE app.service_notes"
