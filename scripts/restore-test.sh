#!/bin/bash
# Proves that the backups of this lab can be restored, on another computer than the database servers.
#   restore-test.sh expect           notes what the live database holds at one exact position
#   restore-test.sh restore          restores from S3 to that position, in a new container
#   restore-test.sh compare [true]   compares every table and checks every index. "true" damages one row before: it must fail
#   restore-test.sh report           prints the result. The last line is the summary
# Nothing is written to the live database or to the backups. Needs the right to read the backup bucket.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
dir=.lab/restore
name=dbre-restore-test
inside() { docker exec -i "$name" "$@"; }
ask() { inside psql -XAtq -v ON_ERROR_STOP=1 -d telemetry "$@"; }
note() { echo "$1=$2" >> "$dir/facts"; }
fact() { sed -n "s/^$1=//p" "$dir/facts" 2> /dev/null | tail -1; }
version() { sed -nE "s/^$1_version: *\"(.*)\"/\1/p" ansible/group_vars/all.yml; }

case ${1:-} in
  expect)
    rm -rf "$dir"; mkdir -p "$dir"
    scripts/play.sh restore-expect.yml
    [ "$(wc -l < "$dir/expected")" -ge 5 ] || { echo "too few tables, something is wrong"; exit 1; }
    note position "$(cut -d'|' -f1 "$dir/position")"
    note taken "$(cut -d'|' -f2 "$dir/position")"
    echo "$(wc -l < "$dir/expected" | tr -d ' ') tables, $(awk -F'|' '{n += $2} END {print n}' "$dir/expected") rows, at position $(fact position)"
    ;;
  restore)
    docker build -q -t dbre-lab/restore --build-arg PG_VERSION="$(version pg)" --build-arg TIMESCALEDB_VERSION="$(version timescaledb)" \
      --build-arg PGBACKREST_VERSION="$(version pgbackrest)" docker/restore
    docker rm -f "$name" > /dev/null 2>&1 || true
    # The network of the host, so that pgBackRest can use the role of this server.
    docker run -d --name "$name" --network host --shm-size 1g \
      -e PGBACKREST_STANZA=dbre-lab -e PGBACKREST_REPO1_TYPE=s3 -e PGBACKREST_REPO1_S3_KEY_TYPE=auto -e PGBACKREST_REPO1_S3_REGION=us-east-1 \
      -e PGBACKREST_REPO1_S3_ENDPOINT=s3.us-east-1.amazonaws.com -e PGBACKREST_REPO1_S3_BUCKET="$(jq -r .all.vars.backup_bucket .lab/inventory.json)" \
      -e PGBACKREST_REPO1_PATH="$(jq -r .all.vars.backup_path .lab/inventory.json)" -e PGBACKREST_PG1_PATH=/restore/data \
      -e PGBACKREST_LOG_LEVEL_FILE=off -e PGBACKREST_PROCESS_MAX=2 dbre-lab/restore > /dev/null
    begin=$(date +%s)
    # Stops just before the first change after the position, and waits there.
    inside pgbackrest --type=lsn --target="$(fact position)" --target-exclusive --target-action=pause --archive-mode=off \
      --log-level-console=info restore | tee "$dir/restore.log" | grep -E 'restore backup set|restore size|ERROR|completed' || true
    grep -q 'restore command end: completed successfully' "$dir/restore.log" || { tail -5 "$dir/restore.log"; exit 1; }
    note backup "$(sed -nE 's/.*restore backup set ([^,]+),.*/\1/p' "$dir/restore.log")"
    note files_seconds $(($(date +%s) - begin))
    inside sh -c 'echo "local all all trust" > /restore/hba && : > /restore/ident'
    # The backup brings the settings of the live primary. The copy has no replica, so with synchronous_standby_names every write would wait for ever.
    inside pg_ctl -D /restore/data -w -t 900 -s -l /restore/log -o "-c listen_addresses= -c unix_socket_directories=/tmp -c port=5432 \
      -c ssl=off -c hba_file=/restore/hba -c ident_file=/restore/ident -c shared_buffers=512MB -c logging_collector=off -c cluster_name=restore-test \
      -c max_logical_replication_workers=0 -c synchronous_standby_names= -c timescaledb.max_background_workers=0" start || { inside tail -15 /restore/log; exit 1; }
    for _ in $(seq 600); do
      state=$(ask -c "SELECT pg_get_wal_replay_pause_state()" || true)
      [ "$state" != paused ] || break
      inside pg_ctl -D /restore/data status > /dev/null || { inside tail -15 /restore/log; exit 1; }
      sleep 1
    done
    [ "$state" = paused ] || { echo "the copy did not reach the position"; inside tail -15 /restore/log; exit 1; }
    note seconds $(($(date +%s) - begin))
    echo "the copy is open at position $(ask -c 'SELECT pg_last_wal_replay_lsn()') after $(fact seconds) s"
    ;;
  compare)
    if [ "${2:-false}" = true ]; then
      ask -c "SELECT pg_promote()" > /dev/null
      ask -c "UPDATE app.sites SET name = name || ' ' WHERE ctid = (SELECT min(ctid) FROM app.sites)"
      echo "one row in the copy was changed on purpose"
    fi
    ask < sql/fingerprint.sql | sort > "$dir/found"
    if diff "$dir/expected" "$dir/found" > "$dir/diff"; then
      note data same; echo "every table is the same"
    else
      note data different; echo "DIFFERENT (< live, > restored):"; cat "$dir/diff"
    fi
    [ "$(ask -c 'SELECT pg_is_in_recovery()')" = f ] || ask -c "SELECT pg_promote()" > /dev/null
    # Reads every table and index and looks for damage.
    if inside pg_amcheck --install-missing --heapallindexed -j 2 -d telemetry > "$dir/amcheck" 2>&1; then note damage none; echo "no damaged table or index"
    else note damage found; tail -10 "$dir/amcheck"; fi
    [ "$(fact data)" = same ] && [ "$(fact damage)" = none ]
    ;;
  report)
    echo "Restore test of $(scripts/lab-name.sh), $(date -u '+%F %T') UTC"
    echo "backup used:        $(fact backup)"
    echo "restored to:        $(fact position), $(fact taken)"
    echo "backup files back:  $(fact files_seconds) s"
    echo "database open:      $(fact seconds) s"
    echo "tables compared:    $(cat "$dir/expected" 2> /dev/null | wc -l | tr -d ' ')"
    echo "data:               $(fact data)"
    echo "damage:             $(fact damage)"
    [ ! -s "$dir/expected" ] || { echo "table | rows"; awk -F'|' '{print "  " $1 " | " $2}' "$dir/expected"; }
    if [ "$(fact data)" = same ] && [ "$(fact damage)" = none ]; then
      echo "RESULT: PASS. $(awk -F'|' '{n += $2} END {print n}' "$dir/expected") rows restored and equal, open after $(fact seconds) s"
    else echo "RESULT: FAIL"; fi
    ;;
  *) echo "usage: restore-test.sh expect|restore|compare|report"; exit 2 ;;
esac
