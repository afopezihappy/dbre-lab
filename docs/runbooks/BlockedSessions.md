# BlockedSessions

**What it means:** Sessions wait for a lock.

**Impact:** Those requests hang.

## Look

1. On **the server in the alert, as postgres, in psql**:

```
SELECT pid, pg_blocking_pids(pid) AS blocked_by, left(query, 60) AS query FROM pg_stat_activity WHERE cardinality(pg_blocking_pids(pid)) > 0;
```

   The pid that is in blocked_by but not blocked itself is the cause.

## Fix

End the first blocker: `SELECT pg_terminate_backend(<pid>);`

## So it does not come back

lock_timeout for migrations, short transactions.
