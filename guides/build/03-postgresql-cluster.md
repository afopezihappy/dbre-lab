# The PostgreSQL Cluster

**Estimated time:** 30 minutes

**What you will learn:**
- How etcd, Patroni and PostgreSQL fit together
- How to read the member list
- What a synchronous replica is

**Prerequisites:**
- Build 02 is done
- You read the concept page "Why It Is Built This Way"

---

## The idea

etcd comes first, because Patroni needs a place for the leader lock. Then Patroni starts PostgreSQL. **You never start
PostgreSQL yourself in this setup.** Patroni does.

---

## Step 1: Install etcd

Three members, one in each zone. Two must agree on every change.

On your **Mac**, in the project folder:

```bash
scripts/play.sh etcd.yml
```

Each server ends with `failed=0`.

---

## Step 2: Install PostgreSQL and Patroni

The first server creates the database. The two others copy it.

On your **Mac**, in the project folder:

```bash
scripts/play.sh db.yml
```

---

## Step 3: Run it a second time

A second run must find nothing to change. Then the servers match everything that Ansible manages.

On your **Mac**, in the project folder:

```bash
scripts/play.sh db.yml
```

Look for `changed=0` on all three servers.

---

## Step 4: Connect to a database server

Session Manager opens a shell on the server. No SSH port is open.

On your **Mac**:

```bash
aws ssm start-session --profile [PROFILE] --region us-east-1 --target [INSTANCE_ID]
```

You are now on the server as `ssm-user`.

---

## Step 5: Look at the cluster

`pctl` is our small wrapper around `patronictl`. It loads the password from memory, so none is on the disk.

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

Read three things: there is one `Leader`, one `Sync Standby`, and the lag is 0 or small. Your leader can be another server.

---

## Step 6: Leave the server

Always close the session when you are done.

On **pg1**, as **ssm-user**:

```bash
exit
```

---

## Check

- [ ] One Leader, one Sync Standby, one Replica
- [ ] The second run said `changed=0`
