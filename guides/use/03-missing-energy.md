# Ticket 3 - Energy Is Missing

| | |
|---|---|
| **Time** | 25 minutes |
| **You practice** | The main story of this project: find and repair wrong totals |
| **Before** | The concept page "How Late Readings Break the Totals", Docker is running with the image `dbre-lab/patroni-timescaledb:16` |

## The ticket

> "Site 3 was offline for 8 days and is back since this morning. All its readings arrived, but the dashboard shows far less
> energy than the site's own meter. No job failed."

You work on a local copy. Nothing here touches AWS.

## Step 1: Open the database

On your **Mac**:

```bash
docker exec -it lesson-practice psql -d telemetry
```

If the container does not exist, create it first. On your **Mac**, in the project folder:

```bash
python3 simulation/lesson/setup.py practice
```

## Step 2: Let the site send its readings

In **psql**:

```sql
INSERT INTO telemetry.readings SELECT * FROM not_sent ON CONFLICT DO NOTHING;
```

`ON CONFLICT DO NOTHING` skips a reading that is already there.

## Step 3: Find the refresh jobs

In **psql**:

```sql
SELECT job_id, hypertable_name, config ->> 'start_offset' AS looks_back FROM timescaledb_information.jobs WHERE proc_name = 'policy_refresh_continuous_aggregate' ORDER BY job_id;
```

Expected output (yours will differ):

```text
 job_id | hypertable_name | looks_back
--------+-----------------+------------
   1003 | readings_5m     | 3 days
   1004 | readings_1h     | 3 days
```

## Step 4: Run them

First the 5 minute totals, because the hourly totals read them. In **psql**:

```sql
CALL run_job(1003);
```

```sql
CALL run_job(1004);
```

Both finish without an error.

## Step 5: Ask the right question

Do the totals match the raw readings? In **psql**:

```sql
SELECT device_id, hours_wrong, round(raw_kwh, 1) AS made, round(shown_kwh, 1) AS shown FROM monitor.aggregate_gap() WHERE hours_wrong > 0 ORDER BY device_id;
```

Ten devices have wrong hours. This is the missing energy.

## Step 6: Repair it for good

Now it is your turn. The goal:

- The totals match the raw readings.
- The next late site is repaired without you.
- No total older than 90 days is lost. Count them **before** you change anything:

```sql
SELECT count(*) FROM telemetry.readings_1h WHERE bucket < now() - interval '90 days';
```

A hint if you need it: `add_continuous_aggregate_policy` accepts a second policy, if its window does not overlap the first.
The solution is in `sql/migrations/V14__late_readings.sql`.

Jobs do not start by themselves in this copy. After you add the policies, list the jobs again as in step 3, and run the two
new ones, the 5 minute totals first.

## Step 7: Let a script judge

Leave psql:

```sql
\q
```

On your **Mac**, in the project folder:

```bash
simulation/lesson/validate.sh
```

Every line must say `PASS`.
