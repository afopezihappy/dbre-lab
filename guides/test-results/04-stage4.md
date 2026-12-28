# Schema, storage and indexes

Raw output of the real runs. Addresses and account numbers are replaced by words in brackets.

## crm import

````text
PLAY [Run a SQL file] **********************************************************

TASK [Ask each server if it is a replica] **************************************
ok: [pg1]
ok: [pg3]
ok: [pg2]

TASK [Run sql/measure/crm-import.sql] ******************************************
skipping: [pg2]
skipping: [pg3]
ok: [pg1]

TASK [Output] ******************************************************************
skipping: [pg2]
skipping: [pg3]
ok: [pg1] => {
    "msg": [
        "First load",
        " added | changed | unchanged | rejected ",
        "-------+---------+-----------+----------",
        "     2 |       0 |         0 |        3",
        "",
        "Same file again: nothing may be added or changed",
        " added | changed | unchanged | rejected ",
        "-------+---------+-----------+----------",
        "     0 |       0 |         2 |        3",
        "",
        "Newer file with one change",
        " added | changed | unchanged | rejected ",
        "-------+---------+-----------+----------",
        "     0 |       1 |         1 |        3",
        "",
        " crm_id |            name             | site_id |       updated_at       ",
        "--------+-----------------------------+---------+------------------------",
        " C-001  | Sample Customer One Moved   |       4 | 2026-12-20 10:00:00+00",
        " C-002  | Sample Customer Two Renamed |       2 | 2026-12-05 10:00:00+00",
        "",
        " line |                         raw                         |    reason    ",
        "------+-----------------------------------------------------+--------------",
        "    4 | C-003,Sample Customer Three,77,2026-12-01T10:00:00Z | unknown site",
        "    5 | C-004,3,2026-12-01T10:00:00Z                        | no name",
        "    6 | C-005,Sample Customer Five,3,yesterday-ish          | bad date",
        "exit code 0"
    ]
}

PLAY RECAP *********************************************************************
pg1                        : ok=3    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg3                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
````

## extension upgrade

````text
start
  primary: 2.32.2 | rows: 5000
  replica: 2.32.2 | rows: 5000
WRONG ORDER: new package on the primary only, then update the extension
  ALTER EXTENSION
  primary: 2.32.3 | rows: 5000
  replica: ERROR:  could not access file "$libdir/timescaledb-2.32.3": No such file or directory | rows: ERROR:  could not access file "$libdir/timescaledb-2.32.3": No such file or directory
FIX: new package on the replica, no restart
  primary: 2.32.3 | rows: 5000
  replica: 2.32.3 | rows: 5000
````

## jsonb indexes

````text
PLAY [Run a SQL file] **********************************************************

TASK [Ask each server if it is a replica] **************************************
ok: [pg1]
ok: [pg3]
ok: [pg2]

TASK [Run sql/measure/jsonb-indexes.sql] ***************************************
skipping: [pg2]
skipping: [pg3]
ok: [pg1]

TASK [Output] ******************************************************************
skipping: [pg2]
skipping: [pg3]
ok: [pg1] => {
    "msg": [
        "NOTICE:  index \"i\" does not exist, skipping",
        " rows_searched | table_size ",
        "---------------+------------",
        "       1006320 | 178 MB",
        "",
        "           choice            | find_ms | rows_found | index_size | add_100k_rows_ms ",
        "-----------------------------+---------+------------+------------+------------------",
        " no index                    |   172.8 |        799 | -          |               90",
        " GIN, default                |     1.0 |        799 | 4624 kB    |              529",
        " GIN, jsonb_path_ops         |     1.1 |        799 | 2488 kB    |              304",
        " partial B-tree, faults only |     0.7 |        799 | 136 kB     |              131",
        "",
        "NOTICE:  drop cascades to 4 other objects",
        "DETAIL:  drop cascades to table jsonb_test.r",
        "drop cascades to table jsonb_test.new",
        "drop cascades to table jsonb_test.result",
        "drop cascades to function jsonb_test.measure(integer,text,text,text)",
        "exit code 0"
    ]
}

PLAY RECAP *********************************************************************
pg1                        : ok=3    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg3                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
````

## late and overlap

````text
PLAY [Run a SQL file] **********************************************************

TASK [Ask each server if it is a replica] **************************************
ok: [pg3]
ok: [pg2]
ok: [pg1]

TASK [Run sql/measure/late-and-overlap.sql] ************************************
skipping: [pg1]
skipping: [pg2]
ok: [pg3]

