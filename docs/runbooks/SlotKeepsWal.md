# SlotKeepsWal

**What it means:** RDS keeps more than 2 GiB of changes for the subscriber.

**Impact:** At 4 GiB RDS drops the slot. Then the copy must be rebuilt.

## Look

1. On **Mac, project folder**:

```
scripts/play.sh replication-status.yml
```

   Slot active? Subscription running? Error in the log?

## Fix

Get the subscriber running before 4 GiB. A missing column is the usual cause: add it on the cluster.

## So it does not come back

Migrations: subscriber first, publisher second (D9).
