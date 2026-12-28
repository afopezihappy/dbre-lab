# WriteErrorBudgetBurn

**What it means:** Writes fail so often that a month's error budget would be gone in 2 days.

**Impact:** Users notice.

## Look

1. On **any database server, as ec2-user**:

```
sudo /usr/local/bin/pctl list
```

   Failover or missing primary?

2. On **ops1, as ec2-user**:

```
sudo journalctl -u lab-canary -n 20 --no-pager
```

   The error that clients see.

## Fix

Follow the alert that names the cause.

## So it does not come back

Stop risky changes while the budget is low.
