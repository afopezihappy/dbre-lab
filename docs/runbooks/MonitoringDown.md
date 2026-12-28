# MonitoringDown

**What it means:** CloudWatch got no sign of life from Prometheus for 3 minutes.

**Impact:** All other alerts are blind.

## Look

1. On **mon1, as ec2-user**:

```
sudo systemctl status prometheus alertmanager grafana-server
```

   Which one is down? Full disk?

## Fix

`sudo systemctl start prometheus`

## So it does not come back

This alarm runs outside mon1 on purpose. Its CloudWatch name is dbre-lab-monitoring-down.
