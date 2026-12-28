#!/bin/bash
# Drill D6 on one server: the database dies without a clean stop and its files are gone.
# WAL that had not reached the bucket is lost too, as it would be with a lost disk.
systemctl kill --kill-whom=all --signal=KILL patroni
systemctl stop patroni
pkill -KILL -x postgres
pkill -KILL -f 'pgbackrest.*archive-push'
find /pgdata/16 /pgwal/16 /var/spool/pgbackrest -mindepth 1 -delete
rm -f /usr/local/bin/lose-data
