# Demo and scenarios

Raw output of the real runs. Addresses and account numbers are replaced by words in brackets.

## demo rehearsal

````text
=== 1. The platform: three database servers, one primary   (0:00)
| Member | Host | Role         | State     | TL | Receive LSN | Lag | Replay LSN | Lag |
| pg1    | pg1  | Replica      | streaming | 19 |   5/80000E8 |   0 |  5/80000E8 |   0 |
| pg2    | pg2  | Leader       | running   | 19 |             |     |            |     |
| pg3    | pg3  | Sync Standby | streaming | 19 |   5/80000E8 |   0 |  5/80000E8 |   0 |

=== 2. Break it: a site was offline for 5 days and sends everything   (0:02)
 devices_wrong | hours_wrong | made_kwh | shown_kwh 
---------------+-------------+----------+-----------
             0 |           0 |    764.2 |     764.2

INSERT 0 71890
every refresh job finished without an error
 hypertable_name | looks_back 
-----------------+------------
 readings_5m     | 3 days
 readings_1h     | 3 days


=== 3. Find it: compare the totals with the raw readings   (0:03)
 devices_wrong | hours_wrong | made_kwh | shown_kwh 
---------------+-------------+----------+-----------
            10 |         490 |   1002.8 |     904.0


=== 4. Fix it: a second refresh policy   (0:04)
SELECT add_continuous_aggregate_policy('telemetry.readings_5m',
  start_offset => INTERVAL '80 days', end_offset => INTERVAL '3 days', schedule_interval => INTERVAL '1 hour',
  initial_start => date_trunc('hour', now()) + INTERVAL '65 minutes');
SELECT add_continuous_aggregate_policy('telemetry.readings_1h',
  start_offset => INTERVAL '80 days', end_offset => INTERVAL '3 days', schedule_interval => INTERVAL '1 hour',
  initial_start => date_trunc('hour', now()) + INTERVAL '75 minutes');
3600 hourly totals older than 90 days
every refresh job finished without an error
 devices_wrong | hours_wrong | made_kwh | shown_kwh 
---------------+-------------+----------+-----------
             0 |           0 |   1002.8 |    1002.8

3600 hourly totals older than 90 days

=== 5. The obvious fix, stopped before production   (0:04)
DROP MATERIALIZED VIEW telemetry.readings_1h;
DROP MATERIALIZED VIEW telemetry.readings_5m;
CREATE MATERIALIZED VIEW telemetry.readings_5m
CREATE MATERIALIZED VIEW telemetry.readings_1h
CHECK rebuild_totals.sql
  files  ok
  lint   REFUSED
           - ban-drop-view dropping a view may break existing clients
           - ban-drop-view dropping a view may break existing clients
           database: 1152690 readings, 4799 hourly totals whose readings are deleted
           migration: applied, 3 tries, 8.0 s with the starts of Flyway
           device writes: longest 515 ms, normally up to 11 ms, 192 done
           dashboard reads: longest 617 ms, normally up to 23 ms, 157 done
  load   REFUSED
           - 4799 of 4799 old hourly totals are lost
RESULT rebuild_totals.sql: REFUSED

