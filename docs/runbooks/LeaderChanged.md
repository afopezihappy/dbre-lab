# LeaderChanged

**What it means:** The timeline went up, so another server became primary.

**Impact:** Short pause in writes. Information only.

## Look

1. On **any database server, as ec2-user**:

```
sudo /usr/local/bin/pctl list
```

   All three members present, lag 0?

2. On **the server in the alert, as ec2-user**:

```
sudo journalctl -u patroni -n 50 --no-pager
```

   Planned switchover or lost server?

## Fix

None if it was planned. Otherwise find out why the old primary was lost.

## So it does not come back

Note every planned switchover before it starts.
