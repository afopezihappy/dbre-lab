# SubscriptionDown

**What it means:** The subscription is off or keeps failing.

**Impact:** Reference data on the cluster gets old. Telemetry goes on.

## Look

1. On **Mac, project folder**:

```
scripts/play.sh replication-status.yml
```

   `missing replicated column` means a migration ran in the wrong order.

## Fix

Disabled: `scripts/play.sh subscription.yml -e do=enable`. Missing column: run `schema.yml`.

## So it does not come back

Subscriber first, publisher second.