=== 6. On AWS: cut the power of the primary while a client writes   (0:36)
| Member | Host | Role         | State     | TL | Receive LSN | Lag | Replay LSN | Lag |
| pg1    | pg1  | Replica      | streaming | 19 |   5/803E560 |   0 |  5/803E560 |   0 |
| pg2    | pg2  | Leader       | running   | 19 |             |     |            |     |
| pg3    | pg3  | Sync Standby | streaming | 19 |   5/803E560 |   0 |  5/803E560 |   0 |
the power of pg2 goes off 20 seconds after the writes start
    "writer.stdout_lines": [
        "02:55:47.899 writing to [IP]",
        "02:56:10.716 first error of this kind: SSL SYSCALL error: Connection timed out",
        "02:56:12.943 first error of this kind: could not make a writable connection to server \"pg3:5432\"",
        "02:56:35.228 writing to [IP]",
        "attempts=106 confirmed=95 failed=11",
        "longest gap without a confirmed write: 28.2 s (02:56:07.066 to 02:56:35.228)",
        "confirmed but missing afterwards: 0",
        "stored but never confirmed: 0"
| Member | Host | Role         | State     | TL | Receive LSN | Lag | Replay LSN | Lag |
| pg1    | pg1  | Sync Standby | streaming | 20 |   5/9110C50 |   0 |  5/9110C50 |   0 |
| pg3    | pg3  | Leader       | running   | 20 |             |     |            |     |

=== 7. Still correct: the totals on AWS   (2:10)
        "    at    |      who      | hours_wrong | raw_kwh | shown_kwh | off_percent ",
        " 02:57:22 | sites 1 to 10 |           0 | 10812.6 |   10812.6 |         0.0",
        " job_id | hypertable_name | looks_back | last_run_status | finished ",
        "   1003 | readings_5m     | 3 days     | Success         | 02:55:44",
        "   1004 | readings_1h     | 3 days     | Success         | 02:40:42",
        "   1039 | readings_5m     | 80 days    | Success         | 02:05:00",
        "   1040 | readings_1h     | 80 days    | Success         | 02:15:00",

=== END   (2:23)
````

## privacy check

````text
PASS  the site answers on this Mac
PASS  it does not answer on the network address
PASS  it listens on 127.0.0.1 only
PASS  no key, account, address or mail in the pages
RESULT: PASS
````

## rebuild

````text
PLAY [Subscription]
TASK [Ask each server if it is a replica]
TASK [A rebuild is only for a slot that is gone, so look at it first]
ok: [pg3 -> ops1([INSTANCE_ID])]
TASK [Stop if the slot is still usable, before anything is deleted]
TASK [Otherwise let go of the working slot]
changed: [pg3]
TASK [Remove the old slot on RDS first, the new one has the same name]
changed: [pg3 -> ops1([INSTANCE_ID])]
TASK [Do it: rebuild]
changed: [pg3]
TASK [After a rebuild, wait until every table is copied]
TASK [And check that no reference points at a missing row]
TASK [Show it]
ok: [pg3] => {
    "check.stdout_lines": [
        "devices 100",
        "devices without site or model 0",
        "outages without device 0",
        "customers without site 0"
    ]
}
PLAY RECAP
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=8    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=8    rescued=0    ignored=0   
pg3                        : ok=8    changed=3    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
````

## resume

````text
8
03:00:10 +3s servers and RDS told to start
03:00:16 +9s servers that answer: 8 of 8
03:00:18 +11s cluster:
| Member | Host | Role         | State     | TL | Receive LSN | Lag | Replay LSN | Lag |
| pg1    | pg1  | Sync Standby | streaming | 20 |   5/C047EE8 |   0 |  5/C047EE8 |   0 |
| pg2    | pg2  | Replica      | streaming | 20 |   5/C047EE8 |   0 |  5/C047EE8 |   0 |
| pg3    | pg3  | Leader       | running   | 20 |             |     |            |     |
03:00:19 +12s RDS is available
03:02:24 +137s live feed and monitoring are set up again
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status | wal_kept | not_confirmed ",
        "---------------+--------+------------+----------+---------------",
        " app_reference | t      | reserved   | 56 bytes | 0 bytes"
    "sub.stdout_lines": [
        "    subname    | subenabled | running |        latest_end_time        | apply_error_count ",
        "---------------+------------+---------+-------------------------------+-------------------",
        " app_reference | t          | t       | 2026-12-27 03:02:06.549839+00 |                 0",
        "",
        "2026-12-27 02:47:35.031 UTC [11601] ERROR:  could not start WAL streaming: ERROR:  replication slot \"app_reference\" is active for PID 19366",
        "2026-12-27 02:47:35.034 UTC [2197] LOG:  background worker \"logical replication worker\" (PID 11601) exited with exit code 1",
        "2026-12-27 02:47:39.944 UTC [11654] LOG:  logical replication apply worker for subscription \"app_reference\" has started",
        "2026-12-27 02:56:34.539 UTC [2913] LOG:  logical replication apply worker for subscription \"app_reference\" has started"
03:02:31 +144s RESUMED: 3 of 3 in the cluster, 3 of 3 PgBouncer tests
````

## survive 01

````text
PASS  servers in the cluster: 3
PASS  primary: 1
PASS  synchronous replica: 1
PASS  PgBouncer tests passed: 3
RESULT: PASS
````

## survive 02

````text
pg1 and etcd1 lose their power 20 seconds after the writes start
    "writer.stdout_lines": [
        "02:52:16.272 writing to [IP]",
        "02:52:37.695 first error of this kind: could not make a writable connection to server \"pg3:5432\"",
        "02:53:02.286 writing to [IP]",
        "attempts=113 confirmed=102 failed=11",
        "longest gap without a confirmed write: 26.8 s (02:52:35.466 to 02:53:02.286)",
        "confirmed but missing afterwards: 0",
        "stored but never confirmed: 0"
PASS  servers in the cluster: 3
PASS  primary: 1
PASS  synchronous replica: 1
PASS  etcd1: active
PASS  etcd2: active
PASS  etcd3: active
RESULT: PASS
````

## survive 03

````text
    "writer.stdout_lines": [
        "02:50:26.865 writing to [IP]",
        "attempts=340 confirmed=340 failed=0",
        "longest gap without a confirmed write: 0.3 s (02:50:34.341 to 02:50:34.615)",
        "confirmed but missing afterwards: 0",
        "stored but never confirmed: 0"
PASS  servers in the cluster: 3
PASS  primary: 1
PASS  synchronous replica: 1
PASS  etcd1: active
PASS  etcd2: active
PASS  etcd3: active
RESULT: PASS
````

## survive 04

````text
    "stdout_lines": [
        "drop at , restore to 2026-12-27 03:03:16",
        "2026-12-27 03:03:35.423 P00   INFO: restore command end: completed successfully (17526ms)",
        "server started",
        "recovery finished",
        " count  ",
        "--------",
        " 200000",
        "(1 row)",
        "",
        "COPY 200000",
        "server stopped",
        "logical workers in the copy: 0",
        "26 s"
    ]
}
PASS  rows in public.invoices: 200000
PASS  fingerprint: f9a059128c490e10ab84fd71c69aefe8
PASS  restored copies left on the servers: 0
RESULT: PASS
````

## survive 06

````text
PASS  subscription is running: t
PASS  rows with the new value on the cluster: 3
PASS  tables that are equal on both sides: 3
RESULT: PASS
````

## survive 07

````text
PASS  subscription is running: t
PASS  slot on RDS: app_reference | t | reserved
RESULT: PASS
````
