# Survive 05 - All Three Servers Lose Their Data

**Time:** 30 minutes. **Only for the lab.**

**Tested:** 2026-12-25, with a database of 23 MB. **Not repeated since then**, and `inject.sh` and `validate.sh` of this scenario were not run in this form.

Start the failure:

On your **Mac**, in the project folder:

```bash
guides/survive/05-all-servers-lose-data/inject.sh yes-destroy-the-data
```

## Alert

`PrimaryMissing`, and no replica takes over.

## Symptoms

- No server accepts connections
- The data folders are empty on all three servers

## Impact

Everything stops. Data since the last archived WAL file is lost, at most about one minute.

## Key Concepts for Revision

- **RPO:** how much data you may lose. Here it is limited by `archive_timeout`, 60 seconds
- **RTO:** how long the service may be down

## Layer 1 - Quick Fix

### Step 1: Make sure that all data is really gone

If one server still has data, a normal failover is better than a restore.

On your **Mac**, in the project folder:

```bash
cd ansible
```

### Step 2: Look at the folders

Each server must show nothing.

On your **Mac**, in the `ansible` folder:

```bash
ansible db -b -m command -a "ls -A /pgdata/16"
```

### Step 3: Go back

The next command starts in the project folder.

On your **Mac**, in the `ansible` folder:

```bash
cd ..
```

### Step 4: Rebuild from S3

It refuses to run if any server still has data. It restores one server, then the two others copy it.

On your **Mac**, in the project folder:

```bash
scripts/play.sh rebuild.yml
```

### Step 5: Return to the normal settings

The rebuild used special settings.

On your **Mac**, in the project folder:

```bash
scripts/play.sh db.yml
```

## Check your work

On your **Mac**, in the project folder:

```bash
guides/survive/05-all-servers-lose-data/validate.sh
```

Every line must say `PASS`.

## Layer 2 - Investigate

Compare the last confirmed write of your clients with the newest row in the database. That difference is your real data loss.

RDS may already count business changes from the lost minute as delivered. So compare both sides with `scripts/play.sh rds.yml --tags compare`. If they differ, copy the tables again: `scripts/play.sh subscription.yml -e do=rebuild -e even_if_usable=yes`.

## Layer 3 - Prevent

- Keep a copy of the backups in a second region
- Measure a restore with the real database size
- Alert when the last backup is older than 26 hours

## In short

> I erased all three servers while a client was writing. The service was back after 51 seconds and 36 seconds of writes were lost, inside my one-minute goal. The database was only 23 MB, so I would measure again before I promise a time for production.
