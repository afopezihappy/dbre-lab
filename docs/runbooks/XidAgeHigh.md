# XidAgeHigh

**What it means:** Rows were not frozen for 500 million transactions.

**Impact:** None yet. Near 2.1 billion PostgreSQL refuses writes.

## Look

1. On **the server in the alert, as postgres, in psql**:

```
SELECT relname, age(relfrozenxid) FROM pg_class WHERE relkind = 'r' ORDER BY 2 DESC LIMIT 5;
```

   Which tables?

2. On **the server in the alert, as postgres, in psql**:

```
SELECT pid, usename, state, now() - xact_start AS transaction_age, wait_event, left(query, 60) AS query
FROM pg_stat_activity WHERE backend_type = 'client backend' ORDER BY xact_start;
```

   An old transaction stops the freezing.

## Fix

End the old transaction, then `VACUUM (FREEZE, VERBOSE) <table>;`

## So it does not come back

Watch old transactions, slots and autovacuum.
