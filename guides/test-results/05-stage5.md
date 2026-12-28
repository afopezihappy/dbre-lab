# RDS and replication

Raw output of the real runs. Addresses and account numbers are replaced by words in brackets.

## d10 alarm fixed

````text
changed: [pg3]
06:20:35 round 19: unreserved 4641 MB kept -481 MB until the cap
06:20:42 round 20: unreserved 4885 MB kept -725 MB until the capNOTICE:  relation "load" already exists, skipping
now watching 06:20:43
        "06:21:37 app_reference f unreserved",
        "CHECKPOINT",
        "06:21:39 app_reference f lost",
06:21:42 alarm=ALARM OldestReplicationSlotLag=4.06GB TransactionLogsDiskUsage=4.06GB FreeStorageSpace=15.18GB
06:22:32 alarm=ALARM OldestReplicationSlotLag=4.77GB TransactionLogsDiskUsage=4.81GB FreeStorageSpace=14.44GB
06:23:21 alarm=ALARM OldestReplicationSlotLag=-0.00GB TransactionLogsDiskUsage=3.13GB FreeStorageSpace=16.06GB
06:24:11 alarm=ALARM OldestReplicationSlotLag=-0.00GB TransactionLogsDiskUsage=3.13GB FreeStorageSpace=16.06GB
06:25:00 alarm=ALARM OldestReplicationSlotLag=-0.00GB TransactionLogsDiskUsage=3.13GB FreeStorageSpace=16.06GB
06:25:50 alarm=ALARM OldestReplicationSlotLag=-0.00GB TransactionLogsDiskUsage=3.13GB FreeStorageSpace=16.06GB
````

## d10 alarm

````text
stop 06:03:24
changed: [pg3]
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=5    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=5    rescued=0    ignored=0   
pg3                        : ok=2    changed=1    unreachable=0    failed=0    skipped=4    rescued=0    ignored=0   
ops1 | CHANGED | rc=0 >>
06:03:38 round 1: reserved 244 MB kept 3916 MB until the cap
06:03:44 round 2: reserved 489 MB kept 3671 MB until the cap
06:03:51 round 3: reserved 733 MB kept 3427 MB until the cap
06:03:58 round 4: reserved 977 MB kept 3183 MB until the cap
06:04:04 round 5: reserved 1221 MB kept 2939 MB until the cap
06:04:11 round 6: reserved 1466 MB kept 2694 MB until the cap
06:04:17 round 7: reserved 1710 MB kept 2450 MB until the cap
06:04:24 round 8: reserved 1954 MB kept 2206 MB until the cap
06:04:29 round 9: extended 2198 MB kept 1962 MB until the cap
06:04:33 round 10: extended 2443 MB kept 1717 MB until the cap
06:04:37 alarm=OK OldestReplicationSlotLag=0.00GB TransactionLogsDiskUsage=0.81GB FreeStorageSpace=18.44GB
06:04:54 alarm=OK OldestReplicationSlotLag=0.00GB TransactionLogsDiskUsage=0.81GB FreeStorageSpace=18.44GB
06:05:11 alarm=OK OldestReplicationSlotLag=1.86GB TransactionLogsDiskUsage=2.63GB FreeStorageSpace=16.33GB
06:05:28 alarm=OK OldestReplicationSlotLag=1.86GB TransactionLogsDiskUsage=2.63GB FreeStorageSpace=16.33GB
06:05:45 alarm=OK OldestReplicationSlotLag=1.86GB TransactionLogsDiskUsage=2.63GB FreeStorageSpace=16.33GB
06:06:03 alarm=OK OldestReplicationSlotLag=2.39GB TransactionLogsDiskUsage=2.69GB FreeStorageSpace=16.56GB
06:06:20 alarm=OK OldestReplicationSlotLag=2.39GB TransactionLogsDiskUsage=2.69GB FreeStorageSpace=16.56GB
06:06:38 alarm=OK OldestReplicationSlotLag=2.39GB TransactionLogsDiskUsage=2.69GB FreeStorageSpace=16.56GB
06:06:55 alarm=OK OldestReplicationSlotLag=2.39GB TransactionLogsDiskUsage=2.69GB FreeStorageSpace=16.56GB
06:07:12 alarm=ALARM OldestReplicationSlotLag=2.39GB TransactionLogsDiskUsage=2.69GB FreeStorageSpace=16.56GB
````