TASK [Output] ******************************************************************
skipping: [pg1]
skipping: [pg2]
ok: [pg3] => {
    "msg": [
        "1. That day is compressed",
        " is_compressed ",
        "---------------",
        " t",
        "",
        "2. Same reading again: must store 0",
        " stored ",
        "--------",
        "      0",
        "",
        "3. Late reading, one second off: must store 1",
        " stored ",
        "--------",
        "      1",
        "",
        "4. Overlapping outage for one device: must be refused",
        "NOTICE:  PASS: overlap refused",
        "exit code 0"
    ]
}

PLAY RECAP *********************************************************************
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg3                        : ok=3    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## permissions

````text
PLAY [Run a SQL file] **********************************************************

TASK [Ask each server if it is a replica] **************************************
ok: [pg1]
ok: [pg3]
ok: [pg2]

TASK [Run tests/permissions.sql] ***********************************************
skipping: [pg2]
skipping: [pg3]
ok: [pg1]

TASK [Output] ******************************************************************
skipping: [pg2]
skipping: [pg3]
ok: [pg1] => {
    "msg": [
        "     role     |       action        | expected |   got   | result ",
        "--------------+---------------------+----------+---------+--------",
        " simulator    | insert a reading    | allowed  | allowed | PASS",
        " simulator    | read devices        | allowed  | allowed | PASS",
        " simulator    | change a reading    | refused  | refused | PASS",
        " simulator    | delete readings     | refused  | refused | PASS",
        " simulator    | add a device        | refused  | refused | PASS",
        " simulator    | create a table      | refused  | refused | PASS",
        " dashboard_ro | read hourly totals  | allowed  | allowed | PASS",
        " dashboard_ro | read readings       | allowed  | allowed | PASS",
        " dashboard_ro | insert a reading    | refused  | refused | PASS",
        " dashboard_ro | see password hashes | refused  | refused | PASS",
        " monitor      | see all sessions    | allowed  | allowed | PASS",
        " monitor      | read readings       | refused  | refused | PASS",
        " migrator     | add a column        | allowed  | allowed | PASS",
        " migrator     | create a role       | refused  | refused | PASS",
        " migrator     | read a server file  | refused  | refused | PASS",
        "exit code 0"
    ]
}

PLAY RECAP *********************************************************************
pg1                        : ok=3    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg3                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
````

## slow queries

````text
PLAY [Run a SQL file] **********************************************************

TASK [Ask each server if it is a replica] **************************************
ok: [pg3]
ok: [pg2]
ok: [pg1]

TASK [Run sql/measure/slow-queries.sql] ****************************************
skipping: [pg1]
skipping: [pg2]
ok: [pg3]

TASK [Output] ******************************************************************
skipping: [pg1]
skipping: [pg2]
ok: [pg3] => {
    "msg": [
        " counting_from_zero ",
        "--------------------",
        " t",
        "",
        " calls | avg_ms | total_ms | pct |                                           query                                            ",
        "-------+--------+----------+-----+--------------------------------------------------------------------------------------------",
        "     5 | 1113.3 |     5567 |  99 | SELECT time_bucket($1, r.ts) AS hour, d.site_id, sum(r.ac_power_w) FROM telemetry.readings",
        "     1 |   33.8 |       34 |   1 | SELECT time_bucket($1, h.bucket) AS day, sum(h.samples) FROM telemetry.readings_1h h GROUP",
        "     1 |    0.2 |        0 |   0 | SELECT pg_stat_statements_reset() IS NOT NULL AS counting_from_zero",
        "     1 |    0.0 |        0 |   0 | SELECT count(*) FROM app.devices",
        "exit code 0"
    ]
}

PLAY RECAP *********************************************************************
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg3                        : ok=3    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## storage

````text
PLAY [Run a SQL file] **********************************************************

TASK [Ask each server if it is a replica] **************************************
ok: [pg1]
ok: [pg3]
ok: [pg2]

TASK [Run sql/measure/storage.sql] *********************************************
skipping: [pg2]
skipping: [pg3]
ok: [pg1]

