# Replication from RDS

**Estimated time:** 20 minutes

**What you will learn:**
- What a publication, a subscription and a slot are
- Why the order of schema changes matters

**Prerequisites:**
- Build 05 is done

---

## The idea

RDS **publishes** three tables. The cluster **subscribes** to them. The **replication slot** on RDS is a bookmark: RDS keeps
all changes after the bookmark until the subscriber has read them.

Two dangers follow. If the subscriber stops, RDS keeps more and more WAL. And logical replication does not copy schema
changes, so a new column must be added on both sides: **subscriber first, publisher second**.

---

## Step 1: Set up both sides

It creates the tables on RDS, the publication, the slot and the subscription.

On your **Mac**, in the project folder:

```bash
scripts/play.sh rds.yml
```

---

## Step 2: Compare both sides

It prints the name, the number of rows and a fingerprint of each table, once for RDS and once for the cluster.

On your **Mac**, in the project folder:

```bash
scripts/play.sh rds.yml --tags compare
```

Expected output (yours will differ):

```text
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|858c54231420f81998793b31dcfec01d",
        "sites|10|83a9ca5ad28676dfaeaaf8634a70ae74"
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|858c54231420f81998793b31dcfec01d",
        "sites|10|83a9ca5ad28676dfaeaaf8634a70ae74"
```

The same line must appear twice, once for each side.

---

## Step 3: Look at the slot and the subscription

Do this whenever you are unsure whether replication is healthy.

On your **Mac**, in the project folder:

```bash
scripts/play.sh replication-status.yml
```

Expected output (yours will differ):

```text
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status | wal_kept | not_confirmed ",
        "---------------+--------+------------+----------+---------------",
        " app_reference | t      | reserved   | 56 bytes | 0 bytes"
    ]
}
ok: [pg3] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running |        latest_end_time        | apply_error_count ",
        "---------------+------------+---------+-------------------------------+-------------------",
        " app_reference | t          | t       | 2026-12-27 02:58:10.035991+00 |                 0",
        "",
        "2026-12-27 02:47:35.031 UTC [11601] ERROR:  could not start WAL streaming: ERROR:  replication slot \"app_reference\" is active for PID 19366",
        "2026-12-27 02:47:35.034 UTC [2197] LOG:  background worker \"logical replication worker\" (PID 11601) exited with exit code 1",
        "2026-12-27 02:47:39.944 UTC [11654] LOG:  logical replication apply worker for subscription \"app_reference\" has started",
        "2026-12-27 02:56:34.539 UTC [2913] LOG:  logical replication apply worker for subscription \"app_reference\" has started"
    ]
}
```

Read `active` and `wal_kept` on RDS, and `running` on the cluster.

---

## Check

- [ ] Both sides show the same fingerprints
- [ ] The slot is active and the subscription is running
