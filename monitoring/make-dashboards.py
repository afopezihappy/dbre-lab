#!/usr/bin/env python3
"""Writes the six Grafana dashboards. Change this file, not the JSON:  python3 monitoring/make-dashboards.py

Layout and row order follow the owner's enterprise dashboard: critical metrics, server, state,
performance, hygiene, replication, locks, indexes, I/O. Rates over a window replace lifetime ratios.
"""
import json
import pathlib

OUT = pathlib.Path(__file__).with_name("dashboards")
SOURCE = {"type": "prometheus", "uid": "prometheus"}
OK_IS_1 = [{"type": "value", "options": {"0": {"text": "NO", "color": "red"}, "1": {"text": "YES", "color": "green"}}}]


def panel(kind, title, queries, w=6, h=7, unit="short", limits=None, note="", **more):
    """queries: text, or a list of (query, legend). limits: (yellow, red), a falling pair means low is bad."""
    if isinstance(queries, str):
        queries = [(queries, "")]
    steps = [{"color": "green", "value": None}]
    if limits:
        low, high = limits
        if low < high:
            steps += [{"color": "yellow", "value": low}, {"color": "red", "value": high}]
        else:
            steps = [{"color": "red", "value": None}, {"color": "yellow", "value": high}, {"color": "green", "value": low}]
    defaults = {"unit": unit, "thresholds": {"mode": "absolute", "steps": steps}, "color": {"mode": "thresholds"}}
    options = {}
    if kind == "timeseries":
        defaults["color"] = {"mode": "palette-classic"}
        defaults["custom"] = {"lineWidth": 2, "fillOpacity": 8, "showPoints": "never", "spanNulls": False}
        defaults["min"] = 0
        options = {"legend": {"displayMode": "list", "placement": "bottom"}, "tooltip": {"mode": "multi"}}
    elif kind in ("stat", "gauge", "bargauge"):
        options = {"reduceOptions": {"calcs": ["lastNotNull"], "values": False}}
        if kind == "stat":
            options |= {"colorMode": "value", "graphMode": "none", "textMode": more.pop("text", "auto")}
        if kind == "bargauge":
            options |= {"orientation": "horizontal", "displayMode": "basic"}
            defaults["min"] = 0
        if kind == "gauge":
            defaults |= {"min": 0, "max": 100}
    defaults |= more.pop("defaults", {})
    p = {"type": kind, "title": title, "description": note, "datasource": SOURCE, "gridPos": {"w": w, "h": h},
         "fieldConfig": {"defaults": defaults, "overrides": []}, "options": options,
         "targets": [{"refId": chr(65 + i), "datasource": SOURCE, "expr": q, "legendFormat": legend,
                      "instant": kind != "timeseries", "format": "table" if kind == "table" else "time_series"}
                     for i, (q, legend) in enumerate(queries)]}
    if kind == "table":
        hide = {n: True for n in ("Time", "__name__", "job", "database", "instance") if n not in more.get("keep", ())}
        p["transformations"] = [{"id": "merge", "options": {}},
                                {"id": "organize", "options": {"excludeByName": hide, "renameByName": more.get("names", {})}}]
    return p


def stat(*a, **k): return panel("stat", *a, **{"w": 4, "h": 5} | k)
def gauge(*a, **k): return panel("gauge", *a, **{"w": 4, "h": 6, "unit": "percent"} | k)
def lines(*a, **k): return panel("timeseries", *a, **{"w": 8, "h": 8} | k)
def bars(*a, **k): return panel("bargauge", *a, **{"w": 12, "h": 8} | k)
def table(*a, **k): return panel("table", *a, **{"w": 24, "h": 8} | k)


