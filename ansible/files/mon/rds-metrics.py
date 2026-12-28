#!/usr/bin/python3
"""CPU, memory and disk of RDS exist only in CloudWatch. A timer on ops1 copies them for Prometheus."""
import json
import os
import subprocess
import time

NAMES = {"CPUUtilization": "cpu_percent", "FreeStorageSpace": "disk_free_bytes", "FreeableMemory": "memory_free_bytes",
         "ReadIOPS": "read_iops", "WriteIOPS": "write_iops", "OldestReplicationSlotLag": "slot_lag_bytes"}
OUT = "/var/lib/node_exporter/rds.prom"
queries = [{"Id": f"m{i}", "MetricStat": {"Period": 60, "Stat": "Average", "Metric": {
    "Namespace": "AWS/RDS", "MetricName": n, "Dimensions": [{"Name": "DBInstanceIdentifier", "Value": "dbre-lab-app"}]}}}
    for i, n in enumerate(NAMES)]
now = int(time.time())
answer = json.loads(subprocess.run(
    ["aws", "cloudwatch", "get-metric-data", "--region", "us-east-1", "--output", "json", "--start-time", str(now - 600),
     "--end-time", str(now), "--metric-data-queries", json.dumps(queries)], check=True, capture_output=True, text=True).stdout)
values = {r["Id"]: r["Values"][0] for r in answer["MetricDataResults"] if r["Values"]}  # newest first
with open(OUT + ".tmp", "w") as f:
    for i, name in enumerate(NAMES.values()):
        if f"m{i}" in values:
            f.write(f"lab_rds_{name} {values[f'm{i}']}\n")
    f.write(f"lab_rds_metrics_read_seconds {now}\n")
os.chmod(OUT + ".tmp", 0o644)
os.replace(OUT + ".tmp", OUT)
