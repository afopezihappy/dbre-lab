# Survive 04 - Somebody Dropped a Table

**Time:** 30 minutes. **Only for the lab.**

**Tested:** 2026-12-27 UTC, twice. The table came back with 200,000 rows and the same fingerprint, the second time 26 s after the start of the restore.

Start the failure:

On your **Mac**, in the project folder:

```bash
guides/survive/04-dropped-table/inject.sh
```

## Alert

No alert. A person tells you that `public.invoices` is gone.

## Symptoms

- Queries say `relation "public.invoices" does not exist`
- Everything else works

## Impact

One table is lost. Replicas do not help, because they dropped it too, a moment later.

## Key Concepts for Revision

- **Point-in-time restore:** a backup plus the WAL up to a chosen moment
- **Side copy:** a second PostgreSQL next to production. We never restore over the running database for one table

## Layer 1 - Quick Fix

### Step 1: Connect to the primary

The database is small here, so the primary can do the restore. For a large one use a separate server.

On your **Mac**:

```bash
aws ssm start-session --profile [PROFILE] --region us-east-1 --target [INSTANCE_ID]
```

### Step 2: Become postgres

This user owns the database files.

On the **primary**, as **ssm-user**:

```bash
sudo su - postgres
```

### Step 3: List the newest WAL files

The WAL records every change with its time. `-t` sorts by time, newest first.

On the **primary**, as **postgres**:

```bash
ls -t /pgwal/16
```

Note the newest file and an older one, written before the accident. The names are hexadecimal numbers, so F9 comes before FA.

### Step 4: Find the moment of the drop

`pg_waldump` prints the WAL as text. A transaction that deletes a table's files has the word `rels:`.

On the **primary**, as **postgres**:

```bash
/usr/pgsql-16/bin/pg_waldump -p /pgwal/16 --rmgr=Transaction [OLDER_FILE] [NEWEST_FILE] | grep 'rels:'
```

Expected output (yours will differ):

```text
... desc: COMMIT 2026-12-27 02:42:03.972718 UTC; rels: base/40960/114759 base/40960/114762 base/40960/114763; ...
```

An error `invalid record length` for the newest file is normal, because the file is still being written. Background jobs can appear here too. Choose the line that fits the time people told you, and take a moment **one second before** it.

### Step 5: Make a folder for the side copy

`-m 700` keeps it private. PostgreSQL insists on that.

On the **primary**, as **postgres**:

```bash
mkdir -m 700 /pgdata/side
```

### Step 6: Restore to that moment

`--type=time` with `--target` stops just before the mistake. `--archive-mode=off` keeps the copy from writing into the real archive.

On the **primary**, as **postgres**:

```bash
pgbackrest --stanza=dbre-lab --pg1-path=/pgdata/side --type=time --target="[TIME]+00" --target-action=promote --archive-mode=off restore
```

### Step 7: Start the side copy on another port

Port 5433, and no network address, so no application can reach it by mistake. The copy also contains our subscription to RDS. `max_logical_replication_workers=0` keeps it from using the slot of production.

On the **primary**, as **postgres**:

```bash
/usr/pgsql-16/bin/pg_ctl -D /pgdata/side -w -t 600 -l /tmp/side.log -o "-c port=5433 -c listen_addresses= -c shared_buffers=128MB -c max_connections=100 -c max_worker_processes=8 -c max_wal_senders=10 -c max_logical_replication_workers=0 -c cluster_name=side" start
```

Expected output (yours will differ):

```text
server started
```

### Step 8: Wait until it reached the moment

"Started" is not "ready". The copy is still replaying the WAL. `t` means still replaying, `f` means done.

On the **primary**, as **postgres**:

```bash
psql -h /run/postgresql -p 5433 -d telemetry -c "SELECT pg_is_in_recovery()"
```

Expected output (yours will differ):

```text
 pg_is_in_recovery
-------------------
 f
```

Repeat it until you see `f`. When I tested this page I skipped the wait, and the table seemed to be missing.

### Step 9: Look at the table there

Always look before you copy.

On the **primary**, as **postgres**:

```bash
psql -h /run/postgresql -p 5433 -d telemetry -c "SELECT count(*) FROM public.invoices"
```

Expected output (yours will differ):

```text
 count
--------
 200000
```

If the table is missing although the copy says `f`, the time was too late. Remove the copy and try an earlier one.

### Step 10: Save the table to a file

`-t` takes only this table.

On the **primary**, as **postgres**:

```bash
/usr/pgsql-16/bin/pg_dump -h /run/postgresql -p 5433 -d telemetry -t public.invoices -f /tmp/invoices.sql
```

### Step 11: Load it into production

`ON_ERROR_STOP=1` stops at the first error.

On the **primary**, as **postgres**:

```bash
psql -d telemetry -v ON_ERROR_STOP=1 -f /tmp/invoices.sql
```

Expected output (yours will differ):

```text
COPY 200000
```

### Step 12: Stop the side copy

`immediate` is fine, because we throw it away.

On the **primary**, as **postgres**:

```bash
/usr/pgsql-16/bin/pg_ctl -D /pgdata/side -m immediate stop
```

### Step 13: Remove the side copy

Read the path twice before you press Enter. It must end in `/pgdata/side`.

On the **primary**, as **postgres**:

```bash
rm -rf /pgdata/side
```

### Step 14: Become ssm-user again

Leave the postgres user.

On the **primary**, as **postgres**:

```bash
exit
```

### Step 15: Leave the server

Close the session.

On the **primary**, as **ssm-user**:

```bash
exit
```

## Check your work

On your **Mac**, in the project folder:

```bash
guides/survive/04-dropped-table/validate.sh
```

Every line must say `PASS`.

## Layer 2 - Investigate

Who dropped it, and with which role? An application role should not be allowed to drop tables. Check the owner of the table.

## Layer 3 - Prevent

- Applications do not own their tables
- Schema changes go through the pipeline, not through psql
- Practice this restore, so that nobody reads it for the first time at 3 a.m.

## In short

> I practiced a dropped table. With pgBackRest I restored a copy beside production, stopped just before the drop, and copied one table back in 15 seconds. The same mistake on RDS took about 25 minutes, because RDS always builds a whole new instance.
