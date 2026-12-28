# ConnectionsNearLimit

**What it means:** More than 80% of the connections are in use.

**Impact:** Soon new clients are refused.

## Look

1. On **the server in the alert, as postgres, in psql**:

```
SELECT usename, application_name, state, count(*) FROM pg_stat_activity GROUP BY 1, 2, 3 ORDER BY 4 DESC;
```

   One application with many idle connections?

## Fix

Send that application through PgBouncer. End its idle sessions if clients are already refused.

## So it does not come back

No application connects to port 5432 directly.
