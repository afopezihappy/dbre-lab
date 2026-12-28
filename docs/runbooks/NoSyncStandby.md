# NoSyncStandby

**What it means:** No second server confirms the commits.

**Impact:** Writes go on, but losing the primary now would lose data.

## Look

1. On **any database server, as ec2-user**:

```
sudo /usr/local/bin/pctl list
```

   Are the replicas running and streaming?

## Fix

Start Patroni on the replica that is down: `sudo systemctl start patroni`.

## So it does not come back

Never restart both replicas at the same time.
