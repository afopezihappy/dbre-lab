#!/bin/bash
# Confirms that every pinned version exists for CentOS Stream 9 x86_64. Downloads metadata only.
set -uo pipefail
work=$(mktemp -d)
fail=0

fetch_index() { # name, repo base URL -> package file list
  local href
  href=$(curl -fsSL -m 25 "$2/repodata/repomd.xml" | tr '>' '>\n' | grep -oE 'repodata/[^"]*primary\.xml\.(gz|zst|xz)' | head -1)
  [ -n "$href" ] || { echo "no index for $1"; return 1; }
  curl -fsSL -m 45 "$2/$href" -o "$work/$1.raw" || return 1
  case "$href" in
    *.gz) gunzip -c < "$work/$1.raw" ;;
    *.xz) xz -dc < "$work/$1.raw" ;;
    *.zst) zstd -dcq < "$work/$1.raw" ;;
  esac | grep -oE '<location [^>]*href="[^"]+"' | sed -E 's/.*href="([^"]+)"/\1/' > "$work/$1.list"
}

need() { # index, pattern
  local hit
  hit=$(grep -E "$2" "$work/$1.list" 2>/dev/null | sort -V | tail -1)
  if [ -n "$hit" ]; then echo "OK      $(basename "$hit")"; else echo "MISSING $2 in $1"; fail=1; fi
}

pg=https://download.postgresql.org/pub/repos/yum
fetch_index pg16 "$pg/16/redhat/rhel-9-x86_64" &
fetch_index common "$pg/common/redhat/rhel-9-x86_64" &
fetch_index timescale https://packagecloud.io/timescale/timescaledb/el/9/x86_64 &
wait
need pg16 '/?postgresql16-server-16\.16-'
need pg16 '/?postgresql16-contrib-16\.16-'
need common '/?patroni-4\.1\.6-'
need common '/?patroni-etcd-4\.1\.6-'
need common '/?pgbackrest-2\.60\.2-'
need common '/?pgbouncer-1\.26\.2-'
need timescale '/?timescaledb-2-postgresql-16-2\.32\.3-'
need timescale '/?timescaledb-2-loader-postgresql-16-2\.32\.3-'
echo "etcd checksum: $(curl -fsSL -m 25 https://github.com/etcd-io/etcd/releases/download/v3.6.18/SHA256SUMS | grep 'linux-amd64.tar.gz')"
echo "PGDG key: $(curl -fsSL -m 25 -o /dev/null -w '%{http_code}' $pg/keys/PGDG-RPM-GPG-KEY-RHEL)"
exit $fail
