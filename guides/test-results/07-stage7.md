# Late readings and pipeline

Raw output of the real runs. Addresses and account numbers are replaced by words in brackets.

## pipeline

````text
CHECK V12__aggregate_check.sql
  files  ok
  lint   ok
           database: 1151330 readings, 4799 hourly totals whose readings are deleted
           migration: applied, 1 tries, 2.6 s with the starts of Flyway
           device writes: longest 10 ms, normally up to 13 ms, 127 done
           dashboard reads: longest 18 ms, normally up to 19 ms, 117 done
  load   ok
RESULT V12__aggregate_check.sql: ACCEPTED
as expected
CHECK V14__late_readings.sql
  files  ok
  lint   ok
           database: 1151330 readings, 4799 hourly totals whose readings are deleted
           migration: applied, 1 tries, 2.2 s with the starts of Flyway
           device writes: longest 10 ms, normally up to 16 ms, 120 done
           dashboard reads: longest 15 ms, normally up to 20 ms, 111 done
  load   ok
RESULT V14__late_readings.sql: ACCEPTED
as expected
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
as expected
CHECK ok_new_column.sql
  files  ok
  lint   ok
           database: 1151330 readings, 4799 hourly totals whose readings are deleted
           migration: applied, 3 tries, 8.0 s with the starts of Flyway
           device writes: longest 504 ms, normally up to 12 ms, 201 done
           dashboard reads: longest 516 ms, normally up to 18 ms, 183 done
  load   ok
RESULT ok_new_column.sql: ACCEPTED
as expected
CHECK rebuild_totals.sql
  files  ok
  lint   REFUSED
           - ban-drop-view dropping a view may break existing clients
           - ban-drop-view dropping a view may break existing clients
           database: 1151290 readings, 4799 hourly totals whose readings are deleted
           migration: applied, 3 tries, 7.9 s with the starts of Flyway
           device writes: longest 498 ms, normally up to 11 ms, 202 done
           dashboard reads: longest 486 ms, normally up to 21 ms, 169 done
  load   REFUSED
           - 4799 of 4799 old hourly totals are lost
RESULT rebuild_totals.sql: REFUSED
as expected
CHECK wider_power_column.sql
  files  ok
  lint   REFUSED
           - changing-column-type changing a column type rewrites the table under an `access exclusive` lock
           database: 1151290 readings, 4799 hourly totals whose readings are deleted
           migration: failed, 1 tries, 2.6 s with the starts of Flyway
           device writes: longest 30 ms, normally up to 11 ms, 125 done
           dashboard reads: longest 25 ms, normally up to 23 ms, 114 done
  load   REFUSED
           - the migration failed: operation not supported on hypertables with compressed chunks
RESULT wider_power_column.sql: REFUSED
as expected
PIPELINE TEST: PASS, 6 of 6 as expected
````

## recompress

````text
all in time: loaded, compressed                  64 MB     2.3 s
two sites 14 days late: loaded, compressed       34 MB     1.7 s
late readings stored                             85 MB     1.3 s
compression policy                               81 MB     0.2 s
vacuum                                           64 MB     0.0 s
full recompression of 14 chunks                  64 MB     0.4 s
````

## retention

````text
totals older than 90 days, readings deleted: 4799
after a refresh from now() - interval '80 days'  : 4799
after a refresh from NULL                        : 0
````

## simulation

````text
offline  sent twice | BEFORE: hours wrong  energy shown | REPAIRED hours wrong | AFTER hours wrong  energy shown | failed jobs
   1 days         0% |                   0          0.0% |                    0 |                 0          0.0% | 0
   2 days        10% |                   0          0.0% |                    0 |                 0          0.0% | 0
   3 days         5% |                  10          0.0% |                    0 |                 0          0.0% | 0
   4 days         0% |                 250        -4.83% |                    0 |                 0          0.0% | 0
   5 days         0% |                 490        -9.85% |                    0 |                 0          0.0% | 0
   5 days        10% |                 490        -9.85% |                    0 |                 0          0.0% | 0
   5 days        50% |                 490        -9.85% |                    0 |                 0          0.0% | 0
   7 days         5% |                 970       -19.98% |                    0 |                 0          0.0% | 0
   8 days        10% |                1210       -24.88% |                    0 |                 0          0.0% | 0
  10 days         5% |                1690       -35.08% |                    0 |                 0          0.0% | 0
  12 days        20% |                2170       -44.69% |                    0 |                 0          0.0% | 0
  14 days        10% |                2650       -54.42% |                    0 |                 0          0.0% | 0
RESULT: PASS. 10 of 12 runs were wrong before the fix, 0 after it
````
