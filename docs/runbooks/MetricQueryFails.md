# MetricQueryFails

**What it means:** A metric query on this server fails again and again.

**Impact:** Its metric is missing, so every alert that needs it stays silent.

## Look

1. On **the server in the alert, as ec2-user**:

```
sudo journalctl -u postgres_exporter --since -20min | grep ERROR
```

   The error names the query (namespace) and the reason, often a missing right.

## Fix

Give the right with a new migration, or correct the query in `ansible/templates/queries.yml.j2`.

## So it does not come back

`tests/permissions.sql` tries the rights of the user `monitor`.