## d10 catchup d8 copy

````text
changed: [pg3]
enabled by 06:07:35
PLAY [Run a script on ops1]
TASK [Run scripts/d10-catchup.sh]
TASK [Output]
ok: [ops1] => {
    "msg": [
        "06:07:38 active=t status=extended MB behind=2442",
        "06:07:40 active=t status=extended MB behind=2442",
        "06:07:42 active=t status=extended MB behind=2442",
        "06:07:43 active=t status=extended MB behind=2442",
        "06:07:45 active=t status=extended MB behind=2442",
        "06:07:47 active=t status=extended MB behind=2442",
        "06:07:48 active=t status=extended MB behind=2442",
        "06:07:50 active=t status=extended MB behind=2442",
        "06:07:52 active=t status=extended MB behind=2442",
        "06:07:53 active=t status=extended MB behind=2442",
        "06:07:55 active=t status=extended MB behind=2442",
        "06:07:57 active=t status=extended MB behind=2442",
        "06:07:58 active=t status=extended MB behind=2442",
        "06:08:00 active=t status=extended MB behind=2442",
        "06:08:02 active=t status=extended MB behind=2442",
        "06:08:04 active=t status=extended MB behind=2442",
        "06:08:06 active=t status=extended MB behind=65",
        "06:08:07 active=t status=reserved MB behind=0",
        "exit code 0"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Run a script on ops1]
TASK [Run scripts/d8-copy-back.sh]
TASK [Output]
ok: [ops1] => {
    "msg": [
        "after: 5000|62d66b9ea70e4a7eba71bba295e79b4a",
        "slots on the restored copy: 0",
        "exit code 0"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
06:08:13
````

## d10 lost slot

````text
deleting
changed: [pg3]
ops1 | CHANGED | rc=0 >>
06:08:48 round 1: reserved 244 MB kept 3905 MB until the cap
06:08:55 round 2: reserved 488 MB kept 3661 MB until the cap
06:09:01 round 3: reserved 733 MB kept 3416 MB until the cap
06:09:08 round 4: reserved 977 MB kept 3172 MB until the cap
06:09:15 round 5: reserved 1221 MB kept 2928 MB until the cap
06:09:22 round 6: reserved 1466 MB kept 2684 MB until the cap
06:09:27 round 7: reserved 1710 MB kept 2439 MB until the cap
06:09:31 round 8: reserved 1954 MB kept 2195 MB until the cap
06:09:36 round 9: extended 2198 MB kept 1951 MB until the cap
06:09:41 round 10: extended 2443 MB kept 1707 MB until the cap
06:09:46 round 11: extended 2687 MB kept 1462 MB until the cap
06:09:51 round 12: extended 2931 MB kept 1218 MB until the cap
06:09:56 round 13: extended 3175 MB kept 974 MB until the cap
06:10:02 round 14: extended 3420 MB kept 730 MB until the cap
06:10:09 round 15: extended 3664 MB kept 485 MB until the cap
06:10:16 round 16: extended 3908 MB kept 241 MB until the cap
06:10:23 round 17: unreserved 4152 MB kept -3147 kB until the cap
06:10:29 round 18: unreserved 4397 MB kept -247 MB until the cap
06:10:36 round 19: unreserved 4641 MB kept -492 MB until the cap
06:10:41 round 20: lost  NOTICE:  relation "load" already exists, skipping
        "06:10:44 three devices and one site changed on RDS",
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
changed: [pg3]
PLAY [Publisher, RDS]
TASK [Slot]
TASK [Show it]
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status | wal_kept | not_confirmed ",
        "---------------+--------+------------+----------+---------------",
        " app_reference | f      | lost       |          | 4885 MB"
    ]
}
PLAY [Subscriber, the cluster]
TASK [Subscription and last errors]
TASK [Show it]
ok: [pg3] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running | latest_end_time | apply_error_count ",
        "---------------+------------+---------+-----------------+-------------------",
        " app_reference | t          | f       |                 |                19",
        "",
        "2026-12-26 06:10:53.767 UTC [2175] LOG:  background worker \"logical replication worker\" (PID 13418) exited with exit code 1",
        "2026-12-26 06:10:58.719 UTC [13419] LOG:  logical replication apply worker for subscription \"app_reference\" has started",
        "2026-12-26 06:10:58.770 UTC [13419] ERROR:  could not start WAL streaming: ERROR:  can no longer get changes from replication slot \"app_reference\"",
        "2026-12-26 06:10:58.772 UTC [2175] LOG:  background worker \"logical replication worker\" (PID 13419) exited with exit code 1"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg3                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## d10 rebuild

````text
rebuild starts 06:12:23
PLAY [Subscription]
TASK [Ask each server if it is a replica]
TASK [Remove the dead slot on RDS first, the new one has the same name]
changed: [pg3 -> ops1(i-XXXX)]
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
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=5    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=5    rescued=0    ignored=0   
pg3                        : ok=6    changed=2    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
rebuild done 06:12:31
PLAY [Publisher, RDS]
TASK [Slot]
TASK [Show it]
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status | wal_kept | not_confirmed ",
        "---------------+--------+------------+----------+---------------",
        " app_reference | t      | reserved   | 56 bytes | 0 bytes"
    ]
}
PLAY [Subscriber, the cluster]
TASK [Subscription and last errors]
TASK [Show it]
ok: [pg3] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running |        latest_end_time        | apply_error_count ",
        "---------------+------------+---------+-------------------------------+-------------------",
        " app_reference | t          | t       | 2026-12-26 06:12:30.856271+00 |                 0",
        "",
        "2026-12-26 06:12:30.716 UTC [13603] LOG:  logical replication table synchronization worker for subscription \"app_reference\", table \"device_models\" has started",
        "2026-12-26 06:12:30.717 UTC [13601] LOG:  logical replication table synchronization worker for subscription \"app_reference\", table \"failover_drill\" has started",
        "2026-12-26 06:12:30.862 UTC [13601] LOG:  logical replication table synchronization worker for subscription \"app_reference\", table \"failover_drill\" has finished",
        "2026-12-26 06:12:30.868 UTC [13603] LOG:  logical replication table synchronization worker for subscription \"app_reference\", table \"device_models\" has finished"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg3                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Operations server]
