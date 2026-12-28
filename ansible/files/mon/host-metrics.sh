#!/bin/bash
# Facts that no exporter offers: when certificates end, and the age of the backups.
# Run by a timer. node_exporter reads the file it writes.
set -uo pipefail
out=/var/lib/node_exporter/host.prom
{
  for c in /etc/pki/dbre-lab-ca.crt /etc/*/server.crt /etc/monitoring/certs.d/*.crt; do
    [ -f "$c" ] || continue
    end=$(date -d "$(openssl x509 -noout -enddate -in "$c" | cut -d= -f2)" +%s) && echo "lab_cert_end_seconds{file=\"$c\"} $end"
  done
  if [ -f /etc/pgbackrest/pgbackrest.conf ]; then
    sudo -u postgres pgbackrest --stanza=dbre-lab --output=json --log-level-console=off info | python3 -c '
import json, sys
s = json.load(sys.stdin)[0]
print("lab_backup_ok %d" % (s["status"]["code"] == 0))
last = {}
for b in s["backup"]:
    last[b["type"]] = b
for kind, b in last.items():
    print("lab_backup_end_seconds{type=\"%s\"} %d" % (kind, b["timestamp"]["stop"]))
    print("lab_backup_took_seconds{type=\"%s\"} %d" % (kind, b["timestamp"]["stop"] - b["timestamp"]["start"]))
    print("lab_backup_database_bytes{type=\"%s\"} %d" % (kind, b["info"]["size"]))
    print("lab_backup_stored_bytes{type=\"%s\"} %d" % (kind, b["info"]["repository"]["delta"]))
print("lab_backups_kept %d" % len(s["backup"]))'
  fi
} > "$out.tmp"
chmod 644 "$out.tmp" && mv "$out.tmp" "$out"
