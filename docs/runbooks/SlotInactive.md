# SlotInactive

**What it means:** A replication slot has no reader.

**Impact:** Changes pile up on the source.

## Look

1. On **Mac, project folder**:

```
scripts/play.sh replication-status.yml
```

   Which side is down?

## Fix

Bring the reader back. If it is gone for good, drop its slot.

## So it does not come back

Delete the slot when you remove a subscriber.