PLAY [AWS certificate list, on every server that connects to RDS]
PLAY [Roles and migrations on RDS]
PLAY [Compare both sides]
TASK [Which database server is the primary]
TASK [Fingerprint]
TASK [Show it]
ok: [ops1] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|16338ab1e122a44445864d1ce1a15397",
        "sites|10|b243d74da6f9a047950a16492f34bc3e"
    ]
}
ok: [pg3] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|16338ab1e122a44445864d1ce1a15397",
        "sites|10|b243d74da6f9a047950a16492f34bc3e"
    ]
}
TASK [Look for the subscription]
PLAY [Password for the replication login]
PLAY [Subscription on the cluster]
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg3                        : ok=4    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## d7 run2

````text
PLAY [Drill table on both sides]
TASK [On RDS, published]
TASK [Copy the writer]
changed: [ops1]
PLAY [The same table on the cluster]
TASK [Ask each server if it is a replica]
TASK [Create it and subscribe]
PLAY [Fail over while writing]
TASK [Keep one name for this run]
TASK [Start both writers]
ok: [ops1] => (item=direct)
ok: [ops1] => (item=proxy)
TASK [Let them write for 20 seconds]
TASK [Force the failover]
changed: [ops1 -> localhost]
TASK [Wait for the writers]
FAILED - RETRYING: [ops1]: Wait for the writers (39 retries left).
FAILED - RETRYING: [ops1]: Wait for the writers (38 retries left).
FAILED - RETRYING: [ops1]: Wait for the writers (37 retries left).
FAILED - RETRYING: [ops1]: Wait for the writers (36 retries left).
FAILED - RETRYING: [ops1]: Wait for the writers (35 retries left).
FAILED - RETRYING: [ops1]: Wait for the writers (34 retries left).
FAILED - RETRYING: [ops1]: Wait for the writers (33 retries left).
changed: [ops1] => (item=direct)
FAILED - RETRYING: [ops1]: Wait for the writers (39 retries left).
changed: [ops1] => (item=proxy)
TASK [Result]
ok: [ops1] => (item=direct) => {
    "msg": [
        "05:40:47.832 first error of this kind: SSL SYSCALL error: Connection timed out",
        "05:40:51.038 first error of this kind: [ENDPOINT]\" ([IP]), port 5432 failed: timeout expired",
        "05:40:54.447 first error of this kind: \tIs the server running on that host and accepting TCP/IP connections?",
        "05:41:03.018 first error of this kind: DETAIL:  Hot standby mode is disabled.",
        "05:41:06.269 first error of this kind: [ENDPOINT]\" ([IP]), port 5432 failed: timeout expired",
        "direct: attempts=306 confirmed=256 failed=50",
        "direct: longest gap without a confirmed write: 30.9 s (05:40:44.447 to 05:41:15.343)",
        "direct: confirmed but missing on RDS: 0"
    ]
}
ok: [ops1] => (item=proxy) => {
    "msg": [
        "05:40:55.135 first error of this kind: SSL connection has been closed unexpectedly",
        "proxy: attempts=296 confirmed=295 failed=1",
        "proxy: longest gap without a confirmed write: 30.7 s (05:40:44.473 to 05:41:15.219)",
        "proxy: confirmed but missing on RDS: 0"
    ]
}
TASK [Rows on RDS]
TASK [What RDS says happened]
ok: [ops1 -> localhost]
TASK [Events]
ok: [ops1] => {
    "events.stdout_lines": [
        "2026-12-26T05:35:40.784000+00:00\tMulti-AZ instance failover started. ",
        "2026-12-26T05:35:59.818000+00:00\tDB instance restarted",
        "2026-12-26T05:36:10.383000+00:00\tMulti-AZ instance failover completed",
        "2026-12-26T05:36:10.383000+00:00\tThe user requested a failover of the DB instance.",
        "2026-12-26T05:40:45.649000+00:00\tMulti-AZ instance failover started. ",
        "2026-12-26T05:41:06.936000+00:00\tDB instance restarted",
        "2026-12-26T05:41:40.504000+00:00\tThe user requested a failover of the DB instance.",
        "2026-12-26T05:41:40.504000+00:00\tMulti-AZ instance failover completed"
    ]
}
PLAY [Did every row reach the cluster]
TASK [Rows on the cluster]
TASK [Compare]
ok: [pg3] => {
    "msg": "RDS 1355|fcdac2e33273877feabd1be1aec31b43 | cluster 1355|fcdac2e33273877feabd1be1aec31b43 | PASS"
}
PLAY RECAP
ops1                       : ok=11   changed=3    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg3                        : ok=4    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## d8 restore

