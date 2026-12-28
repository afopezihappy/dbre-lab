# Survive 02 - A Whole Zone Is Lost

**Time:** 15 minutes. **Only for the lab.**

**Tested:** 2026-12-27 UTC. `pg1` and `etcd1` without power: 26.8 s without a confirmed write, 0 lost.

Start the failure:

On your **Mac**, in the project folder:

```bash
guides/survive/02-zone-loss/inject.sh
```

## Alert

`PrimaryMissing`, `EtcdMemberDown`, `TargetDown`.

## Symptoms

- The primary and one etcd server disappear together
- Writes stop for about 30 seconds

## Impact

The same as losing the primary, but the cluster now has no reserve: one more etcd server lost and there is no majority.

## Key Concepts for Revision

- **Majority:** 2 of 3 etcd members. With one lost it still works
- **Zone:** one or more data centers with their own power and network

## Layer 1 - Quick Fix

### Step 1: Connect to a database server

Session Manager opens a shell. Choose one that still runs.

On your **Mac**:

```bash
aws ssm start-session --profile [PROFILE] --region us-east-1 --target [INSTANCE_ID]
```

You are on the server as `ssm-user`.

### Step 2: Look at the cluster

One Leader must exist, and it must not be the lost server.

On **that server**, as **ssm-user**:

```bash
sudo /usr/local/bin/pctl list
```

Expected output (yours will differ):

```text
+ Cluster: dbre-lab (7723324113744707512) -+----+-------------+-----+------------+-----+
| Member | Host | Role         | State     | TL | Receive LSN | Lag | Replay LSN | Lag |
+--------+------+--------------+-----------+----+-------------+-----+------------+-----+
| pg1    | pg1  | Sync Standby | streaming | 20 |   5/A040D28 |   0 |  5/A040D28 |   0 |
| pg2    | pg2  | Replica      | streaming | 20 |   5/A040D28 |   0 |  5/A040D28 |   0 |
| pg3    | pg3  | Leader       | running   | 20 |             |     |            |     |
+--------+------+--------------+-----------+----+-------------+-----+------------+-----+
```

### Step 3: Leave the server

Close the session.

On **that server**, as **ssm-user**:

```bash
exit
```

### Step 4: Turn both servers on

Use both names that `inject.sh` printed.

On your **Mac**, in the project folder:

```bash
scripts/power-on.sh [PROFILE] [DATABASE_SERVER] [ETCD_SERVER]
```

## Check your work

On your **Mac**, in the project folder:

```bash
guides/survive/02-zone-loss/validate.sh
```

Every line must say `PASS`.

## Layer 2 - Investigate

Ask first: is it one server, or everything in one zone? The AWS console shows the zone of each instance. If a real zone is
down, do not wait for it. The cluster already runs in the two others.

## Layer 3 - Prevent

- Never put two etcd members in one zone
- Have enough free capacity to run on two zones

## In short

> I turned off the primary and an etcd member in the same zone. The cluster kept its majority and lost no confirmed write. The limit of my test is that the load balancer's own part in that zone stayed up.
