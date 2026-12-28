# TimescaleJobFailed

**What it means:** A background job failed its last run.

**Impact:** Aggregates get old, or old data is not compressed or deleted.

## Look

1. On **the primary, as postgres, in psql in telemetry**:

```
SELECT job_id, proc_name, err_message, finish_time FROM timescaledb_information.job_history WHERE NOT succeeded ORDER BY finish_time DESC LIMIT 5;
```

   The error text.

## Fix

Fix the cause, then `CALL run_job(<job_id>);`
