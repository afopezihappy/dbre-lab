# TotalsWrong

**What it means:** Hourly totals differ from the raw readings for more than 2 hours.

**Impact:** Dashboards and reports show too little energy. The raw readings are right, nothing is lost.

## Look

1. On **the server in the alert, as postgres, in psql**:

```
SELECT * FROM monitor.aggregate_gap() WHERE hours_wrong > 0 ORDER BY hours_wrong DESC LIMIT 20;
```

   Which devices? One whole site means it was offline and came back.

2. On **the server in the alert, as postgres, in psql**:

```
SELECT job_id, hypertable_name, config ->> 'start_offset' AS looks_back, config ->> 'end_offset' AS up_to FROM timescaledb_information.jobs WHERE proc_name LIKE '%refresh%';
```

   Do the policies reach back far enough?

## Fix

`CALL refresh_continuous_aggregate('telemetry.readings_5m', now() - interval '80 days', now() - interval '1 hour');`, then the same for `readings_1h`. **Never start further back than the raw readings go:** the totals before that would be deleted.

## So it does not come back

Policies that look back as far as the raw readings are kept, less a margin.
