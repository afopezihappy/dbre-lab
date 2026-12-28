-- Run once as postgres in the database "telemetry". Safe to run again.
-- Passwords are set separately and never appear in a file.
DO $$
DECLARE r text;
BEGIN
  FOREACH r IN ARRAY ARRAY['migrator', 'simulator', 'dashboard_ro', 'monitor', 'canary', 'live_feed'] LOOP
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('CREATE ROLE %I LOGIN', r);
    END IF;
  END LOOP;
END $$;
GRANT pg_monitor TO monitor;
ALTER ROLE monitor SET statement_timeout = '10s';
-- Asking for the size of a locked table waits for the lock. Without this limit one locked table stops all metrics.
ALTER ROLE monitor SET lock_timeout = '500ms';
-- The live feed has a login of its own, because simulator.yml sets a new simulator password on every run.
GRANT simulator TO live_feed;
ALTER ROLE live_feed SET statement_timeout = '60s';
ALTER ROLE canary SET statement_timeout = '5s';
ALTER ROLE dashboard_ro SET default_transaction_read_only = on;
ALTER ROLE dashboard_ro SET statement_timeout = '30s';
ALTER ROLE simulator SET statement_timeout = '60s';
-- While a migration waits for a lock, all writers wait behind it. So it gives up quickly and schema.yml tries again.
-- It was 5s. The pipeline measured that a harmless new column then stopped the devices for 5 seconds.
ALTER ROLE migrator SET lock_timeout = '500ms';
CREATE EXTENSION IF NOT EXISTS timescaledb;
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
CREATE EXTENSION IF NOT EXISTS btree_gist;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE CONNECT ON DATABASE telemetry FROM PUBLIC;
GRANT CONNECT ON DATABASE telemetry TO simulator, dashboard_ro, monitor, canary, live_feed;
GRANT CONNECT, CREATE ON DATABASE telemetry TO migrator;
