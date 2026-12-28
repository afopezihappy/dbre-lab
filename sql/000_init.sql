-- Phase 1 bootstrap. Safe to run more than once.
-- Run through the HAProxy endpoint so it always lands on the primary:
--   make init

SELECT format('CREATE ROLE drill LOGIN PASSWORD %L CONNECTION LIMIT 5', :'drill_password')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'drill')
\gexec

SELECT 'CREATE DATABASE telemetry'
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = 'telemetry')
\gexec

\connect telemetry

-- Proves the TimescaleDB community build is installed and preloaded.
CREATE EXTENSION IF NOT EXISTS timescaledb;
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

REVOKE CREATE ON SCHEMA public FROM PUBLIC;

CREATE SCHEMA IF NOT EXISTS drill;

-- One row per acknowledged write made by the failover drill.
CREATE TABLE IF NOT EXISTS drill.writes (
    run_id     uuid        NOT NULL,
    seq        bigint      NOT NULL,
    written_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (run_id, seq)
);

-- Least privilege: the drill role can insert and read its own table, nothing else.
GRANT USAGE ON SCHEMA drill TO drill;
GRANT INSERT, SELECT ON drill.writes TO drill;