````text
05:39:52 RDS cannot restore to that moment yet
05:40:13 RDS cannot restore to that moment yet
05:40:33 RDS cannot restore to that moment yet
05:40:54 RDS cannot restore to that moment yet
05:41:15 RDS cannot restore to that moment yet
05:41:36 RDS cannot restore to that moment yet
05:41:57 RDS cannot restore to that moment yet
05:42:18 RDS cannot restore to that moment yet
05:42:38 RDS cannot restore to that moment yet
05:42:59 RDS cannot restore to that moment yet
05:43:20 RDS cannot restore to that moment yet
05:43:41 RDS cannot restore to that moment yet
05:44:01 RDS cannot restore to that moment yet
05:44:22 RDS cannot restore to that moment yet
05:44:43 RDS cannot restore to that moment yet
05:45:04 RDS cannot restore to that moment yet
05:45:24 RDS cannot restore to that moment yet
05:45:45 RDS cannot restore to that moment yet
05:46:06 RDS cannot restore to that moment yet
05:46:27 RDS cannot restore to that moment yet
05:46:48 RDS cannot restore to that moment yet
05:47:09 RDS cannot restore to that moment yet
05:47:29 RDS cannot restore to that moment yet
05:47:50 RDS cannot restore to that moment yet
05:48:11 restorable after 500 s
creating
05:48:15 creating, 504 s
05:56:08 configuring-enhanced-monitoring, 977 s
05:57:13 backing-up, 1042 s
05:59:53 modifying, 1202 s
06:00:04 available, 1213 s
````

## d9 fix

