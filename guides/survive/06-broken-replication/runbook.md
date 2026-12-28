# Survive 06 - A Migration Broke Replication

**Time:** 20 minutes. **Only for the lab.**

**Tested:** 2026-12-27 UTC. Replication stopped, and went on after the column was added. No row was lost.

Start the failure:

On your **Mac**, in the project folder:

```bash
guides/survive/06-broken-replication/inject.sh
```

## Alert

`SubscriptionDown`, later `SlotInactive`.

## Symptoms

- The migration on RDS reported success
- New data from RDS no longer arrives on the cluster
- RDS shows no error

## Impact

Business data on the cluster gets old, for **all** tables, not only the changed one. Telemetry goes on.

## Key Concepts for Revision

- **Logical replication:** copies rows, not schema changes
- **Order:** one failed change stops everything behind it

## Layer 1 - Quick Fix

### Step 1: Look at both ends

The error is on the subscriber, not on RDS.

On your **Mac**, in the project folder:

```bash
scripts/play.sh replication-status.yml
```

Expected output (yours will differ):

```text
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status |  wal_kept  | not_confirmed ",
        "---------------+--------+------------+------------+---------------",
        " app_reference | f      | reserved   | 2432 bytes | 2376 bytes"
    ]
}
ok: [pg3] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running | latest_end_time | apply_error_count ",
        "---------------+------------+---------+-----------------+-------------------",
        " app_reference | t          | f       |                 |                 8",
        "",
        "2026-12-27 02:43:51.716 UTC [12714] LOG:  logical replication apply worker for subscription \"app_reference\" has started",
        "2026-12-27 02:43:51.768 UTC [12714] ERROR:  logical replication target relation \"app.devices\" is missing replicated column: \"survive_note\"",
        "2026-12-27 02:43:51.768 UTC [12714] CONTEXT:  processing remote data for replication origin \"pg_114373\" during message type \"UPDATE\" in transaction 3026, finished at 8/1C001D78",
        "2026-12-27 02:43:51.770 UTC [2194] LOG:  background worker \"logical replication worker\" (PID 12714) exited with exit code 1"
    ]
}
```

The message names the missing column.

### Step 2: Connect to the primary

The column must be added there.

On your **Mac**:

```bash
aws ssm start-session --profile [PROFILE] --region us-east-1 --target [INSTANCE_ID]
```

### Step 3: Become postgres

This user may change every table.

On the **primary**, as **ssm-user**:

```bash
sudo su - postgres
```

### Step 4: Open the database

`-d` is the database name.

On the **primary**, as **postgres**:

```bash
psql -d telemetry
```

### Step 5: Add the same column

Same name and same type as on RDS.

On the **primary**, in **psql**:

```sql
ALTER TABLE app.devices ADD COLUMN IF NOT EXISTS survive_note text;
```

Expected output (yours will differ):

```text
ALTER TABLE
```

Replication tries again every few seconds and goes on by itself.

### Step 6: Leave psql

`\q` quits.

On the **primary**, in **psql**:

```bash
\q
```

### Step 7: Become ssm-user again

Leave the postgres user.

On the **primary**, as **postgres**:

```bash
exit
```

### Step 8: Leave the server

Close the session.

On the **primary**, as **ssm-user**:

```bash
exit
```

## Check your work

On your **Mac**, in the project folder:

```bash
guides/survive/06-broken-replication/validate.sh
```

Every line must say `PASS`.

## Layer 2 - Investigate

In a real incident you add the column with a migration file, so that both sides stay in version control. The step above is the
fast repair. Write the file directly afterwards, otherwise the drift check will find your change.

To clean up after this exercise, run `cleanup.sh` in the same folder. It removes the column from RDS first and from the cluster second, and gives site 1 its name back. Repair replication before you run it.

## Layer 3 - Prevent

- Add: subscriber first, publisher second
- Remove: publisher first, subscriber second
- Alert on the subscriber, not only on RDS

## In short

> I added a column on RDS only. The migration said success, but replication had stopped for every table. It went on by itself as soon as the column existed on the subscriber, with no row lost. Since then my rule is: subscriber first.
