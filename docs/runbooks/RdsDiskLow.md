# RdsDiskLow

**What it means:** RDS has less than 4 GiB of disk left.

**Impact:** RDS stops when the disk is full.

## Look

1. On **Mac, project folder**:

```
scripts/play.sh replication-status.yml
```

   WAL kept for a slot is the usual cause.

## Fix

Fix the subscriber, or raise `allocated_storage` in Terraform. It cannot be made smaller again.

## So it does not come back

max_slot_wal_keep_size, already set to 4 GB.