````text
fix starts 05:49:44
PLAY [Find the primary]
TASK [Ask each server if it is a replica]
TASK [Group the servers by role]
PLAY [Database, roles and migrations]
TASK [Look for the database]
TASK [Create it]
TASK [Create the roles and extensions]
TASK [Choose a password in memory]
TASK [Set it]
TASK [Open the tunnel]
ok: [pg3 -> localhost]
TASK [Run Flyway]
changed: [pg3 -> localhost]
TASK [Close the tunnel]
ok: [pg3 -> localhost]
TASK [Result]
ok: [pg3] => {
    "msg": [
        "Successfully validated 9 migrations (execution time 00:00.290s)",
        "Migrating schema \"flyway\" to version \"8 - device firmware\"",
        "Successfully applied 1 migration to schema \"flyway\", now at version v8 (execution time 00:00.409s)"
    ]
}
PLAY RECAP
pg1                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg3                        : ok=10   changed=1    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
fix done 05:49:55
PLAY [Publisher, RDS]
TASK [Slot]
TASK [Show it]
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status | wal_kept | not_confirmed ",
        "---------------+--------+------------+----------+---------------",
        " app_reference | t      | reserved   | 56 bytes | 0 bytes"
    ]
}
PLAY [Subscriber, the cluster]
TASK [Subscription and last errors]
TASK [Show it]
ok: [pg3] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running |        latest_end_time        | apply_error_count ",
        "---------------+------------+---------+-------------------------------+-------------------",
        " app_reference | t          | t       | 2026-12-26 05:49:55.174517+00 |                19",
        "",
        "2026-12-26 05:49:50.165 UTC [12479] ERROR:  logical replication target relation \"app.devices\" is missing replicated column: \"firmware\"",
        "2026-12-26 05:49:50.165 UTC [12479] CONTEXT:  processing remote data for replication origin \"pg_90142\" during message type \"UPDATE\" in transaction 2327, finished at 0/28003198",
        "2026-12-26 05:49:50.167 UTC [2175] LOG:  background worker \"logical replication worker\" (PID 12479) exited with exit code 1",
        "2026-12-26 05:49:55.120 UTC [12484] LOG:  logical replication apply worker for subscription \"app_reference\" has started"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg3                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Operations server]
PLAY [AWS certificate list, on every server that connects to RDS]
PLAY [Roles and migrations on RDS]
PLAY [Compare both sides]
TASK [Which database server is the primary]
TASK [Fingerprint]
TASK [Show it]
ok: [ops1] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|7adea2a031894715ef49cf62838379f8",
        "sites|10|b243d74da6f9a047950a16492f34bc3e"
    ]
}
ok: [pg3] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|7adea2a031894715ef49cf62838379f8",
        "sites|10|b243d74da6f9a047950a16492f34bc3e"
    ]
}
TASK [Look for the subscription]
PLAY [Password for the replication login]
PLAY [Subscription on the cluster]
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg3                        : ok=4    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## d9 right order

