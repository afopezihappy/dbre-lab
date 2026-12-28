#!/bin/bash
# Stops two of three etcd members while a client on etcd3 writes. Takes about 2 minutes.
source "$(dirname "$0")/../lib.sh"
ready_to_break
scripts/play.sh drill.yml -e client=etcd3 -e event=stop_etcd -e path=direct -e '{"victims":["etcd1","etcd2"]}' | grep -E '^ +"'