TASK [Output] ******************************************************************
skipping: [pg2]
skipping: [pg3]
ok: [pg1] => {
    "msg": [
        "== 1. Before",
        "  rows   | days |  size  | bytes_per_row ",
        "---------+------+--------+---------------",
        " 3019770 |   21 | 381 MB |           132",
        "",
        " panel_ms | one_device_old_day_ms ",
        "----------+-----------------------",
        "    613.9 |                   0.5",
        "",
        "== 2. Compress days older than 7",
        " days_compressed | before | after | times_smaller ",
        "-----------------+--------+-------+---------------",
        "              14 | 254 MB | 14 MB |          18.2",
        "",
        " total_size_now ",
        "----------------",
        " 141 MB",
        "",
        " panel_ms | one_device_old_day_ms ",
        "----------+-----------------------",
        "    586.0 |                   0.5",
        "",
        "== 3. Fill the aggregates",
        " panel_from_hourly_ms | size_5m | size_1h ",
        "----------------------+---------+---------",
        "                 14.4 | 74 MB   | 5528 kB",
        "",
        "== 4. Same answer from both? Must be 0 rows different",
        " different ",
        "-----------",
        "         0",
        "",
        "== 5. Plan of the slow panel, then of the fast one",
        "                                                   QUERY PLAN                                                    ",
        "-----------------------------------------------------------------------------------------------------------------",
        " Finalize HashAggregate (actual rows=3360 loops=1)",
        "   Group Key: (time_bucket('01:00:00'::interval, r.ts)), d.site_id",
        "   Batches: 1  Memory Usage: 3601kB",
        "   Buffers: shared hit=16085",
        "   ->  Gather (actual rows=3688 loops=1)",
        "         Workers Planned: 2",
        "         Workers Launched: 2",
        "         Buffers: shared hit=16085",
        "         ->  Partial HashAggregate (actual rows=1229 loops=3)",
        "               Group Key: time_bucket('01:00:00'::interval, r.ts), d.site_id",
        "               Batches: 1  Memory Usage: 3217kB",
        "               Buffers: shared hit=16085",
        "               Worker 0:  Batches: 1  Memory Usage: 3217kB",
        "               Worker 1:  Batches: 1  Memory Usage: 3217kB",
        "               ->  Hash Join (actual rows=670977 loops=3)",
        "                     Hash Cond: (r.device_id = d.device_id)",
        "                     Buffers: shared hit=16085",
        "                     ->  Parallel Append (actual rows=670977 loops=3)",
        "                           Buffers: shared hit=16076",
        "                           ->  Custom Scan (ColumnarScan) on _hyper_1_10_chunk r_3 (actual rows=143950 loops=1)",
        "                                 Buffers: shared hit=521",
        "                                 ->  Parallel Seq Scan on _hyper_1_10_chunk_compressed (actual rows=200 loops=1)",
        "                                       Buffers: shared hit=15",
        "                           ->  Custom Scan (ColumnarScan) on _hyper_1_11_chunk r_4 (actual rows=143780 loops=1)",
        "                                 Buffers: shared hit=530",
        "                                 ->  Parallel Seq Scan on _hyper_1_11_chunk_compressed (actual rows=200 loops=1)",
        "                                       Buffers: shared hit=15",
        "                           ->  Custom Scan (ColumnarScan) on _hyper_1_9_chunk r_2 (actual rows=143770 loops=1)",
        "                                 Buffers: shared hit=512",
        "                                 ->  Parallel Seq Scan on _hyper_1_9_chunk_compressed (actual rows=200 loops=1)",
        "                                       Buffers: shared hit=15",
        "                           ->  Custom Scan (ColumnarScan) on _hyper_1_8_chunk r_1 (actual rows=143590 loops=1)",
        "                                 Buffers: shared hit=513",
        "                                 ->  Parallel Seq Scan on _hyper_1_8_chunk_compressed (actual rows=200 loops=1)",
        "                                       Buffers: shared hit=16",
        "                           ->  Custom Scan (ColumnarScan) on _hyper_1_13_chunk r_6 (actual rows=143780 loops=1)",
        "                                 Buffers: shared hit=529",
        "                                 ->  Parallel Seq Scan on _hyper_1_13_chunk_compressed (actual rows=200 loops=1)",
        "                                       Buffers: shared hit=14",
        "                           ->  Custom Scan (ColumnarScan) on _hyper_1_14_chunk r_7 (actual rows=143870 loops=1)",
        "                                 Buffers: shared hit=524",
        "                                 ->  Parallel Seq Scan on _hyper_1_14_chunk_compressed (actual rows=200 loops=1)",
        "                                       Buffers: shared hit=15",
        "                           ->  Custom Scan (ColumnarScan) on _hyper_1_12_chunk r_5 (actual rows=143870 loops=1)",
        "                                 Buffers: shared hit=520",
        "                                 ->  Parallel Seq Scan on _hyper_1_12_chunk_compressed (actual rows=200 loops=1)",
        "                                       Buffers: shared hit=14",
        "                           ->  Parallel Seq Scan on _hyper_1_15_chunk r_8 (actual rows=143960 loops=1)",
        "                                 Buffers: shared hit=1778",
        "                           ->  Parallel Seq Scan on _hyper_1_16_chunk r_9 (actual rows=143950 loops=1)",
        "                                 Buffers: shared hit=1778",
        "                           ->  Parallel Seq Scan on _hyper_1_20_chunk r_13 (actual rows=47983 loops=3)",
        "                                 Buffers: shared hit=1778",
        "                           ->  Parallel Seq Scan on _hyper_1_21_chunk r_14 (actual rows=143690 loops=1)",
        "                                 Buffers: shared hit=1774",
        "                           ->  Parallel Seq Scan on _hyper_1_17_chunk r_10 (actual rows=143680 loops=1)",
        "                                 Buffers: shared hit=1774",
        "                           ->  Parallel Seq Scan on _hyper_1_19_chunk r_12 (actual rows=143680 loops=1)",
        "                                 Buffers: shared hit=1774",
        "                           ->  Parallel Seq Scan on _hyper_1_18_chunk r_11 (actual rows=143410 loops=1)",
        "                                 Buffers: shared hit=1771",
        "                     ->  Hash (actual rows=100 loops=3)",
        "                           Buckets: 1024  Batches: 1  Memory Usage: 12kB",
        "                           Buffers: shared hit=3",
        "                           ->  Seq Scan on devices d (actual rows=100 loops=3)",
        "                                 Buffers: shared hit=3",
        " Planning:",
        "   Buffers: shared hit=115",
        " Planning Time: 1.044 ms",
        " Execution Time: 736.261 ms",
        "",
        "                                                                                                                       QUERY PLAN                                                                                                                       ",
        "--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------",
        " HashAggregate (actual rows=3360 loops=1)",
        "   Group Key: \"*SELECT* 1\".bucket, d.site_id",
        "   Batches: 1  Memory Usage: 2673kB",
        "   Buffers: shared hit=607",
        "   ->  Hash Join (actual rows=33587 loops=1)",
        "         Hash Cond: (\"*SELECT* 1\".device_id = d.device_id)",
        "         Buffers: shared hit=607",
        "         ->  Append (actual rows=33587 loops=1)",
        "               Buffers: shared hit=606",
        "               ->  Subquery Scan on \"*SELECT* 1\" (actual rows=33587 loops=1)",
        "                     Buffers: shared hit=606",
        "                     ->  Result (actual rows=33587 loops=1)",
        "                           Buffers: shared hit=606",
        "                           ->  Append (actual rows=33587 loops=1)",
        "                                 Buffers: shared hit=606",
        "                                 ->  Seq Scan on _hyper_3_25_chunk (actual rows=4798 loops=1)",
        "                                       Filter: ((bucket < '2026-12-25 00:00:00+00'::timestamp with time zone) AND (bucket >= '2026-12-11 00:00:00+00'::timestamp with time zone) AND (bucket < '2026-12-25 00:00:00+00'::timestamp with time zone))",
        "                                       Buffers: shared hit=36",
        "                                 ->  Seq Scan on _hyper_3_26_chunk (actual rows=23992 loops=1)",
        "                                       Filter: (bucket < '2026-12-25 00:00:00+00'::timestamp with time zone)",
        "                                       Buffers: shared hit=177",
        "                                 ->  Index Scan using _hyper_3_27_chunk__materialized_hypertable_3_bucket_idx on _hyper_3_27_chunk (actual rows=4797 loops=1)",
        "                                       Index Cond: ((bucket < '2026-12-25 00:00:00+00'::timestamp with time zone) AND (bucket >= '2026-12-11 00:00:00+00'::timestamp with time zone) AND (bucket < '2026-12-25 00:00:00+00'::timestamp with time zone))",
        "                                       Buffers: shared hit=393",
        "               ->  Subquery Scan on \"*SELECT* 2\" (actual rows=0 loops=1)",
        "                     ->  HashAggregate (actual rows=0 loops=1)",
        "                           Group Key: time_bucket('01:00:00'::interval, \"*SELECT* 2_1\".bucket), \"*SELECT* 2_1\".device_id",
        "                           Batches: 1  Memory Usage: 24kB",
        "                           ->  Result (actual rows=0 loops=1)",
        "                                 ->  Subquery Scan on \"*SELECT* 2_1\" (actual rows=0 loops=1)",
        "                                       ->  HashAggregate (actual rows=0 loops=1)",
        "                                             Group Key: time_bucket('00:05:00'::interval, ts), device_id",
        "                                             Batches: 1  Memory Usage: 24kB",
        "                                             ->  Result (actual rows=0 loops=1)",
        "                                                   One-Time Filter: false",
        "         ->  Hash (actual rows=100 loops=1)",
        "               Buckets: 1024  Batches: 1  Memory Usage: 12kB",
        "               Buffers: shared hit=1",
        "               ->  Seq Scan on devices d (actual rows=100 loops=1)",
        "                     Buffers: shared hit=1",
        " Planning:",
        "   Buffers: shared hit=47",
        " Planning Time: 0.758 ms",
        " Execution Time: 24.332 ms",
        "exit code 0"
    ]
}

PLAY RECAP *********************************************************************
pg1                        : ok=3    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg3                        : ok=1    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
````
