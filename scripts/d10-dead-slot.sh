#!/bin/bash
# D10, on ops1: a checkpoint drops a slot that is past the cap. Shows the state before and after.
state() { echo "$(date -u +%H:%M:%S) $(/usr/local/bin/rds-sql master -At -F ' ' -c "SELECT slot_name, active, wal_status FROM pg_replication_slots")"; }
state; /usr/local/bin/rds-sql master -c CHECKPOINT; state
