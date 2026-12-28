# EtcdMemberDown

**What it means:** One etcd member does not answer.

**Impact:** None while 2 of 3 are up. One more loss stops failovers.

## Look

1. On **the server in the alert, as ec2-user**:

```
sudo systemctl status etcd
```

   Stopped, or failing again and again?

2. On **the server in the alert, as ec2-user**:

```
df -h /
```

   etcd stops on a full disk.

## Fix

`sudo systemctl start etcd`. Do not touch the other two members.

## So it does not come back

Patch etcd servers one at a time.
