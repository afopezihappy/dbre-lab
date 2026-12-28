#!/bin/bash
# Cuts the power of the primary while a client on etcd3 writes. Takes about 2 minutes.
source "$(dirname "$0")/../lib.sh"
ready_to_break
echo "$victim" > .lab/survive-01
echo "the power of $victim goes off 20 seconds after the writes start"
scripts/play.sh drill.yml -e client=etcd3 -e event=power -e path=direct -e "{\"victims\":[\"$victim\"]}" | grep -E '^ +"'
