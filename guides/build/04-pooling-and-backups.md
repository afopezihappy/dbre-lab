# Pooling and Backups

**Estimated time:** 20 minutes

**What you will learn:**
- What a connection pooler does
- Where the backups are taken and where they go

**Prerequisites:**
- Build 03 is done

---

## The idea

**PgBouncer** is a doorman: many clients wait at the door, and a few connections do the work inside.

**pgBackRest** copies the database files to S3, and the primary sends every finished WAL file there too. With both you can go
back to any moment.

---

## Step 1: Install PgBouncer

It listens on port 6432 on each database server.

On your **Mac**, in the project folder:

```bash
scripts/play.sh pgbouncer.yml
```

---

## Step 2: Test it

The primary must accept clients that want to write. Replicas must refuse them.

On your **Mac**, in the project folder:

```bash
scripts/play.sh pooler-primary-test.yml
```

Expected output (yours will differ):

```text
    "msg": "PASS: accepts standby, refuses read-write"
    "msg": "PASS: accepts standby, refuses read-write"
    "msg": "PASS: accepts read-write, refuses standby"
```

Run this after every failover too. Our first version passed every database check while no application could connect.

---

## Step 3: Install the backups

It creates the settings, the timer and the WAL archiving.

On your **Mac**, in the project folder:

```bash
scripts/play.sh backup.yml
```

---

## Step 4: Go to the Ansible folder

The next command needs it.

On your **Mac**, in the project folder:

```bash
cd ansible
```

---

## Step 5: Take the first full backup

It runs on all three servers, but only the primary goes on. The others say that there is nothing to do.

On your **Mac**, in the `ansible` folder:

```bash
ansible db -b -m command -a "sudo -u postgres /usr/local/bin/pg-backup full"
```

---

## Step 6: Look at the backups

`info` lists every backup and the range of WAL files.

On your **Mac**, in the `ansible` folder:

```bash
ansible pg1 -b -m command -a "sudo -u postgres pgbackrest --stanza=dbre-lab info"
```

Expected output (yours will differ):

```text
stanza: dbre-lab
    status: ok
    cipher: none

    db (current)
        wal archive min/max (16): 0000000E00000000000000A3/000000140000000500000009

        full backup: 20261225-233724F
            timestamp start/stop: 2026-12-25 23:37:24+00 / 2026-12-25 23:37:30+00
            wal start/stop: 0000000E00000000000000A3 / 0000000E00000000000000A3
            database size: 256.6MB, database backup size: 256.6MB
            repo1: backup size: 33.3MB

        incr backup: 20261225-233724F_20261226-020008I
            timestamp start/stop: 2026-12-26 02:00:08+00 / 2026-12-26 02:00:10+00
            wal start/stop: 0000000E00000000000000E4 / 0000000E00000000000000E4
            database size: 256.8MB, database backup size: 9.9MB
            repo1: backup size: 122.5KB
            backup reference total: 1 full

        full backup: 20261227-020002F
            timestamp start/stop: 2026-12-27 02:00:02+00 / 2026-12-27 02:00:10+00
            wal start/stop: 0000001100000004000000E2 / 0000001100000004000000E3
            database size: 403.4MB, database backup size: 403.4MB
            repo1: backup size: 40.6MB
```

`status: ok` is the line that matters.

---

## Check

- [ ] The PgBouncer test says PASS three times
- [ ] `pgbackrest info` says `status: ok`