````text
PLAY [Find the primary]
TASK [Ask each server if it is a replica]
TASK [Group the servers by role]
PLAY [Database, roles and migrations]
TASK [Look for the database]
TASK [Create it]
TASK [Create the roles and extensions]
TASK [Choose a password in memory]
TASK [Set it]
TASK [Open the tunnel]
ok: [pg3 -> localhost]
TASK [Run Flyway]
changed: [pg3 -> localhost]
TASK [Close the tunnel]
ok: [pg3 -> localhost]
TASK [Result]
ok: [pg3] => {
    "msg": [
        "Successfully validated 10 migrations (execution time 00:00.266s)",
        "Migrating schema \"flyway\" to version \"9 - device warranty\"",
        "Successfully applied 1 migration to schema \"flyway\", now at version v9 (execution time 00:00.419s)"
    ]
}
PLAY RECAP
pg1                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg3                        : ok=10   changed=1    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
PLAY [Run a script on ops1]
TASK [Run scripts/d9-writes.sh]
TASK [Output]
ok: [ops1] => {
    "msg": [
        "05:58:41 three devices and one site changed on RDS",
        "exit code 0"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Operations server]
PLAY [AWS certificate list, on every server that connects to RDS]
PLAY [Roles and migrations on RDS]
TASK [Create the roles]
TASK [Get a login token for the migrations]
TASK [Open the tunnel]
ok: [ops1 -> localhost]
TASK [Fetch the certificate list for Flyway]
ok: [ops1 -> localhost]
TASK [Run Flyway]
changed: [ops1 -> localhost]
TASK [Close the tunnel]
ok: [ops1 -> localhost]
TASK [Result]
ok: [ops1] => {
    "msg": [
        "Successfully validated 6 migrations (execution time 00:00.284s)",
        "Migrating schema \"flyway\" to version \"5 - device warranty\"",
        "Successfully applied 1 migration to schema \"flyway\", now at version v5 (execution time 00:00.398s)"
    ]
}
PLAY [Compare both sides]
PLAY [Password for the replication login]
PLAY [Subscription on the cluster]
PLAY RECAP
ops1                       : ok=7    changed=1    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Run a script on ops1]
TASK [Run scripts/d9-writes.sh]
TASK [Output]
ok: [ops1] => {
    "msg": [
        "05:58:55 three devices and one site changed on RDS",
        "exit code 0"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Publisher, RDS]
TASK [Slot]
TASK [Show it]
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status |  wal_kept  | not_confirmed ",
        "---------------+--------+------------+------------+---------------",
        " app_reference | t      | reserved   | 7168 bytes | 0 bytes"
    ]
}
PLAY [Subscriber, the cluster]
TASK [Subscription and last errors]
TASK [Show it]
ok: [pg3] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running |        latest_end_time        | apply_error_count ",
        "---------------+------------+---------+-------------------------------+-------------------",
        " app_reference | t          | t       | 2026-12-26 05:58:55.790562+00 |                19",
        "",
        "2026-12-26 05:49:50.165 UTC [12479] ERROR:  logical replication target relation \"app.devices\" is missing replicated column: \"firmware\"",
        "2026-12-26 05:49:50.165 UTC [12479] CONTEXT:  processing remote data for replication origin \"pg_90142\" during message type \"UPDATE\" in transaction 2327, finished at 0/28003198",
        "2026-12-26 05:49:50.167 UTC [2175] LOG:  background worker \"logical replication worker\" (PID 12479) exited with exit code 1",
        "2026-12-26 05:49:55.120 UTC [12484] LOG:  logical replication apply worker for subscription \"app_reference\" has started"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg3                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Operations server]
PLAY [AWS certificate list, on every server that connects to RDS]
PLAY [Roles and migrations on RDS]
PLAY [Compare both sides]
TASK [Which database server is the primary]
TASK [Fingerprint]
TASK [Show it]
ok: [ops1] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|ef639e24162b15f8337ddd169df6926a",
        "sites|10|63ecfd829ff1af960f673f833eba2140"
    ]
}
ok: [pg3] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|ef639e24162b15f8337ddd169df6926a",
        "sites|10|63ecfd829ff1af960f673f833eba2140"
    ]
}
TASK [Look for the subscription]
PLAY [Password for the replication login]
PLAY [Subscription on the cluster]
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg3                        : ok=4    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## d9 wrong order

````text
PLAY [Operations server]
PLAY [AWS certificate list, on every server that connects to RDS]
PLAY [Roles and migrations on RDS]
TASK [Create the roles]
TASK [Get a login token for the migrations]
TASK [Open the tunnel]
ok: [ops1 -> localhost]
TASK [Fetch the certificate list for Flyway]
ok: [ops1 -> localhost]
TASK [Run Flyway]
changed: [ops1 -> localhost]
TASK [Close the tunnel]
ok: [ops1 -> localhost]
TASK [Result]
ok: [ops1] => {
    "msg": [
        "Successfully validated 5 migrations (execution time 00:00.278s)",
        "Migrating schema \"flyway\" to version \"4 - device firmware\"",
        "Successfully applied 1 migration to schema \"flyway\", now at version v4 (execution time 00:00.618s)"
    ]
}
PLAY [Compare both sides]
PLAY [Password for the replication login]
PLAY [Subscription on the cluster]
PLAY RECAP
ops1                       : ok=7    changed=1    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Run a script on ops1]
TASK [Run scripts/d9-writes.sh]
TASK [Output]
ok: [ops1] => {
    "msg": [
        "05:48:35 three devices and one site changed on RDS",
        "exit code 0"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Publisher, RDS]
TASK [Slot]
TASK [Show it]
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status |  wal_kept  | not_confirmed ",
        "---------------+--------+------------+------------+---------------",
        " app_reference | f      | reserved   | 8456 bytes | 1984 bytes"
    ]
}
PLAY [Subscriber, the cluster]
TASK [Subscription and last errors]
TASK [Show it]
ok: [pg3] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running | latest_end_time | apply_error_count ",
        "---------------+------------+---------+-----------------+-------------------",
        " app_reference | t          | f       |                 |                 7",
        "",
        "2026-12-26 05:48:50.063 UTC [12183] LOG:  logical replication apply worker for subscription \"app_reference\" has started",
        "2026-12-26 05:48:50.114 UTC [12183] ERROR:  logical replication target relation \"app.devices\" is missing replicated column: \"firmware\"",
        "2026-12-26 05:48:50.114 UTC [12183] CONTEXT:  processing remote data for replication origin \"pg_90142\" during message type \"UPDATE\" in transaction 2327, finished at 0/28003198",
        "2026-12-26 05:48:50.115 UTC [2175] LOG:  background worker \"logical replication worker\" (PID 12183) exited with exit code 1"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg3                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Operations server]
