# DiskAlmostFull

**What it means:** A disk is more than 80% full.

**Impact:** A full WAL disk stops the database.

## Look

1. On **the server in the alert, as ec2-user**:

```
sudo du -xh --max-depth=2 / /pgdata /pgwal 2>/dev/null | sort -h | tail
```

   WAL, logs or data?

2. On **the primary, as postgres, in psql**:

```
SELECT slot_name, active, restart_lsn FROM pg_replication_slots;
```

   An inactive slot keeps WAL.

## Fix

Remove the cause: the slot, the failed archiving, old logs. **Never delete files in pg_wal.** Or grow the disk.

## So it does not come back

Limits on WAL and logs.
