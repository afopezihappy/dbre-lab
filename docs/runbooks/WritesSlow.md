# WritesSlow

**What it means:** More than 5% of writes took longer than 50 ms.

**Impact:** Applications feel slow.

## Look

1. On **the server in the alert, as postgres, in psql**:

```
SELECT wait_event_type, wait_event, count(*) FROM pg_stat_activity WHERE state = 'active' GROUP BY 1, 2 ORDER BY 3 DESC;
```

   `SyncRep`: the standby is slow. `WALWrite` or `WALSync`: the disk. `Lock`: see BlockedSessions.

## Fix

Fix the slow part. Do not turn off synchronous replication to be faster.