PLAY [AWS certificate list, on every server that connects to RDS]
PLAY [Roles and migrations on RDS]
PLAY [Compare both sides]
TASK [Which database server is the primary]
TASK [Fingerprint]
TASK [Show it]
ok: [ops1] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|7adea2a031894715ef49cf62838379f8",
        "sites|10|b243d74da6f9a047950a16492f34bc3e"
    ]
}
ok: [pg3] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|b8bf1dd4b7d6f760988b94bae1bda3fc",
        "sites|10|785ab023ec50ed5a72e7382e341685a2"
    ]
}
TASK [Look for the subscription]
PLAY [Password for the replication login]
PLAY [Subscription on the cluster]
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg3                        : ok=4    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## final

````text
== drill-clean
ops1                       : ok=1    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg3                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
== schema
pg1                        : ok=10   changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg2                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg3                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
== rds
ops1                       : ok=18   changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg1                        : ok=6    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg2                        : ok=2    changed=0    unreachable=0    failed=0    skipped=6    rescued=0    ignored=0   
pg3                        : ok=2    changed=0    unreachable=0    failed=0    skipped=6    rescued=0    ignored=0   
15
data.terraform_remote_state.foundations: Read complete after 1s
No changes. Your infrastructure matches the configuration.
pg1 | CHANGED | rc=0 >>
+ Cluster: dbre-lab (7723324113744707512) -+----+-------------+-----+------------+-----+
| Member | Host | Role         | State     | TL | Receive LSN | Lag | Replay LSN | Lag |
+--------+------+--------------+-----------+----+-------------+-----+------------+-----+
| pg1    | pg1  | Leader       | running   | 15 |             |     |            |     |
| pg2    | pg2  | Sync Standby | streaming | 15 |  1/63078258 |   0 | 1/63078258 |   0 |
| pg3    | pg3  | Replica      | streaming | 15 |  1/63078258 |   0 | 1/63078258 |   0 |
+--------+------+--------------+-----------+----+-------------+-----+------------+-----+
````

## pool

