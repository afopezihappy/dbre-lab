# PgBouncerDown

**What it means:** The pooler does not answer on one server.

**Impact:** On the primary: applications cannot connect, although PostgreSQL is fine.

## Look

1. On **the server in the alert, as ec2-user**:

```
sudo journalctl -u pgbouncer -n 50 --no-pager
```

   Settings error, certificate, or stopped by hand?

## Fix

`sudo systemctl start pgbouncer`

## So it does not come back

Run `pooler-primary-test.yml` after every change and failover.
