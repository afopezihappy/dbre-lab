# Ticket 2 - Can We Release This Migration?

| | |
|---|---|
| **Time** | 20 minutes |
| **You practice** | Reviewing a schema change for locks and data loss |
| **Before** | Build 08, Docker is running |

## The ticket

> "The dashboard query is slow. I wrote this index. Can you release it today? The linter found no problem."

The file is `pipeline/examples/index_on_readings.sql`.

## Exercise 1: Read it first

On your **Mac**, in the project folder:

```bash
cat pipeline/examples/index_on_readings.sql
```

Before you go on, answer: who has to wait while this index is built?

## Exercise 2: Let the pipeline decide

On your **Mac**, in the project folder:

```bash
python3 pipeline/check.py pipeline/examples/index_on_readings.sql
```

Expected output (yours will differ):

```text
CHECK index_on_readings.sql
  files  ok
  lint   REFUSED
           - an index on a hypertable stops all writes. Add WITH (timescaledb.transaction_per_chunk)
           database: 1151290 readings, 4799 hourly totals whose readings are deleted
           migration: applied, 1 tries, 2.7 s with the starts of Flyway
           device writes: longest 182 ms, normally up to 10 ms, 125 done
           dashboard reads: longest 25 ms, normally up to 24 ms, 116 done
  load   ok
RESULT index_on_readings.sql: REFUSED
```

Our own rule refuses it, not the lint tool. The load test measures only a short wait, because the test table is small. On a
large table all writes would wait.

## Exercise 3: Write the answer

Tell the developer what is wrong, why it matters and what to do instead. The refusal message contains the solution.

## Exercise 4: The second file

Do the same with `pipeline/examples/wider_power_column.sql`. This time predict the result before you run it.
