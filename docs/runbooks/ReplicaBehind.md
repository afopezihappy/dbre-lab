# ReplicaBehind

**What it means:** A replica has more than 50 MB of changes to apply.

**Impact:** Old data on that replica, and a slower takeover.

## Look

1. On **the primary, as postgres, in psql**:

```
SELECT application_name, state, sent_lsn, replay_lsn, replay_lag FROM pg_stat_replication;
```

   sent_lsn far ahead of replay_lsn: the replica applies slowly. Both behind: the network.

2. On **the replica, as postgres, in psql**:

```
SELECT pg_is_wal_replay_paused();
```

   Patroni resumes a paused replica within seconds, so `t` that stays means Patroni is not running there.

3. On **the replica, as postgres, in psql**:

```
SELECT pid, usename, state, now() - xact_start AS transaction_age, wait_event, left(query, 60) AS query
FROM pg_stat_activity WHERE backend_type = 'client backend' ORDER BY xact_start;
```

   A long report can hold the replay back.

## Fix

Start Patroni if it is down. End the query that holds the replay back.

## So it does not come back

Keep long reports off the synchronous standby.
