-- Late and repeated readings on a compressed day, and overlapping outages. Changes nothing (ROLLBACK).
\set ON_ERROR_STOP on
\pset footer off
BEGIN;
SELECT ts AS old_ts FROM telemetry.readings WHERE device_id = 42 AND ts < now() - INTERVAL '15 days' ORDER BY ts LIMIT 1 \gset
\echo '1. That day is compressed'
SELECT c.is_compressed FROM timescaledb_information.chunks c
WHERE hypertable_name = 'readings' AND :'old_ts'::timestamptz >= range_start AND :'old_ts'::timestamptz < range_end;
CREATE TEMP TABLE again AS SELECT * FROM telemetry.readings WHERE device_id = 42 AND ts = :'old_ts';
\echo '2. Same reading again: must store 0'
WITH i AS (INSERT INTO telemetry.readings SELECT * FROM again ON CONFLICT DO NOTHING RETURNING 1) SELECT count(*) AS stored FROM i;
\echo '3. Late reading, one second off: must store 1'
UPDATE again SET ts = ts + INTERVAL '1 second';
WITH i AS (INSERT INTO telemetry.readings SELECT * FROM again ON CONFLICT DO NOTHING RETURNING 1) SELECT count(*) AS stored FROM i;
\echo '4. Overlapping outage for one device: must be refused'
DO $$
BEGIN
  INSERT INTO app.outages (device_id, during, reason) VALUES (1, '[2026-12-01,2026-12-02)', 'first');
  INSERT INTO app.outages (device_id, during, reason) VALUES (1, '[2026-12-02,2026-12-03)', 'next to it, allowed');
  INSERT INTO app.outages (device_id, during, reason) VALUES (2, '[2026-12-01,2026-12-02)', 'other device, allowed');
  BEGIN
    INSERT INTO app.outages (device_id, during, reason) VALUES (1, '[2026-12-01 12:00,2026-12-01 13:00)', 'overlap');
    RAISE EXCEPTION 'FAIL: overlap was accepted';
  EXCEPTION WHEN exclusion_violation THEN RAISE NOTICE 'PASS: overlap refused';
  END;
END $$;
ROLLBACK;
