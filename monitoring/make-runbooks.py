#!/usr/bin/env python3
"""Writes one short runbook per alert into docs/runbooks, and fails if an alert has none."""
import pathlib
import re

ROOT = pathlib.Path(__file__).parent.parent
PCTL = ("any database server, as ec2-user", "sudo /usr/local/bin/pctl list")
LOG = ("the server in the alert, as ec2-user", "sudo journalctl -u {} -n 50 --no-pager")
ACT = """SELECT pid, usename, state, now() - xact_start AS transaction_age, wait_event, left(query, 60) AS query
FROM pg_stat_activity WHERE backend_type = 'client backend' ORDER BY xact_start;"""
PSQL = "the server in the alert, as postgres, in psql"

# name: (what it means, impact, [(where, command, what to look for)], quick fix, prevention)
R = {
"PrimaryMissing": ("Patroni reports no server that accepts writes.", "All writes stop.",
    [(*PCTL, "Is there a Leader? If a replica is taking over, this ends in about 30 seconds."), ("any etcd server, as ec2-user", "sudo systemctl status etcd", "Patroni cannot choose a primary without 2 of 3 etcd members.")],
    "Wait 60 seconds for the automatic failover. If there is still no Leader, bring etcd back first, then Patroni.", "Drill D1, monthly."),
"LeaderChanged": ("The timeline went up, so another server became primary.", "Short pause in writes. Information only.",
    [(*PCTL, "All three members present, lag 0?"), (*[LOG[0], LOG[1].format("patroni")], "Planned switchover or lost server?")],
    "None if it was planned. Otherwise find out why the old primary was lost.", "Note every planned switchover before it starts."),
"NoSyncStandby": ("No second server confirms the commits.", "Writes go on, but losing the primary now would lose data.",
    [(*PCTL, "Are the replicas running and streaming?")], "Start Patroni on the replica that is down: `sudo systemctl start patroni`.", "Never restart both replicas at the same time."),
"EtcdMemberDown": ("One etcd member does not answer.", "None while 2 of 3 are up. One more loss stops failovers.",
    [("the server in the alert, as ec2-user", "sudo systemctl status etcd", "Stopped, or failing again and again?"), ("the server in the alert, as ec2-user", "df -h /", "etcd stops on a full disk.")],
    "`sudo systemctl start etcd`. Do not touch the other two members.", "Patch etcd servers one at a time."),
"ReplicaBehind": ("A replica has more than 50 MB of changes to apply.", "Old data on that replica, and a slower takeover.",
    [("the primary, as postgres, in psql", "SELECT application_name, state, sent_lsn, replay_lsn, replay_lag FROM pg_stat_replication;", "sent_lsn far ahead of replay_lsn: the replica applies slowly. Both behind: the network."),
     ("the replica, as postgres, in psql", "SELECT pg_is_wal_replay_paused();", "Patroni resumes a paused replica within seconds, so `t` that stays means Patroni is not running there."), ("the replica, as postgres, in psql", ACT, "A long report can hold the replay back.")], "Start Patroni if it is down. End the query that holds the replay back.", "Keep long reports off the synchronous standby."),
"PgBouncerDown": ("The pooler does not answer on one server.", "On the primary: applications cannot connect, although PostgreSQL is fine.",
    [(*[LOG[0], LOG[1].format("pgbouncer")], "Settings error, certificate, or stopped by hand?")], "`sudo systemctl start pgbouncer`", "Run `pooler-primary-test.yml` after every change and failover."),
"PostgresDown": ("The exporter cannot reach PostgreSQL.", "On the primary a failover follows. For RDS, see its events in the AWS console.",
    [(*PCTL, "State of that member."), (*[LOG[0], LOG[1].format("patroni")], "Why did it stop?")], "Let Patroni restart it. Do not start PostgreSQL by hand.", "Watch disk space and memory."),
"TargetDown": ("Prometheus gets no numbers from one program.", "The service may be fine, but you are blind there.",
    [("mon1, as ec2-user", "curl -s 'http://127.0.0.1:9090/api/v1/query?query=up==0'", "One program, or everything on one server? Everything means the server is down.")],
    "Start the exporter named in the alert, or the server.", "None."),
"SlotKeepsWal": ("RDS keeps more than 2 GiB of changes for the subscriber.", "At 4 GiB RDS drops the slot. Then the copy must be rebuilt.",
    [("Mac, project folder", "scripts/play.sh replication-status.yml", "Slot active? Subscription running? Error in the log?")],
    "Get the subscriber running before 4 GiB. A missing column is the usual cause: add it on the cluster.", "Migrations: subscriber first, publisher second (D9)."),
"SlotInactive": ("A replication slot has no reader.", "Changes pile up on the source.",
    [("Mac, project folder", "scripts/play.sh replication-status.yml", "Which side is down?")], "Bring the reader back. If it is gone for good, drop its slot.", "Delete the slot when you remove a subscriber."),
"SlotLost": ("The source threw away changes that the subscriber still needed.", "The copy no longer gets anything and cannot catch up.",
    [("Mac, project folder", "scripts/play.sh replication-status.yml", "`lost` in the slot line.")],
    "`scripts/play.sh subscription.yml -e do=rebuild`, then `scripts/play.sh rds.yml --tags compare`.", "React to SlotKeepsWal. The error counter does not show this (P14)."),
"SubscriptionDown": ("The subscription is off or keeps failing.", "Reference data on the cluster gets old. Telemetry goes on.",
    [("Mac, project folder", "scripts/play.sh replication-status.yml", "`missing replicated column` means a migration ran in the wrong order.")],
    "Disabled: `scripts/play.sh subscription.yml -e do=enable`. Missing column: run `schema.yml`.", "Subscriber first, publisher second."),
"ConnectionsNearLimit": ("More than 80% of the connections are in use.", "Soon new clients are refused.",
    [(PSQL, "SELECT usename, application_name, state, count(*) FROM pg_stat_activity GROUP BY 1, 2, 3 ORDER BY 4 DESC;", "One application with many idle connections?")],
    "Send that application through PgBouncer. End its idle sessions if clients are already refused.", "No application connects to port 5432 directly."),
"LongQuery": ("One query runs for more than 2 minutes.", "It holds back vacuum and may hold locks.",
    [(PSQL, ACT, "Who is it, and is it expected?")], "Ask the owner. Then `SELECT pg_cancel_backend(<pid>);`", "statement_timeout for each role."),
"BlockedSessions": ("Sessions wait for a lock.", "Those requests hang.",
    [(PSQL, "SELECT pid, pg_blocking_pids(pid) AS blocked_by, left(query, 60) AS query FROM pg_stat_activity WHERE cardinality(pg_blocking_pids(pid)) > 0;", "The pid that is in blocked_by but not blocked itself is the cause.")],
    "End the first blocker: `SELECT pg_terminate_backend(<pid>);`", "lock_timeout for migrations, short transactions."),
"IdleInTransaction": ("A transaction is open for more than a minute and does nothing.", "It keeps its locks and holds back vacuum.",
    [(PSQL, ACT, "state `idle in transaction`: which application?")], "`SELECT pg_terminate_backend(<pid>);`", "idle_in_transaction_session_timeout."),
"XidAgeHigh": ("Rows were not frozen for 500 million transactions.", "None yet. Near 2.1 billion PostgreSQL refuses writes.",
    [(PSQL, "SELECT relname, age(relfrozenxid) FROM pg_class WHERE relkind = 'r' ORDER BY 2 DESC LIMIT 5;", "Which tables?"), (PSQL, ACT, "An old transaction stops the freezing.")],
    "End the old transaction, then `VACUUM (FREEZE, VERBOSE) <table>;`", "Watch old transactions, slots and autovacuum."),
"TimescaleJobFailed": ("A background job failed its last run.", "Aggregates get old, or old data is not compressed or deleted.",
    [("the primary, as postgres, in psql in telemetry", "SELECT job_id, proc_name, err_message, finish_time FROM timescaledb_information.job_history WHERE NOT succeeded ORDER BY finish_time DESC LIMIT 5;", "The error text.")],
    "Fix the cause, then `CALL run_job(<job_id>);`", "None."),
"MetricQueryFails": ("A metric query on this server fails again and again.", "Its metric is missing, so every alert that needs it stays silent.",
    [("the server in the alert, as ec2-user", "sudo journalctl -u postgres_exporter --since -20min | grep ERROR", "The error names the query (namespace) and the reason, often a missing right.")],
    "Give the right with a new migration, or correct the query in `ansible/templates/queries.yml.j2`.", "`tests/permissions.sql` tries the rights of the user `monitor`."),
"TotalsWrong": ("Hourly totals differ from the raw readings for more than 2 hours.", "Dashboards and reports show too little energy. The raw readings are right, nothing is lost.",
    [(PSQL, "SELECT * FROM monitor.aggregate_gap() WHERE hours_wrong > 0 ORDER BY hours_wrong DESC LIMIT 20;", "Which devices? One whole site means it was offline and came back."),
     (PSQL, "SELECT job_id, hypertable_name, config ->> 'start_offset' AS looks_back, config ->> 'end_offset' AS up_to FROM timescaledb_information.jobs WHERE proc_name LIKE '%refresh%';", "Do the policies reach back far enough?")],
    "`CALL refresh_continuous_aggregate('telemetry.readings_5m', now() - interval '80 days', now() - interval '1 hour');`, then the same for `readings_1h`. **Never start further back than the raw readings go:** the totals before that would be deleted.", "Policies that look back as far as the raw readings are kept, less a margin."),
"DiskAlmostFull": ("A disk is more than 80% full.", "A full WAL disk stops the database.",
    [("the server in the alert, as ec2-user", "sudo du -xh --max-depth=2 / /pgdata /pgwal 2>/dev/null | sort -h | tail", "WAL, logs or data?"), ("the primary, as postgres, in psql", "SELECT slot_name, active, restart_lsn FROM pg_replication_slots;", "An inactive slot keeps WAL.")],
    "Remove the cause: the slot, the failed archiving, old logs. **Never delete files in pg_wal.** Or grow the disk.", "Limits on WAL and logs."),
"DiskFillsSoon": ("At this speed the disk is full within 4 hours.", "None yet.",
    [("the server in the alert, as ec2-user", "df -h", "Which disk?")], "Same as DiskAlmostFull, with more time.", "None."),
"RdsDiskLow": ("RDS has less than 4 GiB of disk left.", "RDS stops when the disk is full.",
    [("Mac, project folder", "scripts/play.sh replication-status.yml", "WAL kept for a slot is the usual cause.")], "Fix the subscriber, or raise `allocated_storage` in Terraform. It cannot be made smaller again.", "max_slot_wal_keep_size, already set to 4 GB."),
"WalArchiveFailing": ("PostgreSQL cannot send WAL to S3.", "A restore would miss everything since the last file. The WAL disk fills up.",
    [("the primary, as ec2-user", "sudo -u postgres pgbackrest --stanza=dbre-lab check", "The error: access, network or settings?"), (PSQL, "SELECT last_archived_time, last_failed_time, last_failed_wal FROM pg_stat_archiver;", "Failing since when?")],
    "Fix the cause. PostgreSQL sends the waiting files by itself.", "Run the check after every change to access rules or network."),
"BackupTooOld": ("No backup finished in 26 hours.", "A restore takes longer, because more WAL must be replayed.",
    [("the primary, as ec2-user", "sudo journalctl -u pg-backup -n 30 --no-pager", "Did it run, and on the primary?")], "`sudo systemctl start pg-backup`", "None."),
"CertificateEnds": ("A certificate ends within 30 days.", "After that every TLS connection to that server fails.",
    [("the server in the alert, as ec2-user", "sudo openssl x509 -noout -subject -enddate -in <file from the alert>", "Which one, and when?")],
    "On the Mac delete the `.san` file of that server in `.lab/pki`, then run `scripts/make-pki.sh` and the playbooks again.", "None."),
"TelemetryStale": ("The newest reading is more than a minute old.", "Dashboards show old data.",
    [("ops1, as ec2-user", "sudo journalctl -u simulator-live -n 20 --no-pager", "Feed stopped, or refused by the database?")], "`sudo systemctl start simulator-live`. After a restart of ops1 run `monitoring.yml` again.", "None."),
"WriteErrorBudgetBurn": ("Writes fail so often that a month's error budget would be gone in 2 days.", "Users notice.",
    [(*PCTL, "Failover or missing primary?"), ("ops1, as ec2-user", "sudo journalctl -u lab-canary -n 20 --no-pager", "The error that clients see.")], "Follow the alert that names the cause.", "Stop risky changes while the budget is low."),
"WritesSlow": ("More than 5% of writes took longer than 50 ms.", "Applications feel slow.",
    [(PSQL, "SELECT wait_event_type, wait_event, count(*) FROM pg_stat_activity WHERE state = 'active' GROUP BY 1, 2 ORDER BY 3 DESC;", "`SyncRep`: the standby is slow. `WALWrite` or `WALSync`: the disk. `Lock`: see BlockedSessions.")],
    "Fix the slow part. Do not turn off synchronous replication to be faster.", "None."),
"MonitoringDown": ("CloudWatch got no sign of life from Prometheus for 3 minutes.", "All other alerts are blind.",
    [("mon1, as ec2-user", "sudo systemctl status prometheus alertmanager grafana-server", "Which one is down? Full disk?")], "`sudo systemctl start prometheus`", "This alarm runs outside mon1 on purpose. Its CloudWatch name is dbre-lab-monitoring-down."),
}
out = ROOT / "docs/runbooks"
out.mkdir(exist_ok=True)
for name, (means, impact, looks, fix, prevent) in R.items():
    text = f"# {name}\n\n**What it means:** {means}\n\n**Impact:** {impact}\n\n## Look\n"
    for i, (where, command, look) in enumerate(looks, 1):
        text += f"\n{i}. On **{where}**:\n\n```\n{command}\n```\n\n   {look}\n"
    text += f"\n## Fix\n\n{fix}\n"
    if prevent != "None.":
        text += f"\n## So it does not come back\n\n{prevent}\n"
    (out / f"{name}.md").write_text(text)
alerts = set(re.findall(r"alert: (\w+)", (ROOT / "monitoring/rules.yml.j2").read_text()))
missing = alerts - set(R)
print(f"{len(R)} runbooks, {len(alerts)} alert rules, without runbook: {sorted(missing) or 'none'}")
raise SystemExit(bool(missing))