def dashboard(number, name, title, rows, variables=()):
    panels, y, ident = [], 0, 1
    for row, content in rows:
        panels.append({"type": "row", "title": row, "collapsed": False, "id": ident, "gridPos": {"x": 0, "y": y, "w": 24, "h": 1}, "panels": []})
        ident, y, x, tall = ident + 1, y + 1, 0, 0
        for p in content:
            g = p["gridPos"]
            if x + g["w"] > 24:
                x, y, tall = 0, y + tall, 0
            g |= {"x": x, "y": y}
            p["id"], ident = ident, ident + 1
            x, tall = x + g["w"], max(tall, g["h"])
            panels.append(p)
        y += tall
    doc = {"uid": f"lab-{name}", "title": f"{number}. {title}", "tags": ["dbre-lab"], "schemaVersion": 39, "refresh": "15s",
           "time": {"from": "now-1h", "to": "now"}, "timezone": "utc", "editable": False, "graphTooltip": 1, "panels": panels,
           "links": [{"type": "dashboards", "tags": ["dbre-lab"], "title": "Dashboards", "asDropdown": True, "keepTime": True}],
           "templating": {"list": [{"type": "query", "name": n, "label": n, "datasource": SOURCE, "refresh": 2, "sort": 1, "regex": r,
                                    "query": {"query": q, "refId": n}, "definition": q} for n, q, r in variables]}}
    (OUT / f"{number}-{name}.json").write_text(json.dumps(doc, indent=1) + "\n")


def rds(q):  # only when RDS is the chosen server
    return f'(({q}) and on() pg_up{{instance="$Server",database="rds"}})'


S = 'instance="$Server"'
D = S + ',datname="$Database"'
FIRING = 'count(ALERTS{alertstate="firing"}) or vector(0)'

dashboard(1, "fleet", "Fleet overview", [
    ("Now", [
        stat("Alerts firing", FIRING, limits=(1, 3)),
        stat("Primary", [("patroni_primary == 1", "{{instance}}")], text="name", defaults={"color": {"mode": "fixed", "fixedColor": "green"}}, note="The server that accepts writes"),
        stat("Databases up", "sum(pg_up)", limits=(4, 3), note="3 cluster servers and RDS"),
        stat("Servers up", 'sum(up{job="node"})', limits=(8, 7)),
        stat("Last backup, age", "time() - max(lab_backup_end_seconds)", unit="s", limits=(90000, 93600)),
        stat("Newest reading, age", "max(lab_telemetry_newest_age_seconds)", unit="s", limits=(30, 60)),
    ]),
    ("Each database", [
        table("Role and state", [('max by (instance) (pg_up)', ""), ('max by (instance) (patroni_primary) or 0 * max by (instance) (pg_up{database="rds"}) + 1', ""),
                                 ("max by (instance) (lab_activity_connections)", ""), ("max by (instance) (100 * lab_activity_connections / lab_activity_max_connections)", ""),
                                 ("sum by (instance) (rate(pg_stat_database_xact_commit[5m]))", "")], keep=("instance",), h=6,
              names={"Value #A": "Up", "Value #B": "Accepts writes", "Value #C": "Connections", "Value #D": "% of limit", "Value #E": "Transactions/s"}, defaults={"decimals": 0}),
        lines("Transactions per second", [("sum by (instance) (rate(pg_stat_database_xact_commit[5m]))", "{{instance}}")], w=12),
        lines("Connections", [("lab_activity_connections", "{{instance}}")], w=12),
        lines("Replica behind the primary", [("lab_replica_behind_bytes", "{{replica}}")], w=12, unit="bytes"),
        lines("CPU", [('100 - 100 * avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m]))', "{{instance}}"), ("lab_rds_cpu_percent", "rds")], w=12, unit="percent"),
    ]),
    ("Alerts in the last hour", [
        table("Which alerts fired", 'sort_desc(sum by (alertname, severity) (count_over_time(ALERTS{alertstate="firing"}[1h]))) or label_replace(vector(0), "alertname", "none", "", "")',
              names={"Value": "Samples"}),
    ]),
])

