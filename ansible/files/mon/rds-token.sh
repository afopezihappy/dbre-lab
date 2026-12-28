#!/bin/bash
# On ops1: a login token for the metrics user of RDS, valid 15 minutes, for the exporter's start.
set -euo pipefail
source /etc/rds-lab.conf
umask 077
token=$(aws rds generate-db-auth-token --region us-east-1 --hostname "$RDS_HOST" --port 5432 --username lab_monitor)
printf 'DATA_SOURCE_PASS=%s\n' "$token" > /run/postgres_exporter/env
