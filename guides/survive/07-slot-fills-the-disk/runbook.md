# Survive 07 - A Stopped Subscriber Fills the Disk

**Time:** 20 minutes. **Only for the lab.**

**Tested:** 2026-12-27 UTC. RDS kept 1466 MB for the stopped subscriber. After the restart everything was caught up.

Start the failure:

On your **Mac**, in the project folder:

```bash
guides/survive/07-slot-fills-the-disk/inject.sh
```

## Alert

`SlotInactive` and `SubscriptionDown`. Above 2 GiB also `SlotKeepsWal` and the CloudWatch alarm. This exercise stays below that.

## Symptoms

- Free storage on RDS falls
- The slot is not active

## Impact

RDS keeps every change for the subscriber. Without a limit its disk would fill and RDS would stop. We set a limit of 4 GB: after that RDS drops the slot and stays up, but the copy must be rebuilt.

## Key Concepts for Revision

- **Replication slot:** a bookmark. RDS keeps all WAL after it
- **max_slot_wal_keep_size:** the limit that protects the disk

## Layer 1 - Quick Fix

### Step 1: Look at the slot

Read `active` and `wal_kept`.

On your **Mac**, in the project folder:

```bash
scripts/play.sh replication-status.yml
```

Expected output (yours will differ):

```text
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status | wal_kept | not_confirmed ",
        "---------------+--------+------------+----------+---------------",
        " app_reference | f      | reserved   | 1466 MB  | 1466 MB"
    ]
}
ok: [pg3] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running | latest_end_time | apply_error_count ",
        "---------------+------------+---------+-----------------+-------------------",
        " app_reference | f          | f       |                 |                 8",
        "",
        "2026-12-27 02:43:51.768 UTC [12714] CONTEXT:  processing remote data for replication origin \"pg_114373\" during message type \"UPDATE\" in transaction 3026, finished at 8/1C001D78",
        "2026-12-27 02:43:51.770 UTC [2194] LOG:  background worker \"logical replication worker\" (PID 12714) exited with exit code 1",
        "2026-12-27 02:43:56.718 UTC [12758] LOG:  logical replication apply worker for subscription \"app_reference\" has started",
        "2026-12-27 02:44:29.791 UTC [12758] LOG:  logical replication worker for subscription \"app_reference\" will stop because the subscription was disabled"
    ]
}
```

### Step 2: Start the subscriber again

Here somebody turned it off. In real life find out why first.

On your **Mac**, in the project folder:

```bash
scripts/play.sh subscription.yml -e do=enable
```

### Step 3: Look again

The slot must be active, and `wal_kept` must fall.

On your **Mac**, in the project folder:

```bash
scripts/play.sh replication-status.yml
```

## Check your work

On your **Mac**, in the project folder:

```bash
guides/survive/07-slot-fills-the-disk/validate.sh
```

Every line must say `PASS`.

## Layer 2 - Investigate

If the slot is already lost, enabling does not help. Rebuild the copy with `scripts/play.sh subscription.yml -e do=rebuild`. It deletes the copied rows and copies them again, and it refuses to run while the slot still works.

Watch out for the metric: when the slot is gone, AWS reports `-1`. Our first alarm turned green at that moment.

## Layer 3 - Prevent

- Always set `max_slot_wal_keep_size`
- Alert long before the limit
- Make the alarm also fire when the slot disappears

## In short

> I stopped the subscriber until RDS dropped its slot. My own alarm turned green exactly then, because the metric drops to minus one. I fixed the alarm and repeated the failure to prove it.