dashboard(2, "postgres", "PostgreSQL detail", [
    ("Critical metrics", [
        gauge("XID wraparound", f"100 * max(lab_xid_age{{{S}}}) / 2147483648", limits=(25, 50), note="Share of the hard limit of about 2.1 billion transactions"),
        gauge("Connections used", f"100 * lab_activity_connections{{{S}}} / lab_activity_max_connections{{{S}}}", limits=(60, 80), note="All databases together"),
        gauge("Cache hits, 5 min", f"100 * sum(rate(pg_stat_database_blks_hit{{{S}}}[5m])) / (sum(rate(pg_stat_database_blks_hit{{{S}}}[5m])) + sum(rate(pg_stat_database_blks_read{{{S}}}[5m])))", limits=(95, 85)),
        stat("Database size", f"pg_database_size_bytes{{{D}}}", unit="bytes", h=6),
        stat("Longest query", f"lab_activity_longest_query_seconds{{{S}}}", unit="s", limits=(60, 120), h=6),
        stat("Blocked sessions", f"lab_activity_blocked{{{S}}}", limits=(1, 5), h=6),
    ]),
    ("Server", [
        gauge("CPU", f'100 - 100 * avg(rate(node_cpu_seconds_total{{mode="idle",{S}}}[5m])) or ' + rds("lab_rds_cpu_percent"), limits=(70, 90)),
        gauge("Memory", f"100 * (1 - node_memory_MemAvailable_bytes{{{S}}} / node_memory_MemTotal_bytes{{{S}}}) or " + rds("100 * (1 - lab_rds_memory_free_bytes / (4 * 1024^3))"), limits=(80, 90)),
        gauge("Fullest disk", f'max(100 * (1 - node_filesystem_avail_bytes{{fstype="xfs",{S}}} / node_filesystem_size_bytes)) or ' + rds("100 * (1 - lab_rds_disk_free_bytes / (20 * 1024^3))"), limits=(60, 80)),
        lines("Disk operations per second", [(f"sum(rate(node_disk_reads_completed_total{{{S}}}[5m])) or " + rds("lab_rds_read_iops"), "read"),
                                             (f"sum(rate(node_disk_writes_completed_total{{{S}}}[5m])) or " + rds("lab_rds_write_iops"), "write")], w=12, h=6, unit="iops"),
    ]),
    ("State", [
        lines("Connections by state", [(f"sum by (state) (pg_stat_activity_count{{{D}}})", "{{state}}")]),
        lines("Rows changed per second", [(f"rate(pg_stat_database_tup_{k}{{{D}}}[5m])", k) for k in ("inserted", "updated", "deleted")]),
        lines("Transactions per second", [(f"rate(pg_stat_database_xact_{k}{{{D}}}[5m])", k) for k in ("commit", "rollback")]),
    ]),
    ("Performance", [
        table("Statements by total time", f"sort_desc(sum by (statement) (lab_statements_seconds_total{{{S}}}))", w=14, names={"Value": "Seconds", "statement": "Statement"},
              note="Only data commands. pg_stat_statements also keeps ALTER ROLE texts, which can hold a password"),
        lines("Temporary files", [(f"rate(pg_stat_database_temp_bytes{{{D}}}[5m])", "bytes per second")], w=10, unit="Bps"),
        lines("Checkpoints per hour", [(f"3600 * rate(pg_stat_bgwriter_checkpoints_{k}_total{{{S}}}[15m])", n) for k, n in (("timed", "on schedule"), ("req", "forced"))], w=12),
        lines("Index and sequential scans per second", [(f"sum(rate(pg_stat_user_tables_{k}_scan{{{D}}}[5m]))", n) for k, n in (("idx", "index"), ("seq", "sequential"))], w=12),
    ]),
    ("Hygiene", [
        lines("Dead rows, top 5 tables", [(f"topk(5, pg_stat_user_tables_n_dead_tup{{{D}}})", "{{relname}}")]),
        lines("Transaction age", [(f"lab_xid_age{{{S}}}", "{{exported_database}}")], note="Freezing brings it down"),
        bars("Largest tables", [(f"topk(8, pg_stat_user_tables_table_size_bytes{{{D}}})", "{{relname}}")], w=8, unit="bytes"),
    ]),
    ("Locks", [
        lines("Locks by mode", [(f"pg_locks_count{{{D}}}", "{{mode}}")], w=12),
        lines("Waiting sessions and idle transactions", [(f"lab_activity_blocked{{{S}}}", "blocked sessions"), (f"lab_activity_longest_idle_in_transaction_seconds{{{S}}}", "longest idle transaction, seconds")], w=12),
    ]),
    ("Indexes", [
        stat("Never used", f"lab_index_unused{{{S}}}", w=8, note="Not unique and never scanned on this server. Check the replicas before dropping one"),
        stat("Invalid", f"lab_index_invalid{{{S}}}", w=8, limits=(1, 2)),
        stat("Size of all indexes", f"lab_index_bytes{{{S}}}", w=8, unit="bytes"),
    ]),
    ("I/O", [
        lines("Blocks from disk and from memory", [(f"rate(pg_stat_database_blks_read{{{D}}}[5m])", "disk"), (f"rate(pg_stat_database_blks_hit{{{D}}}[5m])", "memory")], w=12),
        lines("Tables that read most from disk", [(f"topk(5, rate(pg_statio_user_tables_heap_blocks_read{{{D}}}[5m]))", "{{relname}}")], w=12),
    ]),
], [("Server", "label_values(pg_up, instance)", ""), ("Database", 'label_values(pg_database_size_bytes{instance="$Server"}, datname)', "/^(telemetry|app)$/")])

