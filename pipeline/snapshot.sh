#!/bin/bash
# Prints the schema of "telemetry" as text, in the same form on every server, so two of them can be compared.
# pg_dump does not show TimescaleDB's settings and jobs, so they are added. Names with counters are made equal.
set -euo pipefail
cd /
as() { if [ "$(id -un)" = postgres ]; then "$@"; else sudo -u postgres "$@"; fi; }
as pg_dump -d telemetry --schema-only -n app -n telemetry -n monitor |
  sed -E '/^(\\(un)?restrict|--|SET |SELECT pg_catalog.set_config)/d; /^$/d; s/_materialized_hypertable_[0-9]+/_materialized_hypertable_N/g'
as psql -XAt -v ON_ERROR_STOP=1 -d telemetry <<'S'
SELECT format('JOB %s ON %s EVERY %s ACTIVE %s %s', proc_name, hypertable_name, schedule_interval, scheduled, config - 'hypertable_id' - 'mat_hypertable_id')
FROM timescaledb_information.jobs WHERE hypertable_schema = 'telemetry' ORDER BY 1;
SELECT format('HYPERTABLE %s BY %s EVERY %s', hypertable_name, column_name, time_interval) FROM timescaledb_information.dimensions WHERE hypertable_schema = 'telemetry' ORDER BY 1;
SELECT format('COLUMNSTORE %s SEGMENT %s ORDER %s', hypertable, segmentby, orderby) FROM timescaledb_information.hypertable_columnstore_settings ORDER BY 1;
SELECT format('AGGREGATE %s MATERIALIZED ONLY %s', view_name, materialized_only) FROM timescaledb_information.continuous_aggregates ORDER BY 1;
SELECT format('ROLE %s %s', rolname, rolconfig) FROM pg_roles WHERE rolname IN ('migrator', 'simulator', 'dashboard_ro', 'monitor', 'canary', 'live_feed') ORDER BY 1;
S
