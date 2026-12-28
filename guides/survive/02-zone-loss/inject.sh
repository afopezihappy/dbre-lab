#!/bin/bash
# Cuts the power of the primary and of the etcd server in the same zone. Takes about 2 minutes.
source "$(dirname "$0")/../lib.sh"
ready_to_break
n=${victim#pg}
client=etcd$((n % 3 + 1))
echo "$victim etcd$n" > .lab/survive-02
echo "$victim and etcd$n lose their power 20 seconds after the writes start"
scripts/play.sh drill.yml -e client=$client -e event=power -e path=direct -e "{\"victims\":[\"$victim\",\"etcd$n\"]}" | grep -E '^ +"'
