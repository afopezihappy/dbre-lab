# SlotLost

**What it means:** The source threw away changes that the subscriber still needed.

**Impact:** The copy no longer gets anything and cannot catch up.

## Look

1. On **Mac, project folder**:

```
scripts/play.sh replication-status.yml
```

   `lost` in the slot line.

## Fix

`scripts/play.sh subscription.yml -e do=rebuild`, then `scripts/play.sh rds.yml --tags compare`.

## So it does not come back

React to SlotKeepsWal. The error counter does not show this (P14).