````text
PLAY [Run a script on ops1]
TASK [Run scripts/rds-pool-test.py]
TASK [Output]
ok: [ops1] => {
    "msg": [
        "direct: clients=200 refused=115 queries=2018 p95=13 ms",
        "   14 x ion slots are reserved for roles with privileges of the \"pg_use_reserved_connections\" role",
        "   33 x maining connection slots are reserved for roles with privileges of the \"rds_reserved\" role",
        "   49 x ed: FATAL:  remaining connection slots are reserved for roles with the SUPERUSER attribute",
        "   19 x s.amazonaws.com\" ([IP]), port 5432 failed: FATAL:  sorry, too many clients already",
        "proxy: connections on the database during the test: 44",
        "proxy: clients=200 refused=0 queries=5537 p95=7 ms",
        "exit code 0"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
````

## rds extensions

````text
ops1 | CHANGED | rc=0 >>
94
0
h3_postgis
pg_cron
pg_partman
postgis
````

## switchover

````text
PLAY [Subscription]
TASK [Ask each server if it is a replica]
TASK [Remove the dead slot on RDS first, the new one has the same name]
changed: [pg3 -> ops1(i-XXXX)]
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
pg1                        : ok=1    changed=0    unreachable=0    failed=0    skipped=5    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=5    rescued=0    ignored=0   
pg3                        : ok=6    changed=2    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
2026-12-26 06:27:54.14423 Successfully switched over to "pg1"
+ Cluster: dbre-lab (7723324113744707512) ------+----+-------------+-----+------------+-----+
| Member | Host | Role    | State               | TL | Receive LSN | Lag | Replay LSN | Lag |
+--------+------+---------+---------------------+----+-------------+-----+------------+-----+
| pg1    | pg1  | Leader  | running             | 14 |             |     |            |     |
| pg2    | pg2  | Replica | in archive recovery | 14 |  1/620000A0 |   0 | 1/620000A0 |   0 |
| pg3    | pg3  | Replica | stopped             |    |     unknown |     |    unknown |     |
+--------+------+---------+---------------------+----+-------------+-----+------------+-----+
PLAY [Run a script on ops1]
TASK [Run scripts/d9-writes.sh]
TASK [Output]
ok: [ops1] => {
    "msg": [
        "06:28:08 three devices and one site changed on RDS",
        "exit code 0"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
PLAY [Publisher, RDS]
TASK [Slot]
TASK [Show it]
ok: [ops1] => {
    "slot.stdout_lines": [
        "   slot_name   | active | wal_status |  wal_kept  | not_confirmed ",
        "---------------+--------+------------+------------+---------------",
        " app_reference | t      | reserved   | 5240 bytes | 0 bytes"
    ]
}
PLAY [Subscriber, the cluster]
TASK [Subscription and last errors]
TASK [Show it]
ok: [pg1] => {
    "sub.stdout_lines": [
        "    subname    | subenabled | running |        latest_end_time        | apply_error_count ",
        "---------------+------------+---------+-------------------------------+-------------------",
        " app_reference | t          | t       | 2026-12-26 06:28:08.044668+00 |                 0",
        "",
        "2026-12-26 06:27:54.662 UTC [9632] LOG:  logical replication apply worker for subscription \"app_reference\" has started"
    ]
}
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=2    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg3                        : ok=1    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
PLAY [Operations server]
PLAY [AWS certificate list, on every server that connects to RDS]
PLAY [Roles and migrations on RDS]
PLAY [Compare both sides]
TASK [Which database server is the primary]
TASK [Fingerprint]
TASK [Show it]
ok: [ops1] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|858c54231420f81998793b31dcfec01d",
        "sites|10|b243d74da6f9a047950a16492f34bc3e"
    ]
}
ok: [pg1] => {
    "rows.stdout_lines": [
        "device_models|2|d2c8335fbda9a4464425ce06f00d1f7e",
        "devices|100|858c54231420f81998793b31dcfec01d",
        "sites|10|b243d74da6f9a047950a16492f34bc3e"
    ]
}
TASK [Look for the subscription]
PLAY [Password for the replication login]
PLAY [Subscription on the cluster]
PLAY RECAP
ops1                       : ok=2    changed=0    unreachable=0    failed=0    skipped=2    rescued=0    ignored=0   
pg1                        : ok=4    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
pg3                        : ok=1    changed=0    unreachable=0    failed=0    skipped=3    rescued=0    ignored=0   
PLAY [One-time password for this run]
TASK [Create it in memory]
PLAY [Find the primary and set the password]
TASK [Ask each server if it is a replica]
TASK [Set it]
PLAY [Each server asks its own PgBouncer (the network lets no database server reach another one's)] ***
TASK [The right kind of client gets in, the other kind is refused]
TASK [Result]
ok: [pg1] => {
    "msg": "PASS: accepts read-write, refuses standby"
}
ok: [pg2] => {
    "msg": "PASS: accepts standby, refuses read-write"
}
ok: [pg3] => {
    "msg": "PASS: accepts standby, refuses read-write"
}
TASK [Must pass]
PLAY RECAP
localhost                  : ok=1    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg1                        : ok=5    changed=0    unreachable=0    failed=0    skipped=0    rescued=0    ignored=0   
pg2                        : ok=4    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
pg3                        : ok=4    changed=0    unreachable=0    failed=0    skipped=1    rescued=0    ignored=0   
````
