# IdleInTransaction

**What it means:** A transaction is open for more than a minute and does nothing.

**Impact:** It keeps its locks and holds back vacuum.

## Look

1. On **the server in the alert, as postgres, in psql**:

```
SELECT pid, usename, state, now() - xact_start AS transaction_age, wait_event, left(query, 60) AS query
FROM pg_stat_activity WHERE backend_type = 'client backend' ORDER BY xact_start;
```

   state `idle in transaction`: which application?

## Fix

`SELECT pg_terminate_backend(<pid>);`

## So it does not come back

idle_in_transaction_session_timeout.
