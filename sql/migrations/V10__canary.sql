-- One row that ops1 rewrites every second, to measure if and how fast the database takes writes.
CREATE SCHEMA monitor;
CREATE TABLE monitor.canary (id smallint PRIMARY KEY, ts timestamptz NOT NULL) WITH (fillfactor = 10);
GRANT USAGE ON SCHEMA monitor TO canary;
GRANT SELECT, INSERT, UPDATE ON monitor.canary TO canary;
-- The exporter reads how far the telemetry has come, not the readings.
GRANT USAGE ON SCHEMA telemetry TO monitor;
GRANT SELECT ON telemetry.ingest_checkpoint TO monitor;
