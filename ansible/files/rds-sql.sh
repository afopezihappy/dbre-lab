#!/bin/bash
# Runs SQL from standard input on RDS, on ops1 only. Never prints a password or token.
#   rds-sql master|lab_migrator|lab_app [psql options]
# The master password is read with this server's role and stays in the memory of this process.
set -euo pipefail
host=${RDS_HOST:-} # set it to reach a restored copy instead
source /etc/rds-lab.conf # RDS_HOST, RDS_SECRET, no secret values
RDS_HOST=${host:-$RDS_HOST}
user=$1; shift
if [ "$user" = master ]; then
  user=sutaadmin
  PGPASSWORD=$(aws secretsmanager get-secret-value --region us-east-1 --secret-id "$RDS_SECRET" \
    --query SecretString --output text | python3 -c 'import json,sys; print(json.load(sys.stdin)["password"])')
else
  PGPASSWORD=$(aws rds generate-db-auth-token --region us-east-1 --hostname "$RDS_HOST" --port 5432 --username "$user")
fi
export PGPASSWORD
exec /usr/pgsql-16/bin/psql -X -v ON_ERROR_STOP=1 "$@" \
  "host=$RDS_HOST dbname=app user=$user sslmode=verify-full sslrootcert=/etc/pki/rds-ca.pem connect_timeout=10"
