# WalArchiveFailing

**What it means:** PostgreSQL cannot send WAL to S3.

**Impact:** A restore would miss everything since the last file. The WAL disk fills up.

## Look

1. On **the primary, as ec2-user**:

```
sudo -u postgres pgbackrest --stanza=dbre-lab check
```

   The error: access, network or settings?

2. On **the server in the alert, as postgres, in psql**:

```
SELECT last_archived_time, last_failed_time, last_failed_wal FROM pg_stat_archiver;
```

   Failing since when?

## Fix

Fix the cause. PostgreSQL sends the waiting files by itself.

## So it does not come back

Run the check after every change to access rules or network.
