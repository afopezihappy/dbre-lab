# PrimaryMissing

**What it means:** Patroni reports no server that accepts writes.

**Impact:** All writes stop.

## Look

1. On **any database server, as ec2-user**:

```
sudo /usr/local/bin/pctl list
```

   Is there a Leader? If a replica is taking over, this ends in about 30 seconds.

2. On **any etcd server, as ec2-user**:

```
sudo systemctl status etcd
```

   Patroni cannot choose a primary without 2 of 3 etcd members.

## Fix

Wait 60 seconds for the automatic failover. If there is still no Leader, bring etcd back first, then Patroni.

## So it does not come back

Drill D1, monthly.
