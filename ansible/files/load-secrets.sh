#!/bin/bash
# Runs on a database server when Patroni starts. Reads that server's own passwords with the
# server's role and keeps them in /run, which is memory. Prints no value.
# If AWS cannot be reached and an earlier copy exists, Patroni starts with that copy.
set -euo pipefail
umask 077
out=/run/patroni/secrets.env
tmp=$(mktemp /run/patroni/.secrets.XXXXXX)

read_secret() {
  aws secretsmanager get-secret-value --region us-east-1 --cli-connect-timeout 5 \
    --secret-id "dbre-lab/$1" --query SecretString --output text
}

if superuser=$(read_secret postgres-superuser) &&
   replicator=$(read_secret postgres-replicator) &&
   restapi=$(read_secret patroni-restapi); then
  printf 'PATRONI_SUPERUSER_PASSWORD=%s\nPATRONI_REPLICATION_PASSWORD=%s\nPATRONI_RESTAPI_PASSWORD=%s\n' \
    "$superuser" "$replicator" "$restapi" > "$tmp"
  mv "$tmp" "$out"
elif [ -s "$out" ]; then
  echo "Secrets Manager not reachable, using the copy already loaded" >&2
else
  echo "Secrets Manager not reachable and no earlier copy exists" >&2
  exit 1
fi
