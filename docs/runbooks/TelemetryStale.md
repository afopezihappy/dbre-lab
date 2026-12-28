# TelemetryStale

**What it means:** The newest reading is more than a minute old.

**Impact:** Dashboards show old data.

## Look

1. On **ops1, as ec2-user**:

```
sudo journalctl -u simulator-live -n 20 --no-pager
```

   Feed stopped, or refused by the database?

## Fix

`sudo systemctl start simulator-live`. After a restart of ops1 run `monitoring.yml` again.
