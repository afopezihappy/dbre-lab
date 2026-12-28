# Schema and Data

**Estimated time:** 20 minutes

**What you will learn:**
- How Flyway applies schema files
- What chunks, compression and retention do

**Prerequisites:**
- Build 04 is done
- Docker is running on your Mac

---

## The idea

The schema is a list of numbered files in `sql/migrations`. **Flyway** remembers which ones it already applied and runs
only the new ones. A released file is never edited. To change something, add a new file.

---

## Step 1: Apply the schema

It creates the tables, the roles and all TimescaleDB policies.

On your **Mac**, in the project folder:

```bash
scripts/play.sh schema.yml
```

---

## Step 2: Fill in 21 days of readings

100 invented devices with real solar power curves. Some readings are late, missing or sent twice.

On your **Mac**, in the project folder:

```bash
scripts/play.sh simulator.yml -e "run='backfill --days 21'"
```

Expected output (yours will differ):

```text
sent 3086982 readings in 79 s, 38962 a second
```

---

## Step 3: Check every reading

It works out what should be there and compares.

On your **Mac**, in the project folder:

```bash
scripts/play.sh simulator.yml -e run=verify
```

Expected output (yours will differ):

```text
2026-12-04 00:00 to 2026-12-25 00:00: missing=0 duplicate=0 devices that differ=0
expected 3019770 readings. RESULT: PASS
```

More were sent than stored, because the duplicates were dropped by the key (device, time).

---

## Step 4: Connect to the primary

The member list in Build 03 shows which server it is.

On your **Mac**:

```bash
aws ssm start-session --profile [PROFILE] --region us-east-1 --target [INSTANCE_ID]
```

---

## Step 5: Become postgres

This user owns the database.

On the **primary**, as **ssm-user**:

```bash
sudo su - postgres
```

---

## Step 6: Open the database

`-d` is the database name.

On the **primary**, as **postgres**:

```bash
psql -d telemetry
```

---

## Step 7: Look at the chunks

TimescaleDB splits the table into one chunk per day and compresses chunks older than 7 days.

On the **primary**, in **psql**:

```sql
SELECT count(*) AS chunks, count(*) FILTER (WHERE is_compressed) AS compressed FROM timescaledb_information.chunks WHERE hypertable_name = 'readings';
```

Expected output (yours will differ):

```text
 chunks | compressed 
--------+------------
     24 |         15
```

Compressed days were 18.2 times smaller in our measurement.

---

## Step 8: Leave psql

`\q` quits.

On the **primary**, in **psql**:

```bash
\q
```

---

## Step 9: Become ssm-user again

Leave the postgres user.

On the **primary**, as **postgres**:

```bash
exit
```

---

## Step 10: Leave the server

Close the session.

On the **primary**, as **ssm-user**:

```bash
exit
```

---

## Check

- [ ] `verify` says `RESULT: PASS`
- [ ] Some chunks are compressed
