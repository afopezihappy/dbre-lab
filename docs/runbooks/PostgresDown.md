# PostgresDown

**What it means:** The exporter cannot reach PostgreSQL.

**Impact:** On the primary a failover follows. For RDS, see its events in the AWS console.

## Look

1. On **any database server, as ec2-user**:

```
sudo /usr/local/bin/pctl list
```

   State of that member.

2. On **the server in the alert, as ec2-user**:

```
sudo journalctl -u patroni -n 50 --no-pager
```

   Why did it stop?

## Fix

Let Patroni restart it. Do not start PostgreSQL by hand.

## So it does not come back

Watch disk space and memory.