dashboard(3, "ha", "High availability and replication", [
    ("Who is primary", [
        stat("Primary", [("patroni_primary == 1", "{{instance}}")], text="name", defaults={"color": {"mode": "fixed", "fixedColor": "green"}}),
        stat("Synchronous standby", [("patroni_sync_standby == 1", "{{instance}}")], text="name", defaults={"color": {"mode": "fixed", "fixedColor": "green"}}, note="Has every confirmed write"),
        stat("Timeline", "max(patroni_postgres_timeline)", note="Goes up by one at each change of the primary"),
        stat("etcd members", 'sum(up{job="etcd"})', limits=(3, 2), note="2 of 3 are needed"),
        stat("etcd has a leader", "min(etcd_server_has_leader)", defaults={"mappings": OK_IS_1}),
        stat("PgBouncer up", "sum(pgbouncer_up)", limits=(3, 2)),
        lines("Primary over time", [("patroni_primary", "{{instance}}")], w=12),
        lines("etcd disk sync, slowest 1%", [("histogram_quantile(0.99, sum by (le, instance) (rate(etcd_disk_wal_fsync_duration_seconds_bucket[5m])))", "{{instance}}")], w=12, unit="s"),
    ]),
    ("Replicas of the cluster", [
        lines("Behind, bytes", [("lab_replica_behind_bytes", "{{replica}}")], w=12, unit="bytes"),
        lines("Behind, time", [("lab_replica_behind_seconds", "{{replica}}")], w=12, unit="s"),
    ]),
    ("From RDS to the cluster", [
        stat("Subscription running", "max(lab_subscription_running)", w=6, defaults={"mappings": OK_IS_1}),
        stat("Slot in use", 'max(lab_slot_active{slot_type="logical"})', w=6, defaults={"mappings": OK_IS_1}),
        stat("Slot still usable", '1 - max(lab_slot_lost{slot_type="logical"})', w=6, defaults={"mappings": OK_IS_1}, note="NO means the copy must be rebuilt"),
        stat("Failed changes", "max(lab_subscription_errors_total)", w=6, note="Does not count a lost slot"),
        lines("WAL kept for each slot", [("lab_slot_kept_bytes", "{{instance}} {{slot_name}}")], w=12, unit="bytes", note="The logical slot on RDS is dropped at 4 GiB"),
        lines("Last message from RDS, age", [("lab_subscription_last_message_age_seconds", "{{subscription}}")], w=12, unit="s"),
    ]),
    ("Connection pool", [
        lines("Clients", [("sum by (instance) (pgbouncer_pools_client_active_connections)", "{{instance}} active"), ("sum by (instance) (pgbouncer_pools_client_waiting_connections)", "{{instance}} waiting")], w=12),
        lines("Longest wait for a connection", [("max by (instance) (pgbouncer_pools_client_maxwait_seconds)", "{{instance}}")], w=12, unit="s"),
    ]),
])

