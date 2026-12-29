#!/bin/bash
# Creates the lab certificate authority and one certificate per server in .lab/pki.
# Run after the servers exist, because each certificate names the server's address.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
dir=.lab/pki
mkdir -p "$dir"
out=$(terraform -chdir=infra/cluster output -json)
if [ ! -f "$dir/ca.key" ]; then
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
    -keyout "$dir/ca.key" -out "$dir/ca.crt" -subj "/CN=dbre-lab CA" \
    -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
fi
chmod 644 "$dir/ca.crt" # not a secret, and containers read it as another user
lb=$(echo "$out" | jq -r '.load_balancer.value // empty')
echo "$out" | jq -r '.servers.value | to_entries[] | "\(.key) \(.value.ip) \(.value.kind)"' |
while read -r name ip kind; do
  san="DNS:$name,DNS:localhost,IP:$ip,IP:127.0.0.1"
  if [ "$kind" = db ] && [ -n "$lb" ]; then san="$san,DNS:$lb"; fi
  if [ -f "$dir/$name.san" ] && [ "$(cat "$dir/$name.san")" = "$san" ]; then
    echo "unchanged $name"
    continue
  fi
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
    -keyout "$dir/$name.key" -out "$dir/$name.csr" -subj "/CN=$name" < /dev/null
  printf 'subjectAltName=%s\nextendedKeyUsage=serverAuth,clientAuth\nkeyUsage=digitalSignature\n' "$san" > "$dir/$name.ext"
  openssl x509 -req -in "$dir/$name.csr" -CA "$dir/ca.crt" -CAkey "$dir/ca.key" -CAcreateserial \
    -days 180 -extfile "$dir/$name.ext" -out "$dir/$name.crt" < /dev/null
  echo "$san" > "$dir/$name.san"
  echo "created   $name"
done
