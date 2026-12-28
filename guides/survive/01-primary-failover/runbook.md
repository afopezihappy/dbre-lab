# Survive 01 - The Primary Loses Its Power

**Time:** 15 minutes. **Only for the lab.**

**Tested:** 2026-12-27 UTC, as step 6 of the demo, which cuts the power in the same way: `pg2` off, 28.2 s without a confirmed write, 0 confirmed writes lost. `validate.sh` passed afterwards.

Start the failure:

On your **Mac**, in the project folder:

```bash
guides/survive/01-primary-failover/inject.sh
```

## Alert

`PrimaryMissing`, then `LeaderChanged` and `TargetDown`.

## Symptoms

- Writes fail for about 30 seconds, then work again
- One server is missing in the member list
- `NoSyncStandby` may appear for a moment

## Impact

All writes stop until a replica takes over. No confirmed write is lost, as long as a synchronous replica was listed when the power went off.

## Key Concepts for Revision

- **Leader lock:** a record in etcd that the primary renews. It expires after 30 seconds
- **Synchronous replica:** has each write before the client hears "done"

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

### Step 4: Turn the lost server on

In production you find out first why it died. Here we know. Use the name that `inject.sh` printed.

On your **Mac**, in the project folder:

```bash
scripts/power-on.sh [PROFILE] [SERVER]
```

The old primary comes back as a replica, without any manual step.

### Step 5: Test what the application uses

A healthy database is not enough. The pooler must also know who is primary now.

On your **Mac**, in the project folder:

```bash
scripts/play.sh pooler-primary-test.yml
```

Expected output (yours will differ):

```text
    "msg": "PASS: accepts standby, refuses read-write"
    "msg": "PASS: accepts standby, refuses read-write"
    "msg": "PASS: accepts read-write, refuses standby"
```

## Check your work

On your **Mac**, in the project folder:

```bash
guides/survive/01-primary-failover/validate.sh
```

Every line must say `PASS`.

## Layer 2 - Investigate

Compare two times: when the lock expired and when clients could write again. If the second is much later, the database is
not the problem, the way to it is. We found two such cases: a load balancer that needed 13.6 seconds longer, and a
PgBouncer that refused every client on the new primary for 265 seconds.

## Layer 3 - Prevent

- Repeat this drill every month
- Test through the path that the application uses
- Clients must try again after an error

## In short

> I cut the power of the primary several times while a client was writing. A replica took over in about 30 seconds and no confirmed write was lost. The drill also showed that my connection pooler refused clients after a failover, which no database check had shown.