dashboard(4, "telemetry", "TimescaleDB and telemetry", [
    ("Arriving now", [
        stat("Readings per second", "sum(rate(lab_telemetry_stored_total[5m]))", defaults={"decimals": 1}),
        stat("Duplicates dropped", "100 * (1 - sum(rate(lab_telemetry_stored_total[5m])) / sum(rate(lab_telemetry_received_total[5m])))", unit="percent", defaults={"decimals": 1}, note="The feed sends about 5% twice on purpose"),
        stat("Newest reading, age", "max(lab_telemetry_newest_age_seconds)", unit="s", limits=(30, 60)),
        stat("Quiet devices", "max(lab_telemetry_quiet_devices)", note="No reading for a minute. About 2% are switched off on purpose at times"),
        stat("Chunks", "sum(lab_chunks_total)"),
        stat("Compressed chunks", "sum(lab_chunks_compressed)"),
        lines("Received and stored per second", [("sum(rate(lab_telemetry_received_total[5m]))", "received"), ("sum(rate(lab_telemetry_stored_total[5m]))", "stored")], w=12),
        lines("Age of the newest reading", [("max(lab_telemetry_newest_age_seconds)", "age")], w=12, unit="s"),
    ]),
    ("Storage", [
        stat("Hypertable size", "sum(lab_chunks_bytes)", w=6, unit="bytes"),
        stat("Compressed days, before", "sum(lab_chunks_before_bytes)", w=6, unit="bytes"),
        stat("Compressed days, after", "sum(lab_chunks_after_bytes)", w=6, unit="bytes"),
        stat("Times smaller", "sum(lab_chunks_before_bytes) / sum(lab_chunks_after_bytes)", w=6, defaults={"decimals": 1}),
    ]),
    ("Background jobs and aggregates", [
        stat("Hourly totals that are wrong", "max(lab_totals_hours_wrong)", w=24, h=4, note="Compared with the raw readings of 80 days, every 5 minutes. Late readings that the refresh never picked up"),
        lines("Aggregates behind now", [("lab_aggregate_behind_seconds", "{{name}}")], w=12, unit="s", note="Normal: a few minutes for 5m, one to two hours for 1h"),
        bars("Last success of each job, age", [("lab_job_success_age_seconds >= 0", "{{exported_job}} {{name}}")], w=12, unit="s"),
        table("Jobs", [("max by (exported_job, name) (lab_job_failed) >= 0", ""), ("max by (exported_job, name) (lab_job_failures_total) >= 0", ""), ("max by (exported_job, name) (lab_job_runs_total) >= 0", "")],
              names={"exported_job": "Job", "name": "On", "Value #A": "Last run failed", "Value #B": "Failures", "Value #C": "Runs"}),
    ]),
])

