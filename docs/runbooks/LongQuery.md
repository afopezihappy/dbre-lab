# LongQuery

**What it means:** One query runs for more than 2 minutes.

**Impact:** It holds back vacuum and may hold locks.

## Look

1. On **the server in the alert, as postgres, in psql**:

```
SELECT pid, usename, state, now() - xact_start AS transaction_age, wait_event, left(query, 60) AS query
FROM pg_stat_activity WHERE backend_type = 'client backend' ORDER BY xact_start;
```

   Who is it, and is it expected?

## Fix

Ask the owner. Then `SELECT pg_cancel_backend(<pid>);`

## So it does not come back

statement_timeout for each role.
