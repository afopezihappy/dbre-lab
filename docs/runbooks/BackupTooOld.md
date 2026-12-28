# BackupTooOld

**What it means:** No backup finished in 26 hours.

**Impact:** A restore takes longer, because more WAL must be replayed.

## Look

1. On **the primary, as ec2-user**:

```
sudo journalctl -u pg-backup -n 30 --no-pager
```

   Did it run, and on the primary?

## Fix

`sudo systemctl start pg-backup`