dashboard(5, "backup", "Backup and recovery", [
    ("Backups", [
        stat("Last backup, age", "time() - max(lab_backup_end_seconds)", unit="s", limits=(90000, 93600)),
        stat("Last full, age", 'time() - max(lab_backup_end_seconds{type="full"})', unit="s", limits=(691200, 777600)),
        stat("Backup area healthy", "min(lab_backup_ok)", defaults={"mappings": OK_IS_1}),
        stat("Backups kept", "max(lab_backups_kept)"),
        stat("Database size", 'max(lab_backup_database_bytes{type="full"})', unit="bytes"),
        stat("Stored in S3", 'max(lab_backup_stored_bytes{type="full"})', unit="bytes", note="Size of the last full backup"),
    ]),
    ("WAL to S3", [
        lines("Files sent per minute", [('60 * rate(pg_stat_archiver_archived_count{database="cluster"}[5m]) and on(instance) patroni_primary == 1', "{{instance}}")]),
        lines("Failed tries, 5 min", [('increase(pg_stat_archiver_failed_count{database="cluster"}[5m])', "{{instance}}")]),
        lines("Since the last file was sent", [('pg_stat_archiver_last_archive_age{database="cluster"} and on(instance) patroni_primary == 1', "{{instance}}")], unit="s", note="If all servers were lost now, about this much would be missing"),
    ]),
    ("Recovery drills, measured", [
        bars("Time to recover", [("sort_desc(lab_drill_rto_seconds)", "{{drill}}")], unit="s"),
        bars("Data lost", [("sort_desc(lab_drill_rpo_seconds)", "{{drill}}")], unit="s"),
    ]),
    ("Certificates", [
        table("Days left, soonest first", "sort((lab_cert_end_seconds - time()) / 86400)", keep=("instance",), names={"Value": "Days left", "instance": "Server", "file": "File"}, defaults={"decimals": 0}),
    ]),
])

AVAILABLE = "100 * sum(increase(canary_good_seconds_total[{0}])) / sum(increase(canary_seconds_total[{0}]))"
FAST = '100 * sum(increase(canary_latency_seconds_bucket{{le="0.05"}}[{0}])) / sum(increase(canary_latency_seconds_count[{0}]))'
FRESH = "100 * avg_over_time(slo:fresh:bool[{0}])"
dashboard(6, "slo", "Service levels", [
    ("Goals, seen by a client that writes one row a second", [
        gauge("Writes work, 24 h (goal 99.9%)", AVAILABLE.format("24h"), w=8, limits=(99.9, 99), defaults={"min": 98, "decimals": 3}),
        gauge("Writes within 50 ms, 24 h (goal 99%)", FAST.format("24h"), w=8, limits=(99, 95), defaults={"min": 90, "decimals": 2}),
        gauge("Data younger than 30 s, 24 h (goal 99%)", FRESH.format("24h"), w=8, limits=(99, 95), defaults={"min": 90, "decimals": 2}),
    ]),
    ("Error budget", [
        stat("Bad seconds, 24 h", "sum(increase(canary_seconds_total[24h])) - sum(increase(canary_good_seconds_total[24h]))", w=8, unit="s", limits=(43, 86), defaults={"decimals": 0}),
        stat("Budget for 30 days", "vector(30 * 86400 * 0.001)", w=8, unit="s", note="0.1% of 30 days, about 43 minutes"),
        stat("Budget left, 30 days", "100 * (1 - (sum(increase(canary_seconds_total[30d])) - sum(increase(canary_good_seconds_total[30d]))) / (30 * 86400 * 0.001))", w=8, unit="percent", limits=(50, 10), note="Counts from the start of monitoring. Drills use the budget too"),
    ]),
    ("Over time", [
        lines("Bad seconds, share of 5 min", [("100 * slo:write_bad:ratio5m", "bad")], unit="percent"),
        lines("Write time", [(f"histogram_quantile({q}, sum by (le) (rate(canary_latency_seconds_bucket[5m])))", n) for q, n in ((0.5, "half"), (0.95, "95%"), (0.99, "99%"))], unit="s"),
        lines("Data is fresh", [("slo:fresh:bool", "1 = yes")]),
    ]),
])
print("written:", *sorted(p.name for p in OUT.glob("*.json")))
