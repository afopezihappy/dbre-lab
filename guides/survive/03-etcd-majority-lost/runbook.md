# Survive 03 - etcd Loses Its Majority

**Time:** 15 minutes. **Only for the lab.**

**Tested:** 2026-12-27 UTC. 340 of 340 writes confirmed in a run during which two members were stopped.

Start the failure:

On your **Mac**, in the project folder:

```bash
guides/survive/03-etcd-majority-lost/inject.sh
```

## Alert

`EtcdMemberDown` for two members.

## Symptoms

- Writes go on
- A failover is not possible now

## Impact

No user notices anything. But if a database server fails now, the primary stops accepting writes to stay safe.

## Key Concepts for Revision

- **Failsafe mode:** the primary asks every replica directly, and goes on while all of them answer
- **Split brain:** two servers that both think they are primary. The rules above exist to prevent it

## Layer 1 - Quick Fix

### Step 1: Connect to etcd1

Find its instance ID in the AWS console.

On your **Mac**:

```bash
aws ssm start-session --profile [PROFILE] --region us-east-1 --target [INSTANCE_ID]
```

### Step 2: Start etcd

In production, look at the reason first: `sudo journalctl -u etcd -n 50`.

On **etcd1**, as **ssm-user**:

```bash
sudo systemctl start etcd
```

### Step 3: Check it

It must say `active`.

On **etcd1**, as **ssm-user**:

```bash
systemctl is-active etcd
```

Expected output (yours will differ):

```text
active
```

### Step 4: Leave the server

Close the session.

On **etcd1**, as **ssm-user**:

```bash
exit
```

Now do the same steps on **etcd2**.

## Check your work

On your **Mac**, in the project folder:

```bash
guides/survive/03-etcd-majority-lost/validate.sh
```

Every line must say `PASS`.

## Layer 2 - Investigate

The Patroni log on the primary says: `continue to run as a leader because failsafe mode is enabled and all members are accessible`.

## Layer 3 - Prevent

- Patch etcd servers one at a time
- Treat one lost member as urgent, although users notice nothing

## In short

> I stopped two of three etcd members. All writes still succeeded, because the primary could reach every replica directly. I also know the limit: with one more server lost it would have stopped, on purpose.
