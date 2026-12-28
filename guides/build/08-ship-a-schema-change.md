# Ship a Schema Change

**Estimated time:** 15 minutes

**What you will learn:**
- Why a lint tool alone is not enough
- What a safe release looks like
- What drift is

**Prerequisites:**
- Build 05 is done
- Docker is running on your Mac, with the image `dbre-lab/patroni-timescaledb:16`. `make up` in the project folder builds it

---

## The idea

A schema change can be correct and still stop production, because it waits for a lock and everybody else waits behind it.

So each change is **tried first** on a throwaway database, while devices write and a dashboard reads. Only then does it go to
the cluster. Afterwards we compare the server with the files.

---

## Step 1: Try a bad change

This file does the obvious: it rebuilds the totals with a longer window.

On your **Mac**, in the project folder:

```bash
python3 pipeline/check.py pipeline/examples/rebuild_totals.sql
```

Expected output (yours will differ):

```text
CHECK rebuild_totals.sql
  files  ok
  lint   REFUSED
           - ban-drop-view dropping a view may break existing clients
...
  load   REFUSED
           - 4799 of 4799 old hourly totals are lost
RESULT rebuild_totals.sql: REFUSED
```

The refusal is the right answer. The raw readings of those hours are gone, so nobody could rebuild them.

---

## Step 2: Try a good change

A new column that may be empty.

On your **Mac**, in the project folder:

```bash
python3 pipeline/check.py pipeline/examples/ok_new_column.sql
```

The last line says `ACCEPTED`.

---

## Step 3: Know the release command

It checks the file, applies it and compares the server with the files. It stops at the first problem.

On your **Mac**, in the project folder:

```bash
scripts/release.sh sql/migrations/V[NUMBER]__[NAME].sql
```

Use it only when you have written a new migration.

---

## Step 4: Look for drift

Drift means that somebody changed the server by hand.

On your **Mac**, in the project folder:

```bash
scripts/play.sh drift.yml
```

The result must say `NO DRIFT`. In our test Flyway's own check said everything was fine, while this one found two changes made by hand.

---

## Check

- [ ] The bad change was refused
- [ ] The drift check says `NO DRIFT`
