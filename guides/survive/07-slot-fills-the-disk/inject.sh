#!/bin/bash
# Stops the subscriber and writes about 1.5 GB of WAL on RDS. Below the 4 GB cap, so nothing is lost.
source "$(dirname "$0")/../lib.sh"
scripts/play.sh subscription.yml -e do=disable > /dev/null
scripts/play.sh ops-run.yml -e '{"script":"ansible/files/make-wal.sh","script_args":"6"}' | grep round
