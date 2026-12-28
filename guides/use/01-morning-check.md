# Ticket 1 - Is Everything Healthy?

| | |
|---|---|
| **Time** | 15 minutes |
| **You practice** | Reading the state of a cluster in the right order |
| **Before** | Build 03 to 07 |

## The ticket

> "We had a power problem in one data center last night. Is the database fine? I need a yes or no before 9."

Answer with evidence, not with a feeling.

## Exercise 1: The cluster

On your **Mac**, connect to **pg1**:

```bash
aws ssm start-session --profile [PROFILE] --region us-east-1 --target [INSTANCE_ID]
```

On **pg1**, as **ssm-user**:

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

Questions:

1. Who is primary?
2. Which replica would take over without losing a write?
3. What does the number in the `TL` column tell you? (It grows by one with every change of the primary.)

Leave the server:

```bash
exit
```

## Exercise 2: The path of the application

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

Why is this a different question from exercise 1?

## Exercise 3: Replication from RDS

On your **Mac**, in the project folder:

```bash
scripts/play.sh replication-status.yml
```

Find three values: `active`, `wal_kept` and `running`.

## Your answer

Write two sentences for the manager: yes or no, and which three facts prove it.
