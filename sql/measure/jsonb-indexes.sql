-- Finds faults in the JSONB status with no index, a GIN index and a partial index.
-- Works on a copy of the newest 7 days, which it removes at the end.
\set ON_ERROR_STOP on
\pset footer off
SET max_parallel_workers_per_gather = 0;
SET maintenance_work_mem = '256MB';
CREATE SCHEMA jsonb_test;
CREATE TABLE jsonb_test.r AS SELECT ts, device_id, status FROM telemetry.readings
  WHERE ts >= date_trunc('day', now()) - INTERVAL '7 days' AND ts < date_trunc('day', now());
CREATE TABLE jsonb_test.new AS SELECT ts + INTERVAL '1 year' AS ts, device_id, status FROM jsonb_test.r LIMIT 100000;
CREATE TABLE jsonb_test.result (n int, choice text, find_ms numeric, rows_found int, index_size text, add_100k_rows_ms numeric);
VACUUM ANALYZE jsonb_test.r;
CREATE PROCEDURE jsonb_test.measure(num int, choice text, ddl text, query text) LANGUAGE plpgsql AS $$
DECLARE t timestamptz; f numeric[] := '{}'; w numeric[] := '{}'; found int; size text := '-';
BEGIN
  IF ddl <> '' THEN EXECUTE ddl; size := pg_size_pretty(pg_relation_size('jsonb_test.i')); END IF;
  EXECUTE 'ANALYZE jsonb_test.r';
  FOR i IN 1..5 LOOP
    t := clock_timestamp(); EXECUTE query INTO found;
    f := f || round(extract(epoch FROM clock_timestamp() - t) * 1000, 1);
  END LOOP;
  FOR i IN 1..3 LOOP
    BEGIN
      t := clock_timestamp(); INSERT INTO jsonb_test.r SELECT * FROM jsonb_test.new;
      w := w || round(extract(epoch FROM clock_timestamp() - t) * 1000);
      RAISE EXCEPTION 'undo' USING ERRCODE = 'ZZ999';
    EXCEPTION WHEN SQLSTATE 'ZZ999' THEN NULL;
    END;
  END LOOP;
  INSERT INTO jsonb_test.result VALUES (num, choice, (SELECT percentile_disc(0.5) WITHIN GROUP (ORDER BY x) FROM unnest(f) x),
    found, size, (SELECT percentile_disc(0.5) WITHIN GROUP (ORDER BY x) FROM unnest(w) x));
  DROP INDEX IF EXISTS jsonb_test.i;
END $$;
CALL jsonb_test.measure(1, 'no index', '', $q$SELECT count(*) FROM jsonb_test.r WHERE status @> '{"fault": "insulation"}'$q$);
CALL jsonb_test.measure(2, 'GIN, default', 'CREATE INDEX i ON jsonb_test.r USING gin (status)', $q$SELECT count(*) FROM jsonb_test.r WHERE status @> '{"fault": "insulation"}'$q$);
CALL jsonb_test.measure(3, 'GIN, jsonb_path_ops', 'CREATE INDEX i ON jsonb_test.r USING gin (status jsonb_path_ops)', $q$SELECT count(*) FROM jsonb_test.r WHERE status @> '{"fault": "insulation"}'$q$);
CALL jsonb_test.measure(4, 'partial B-tree, faults only', $q$CREATE INDEX i ON jsonb_test.r ((status ->> 'fault'), ts) WHERE status ? 'fault'$q$, $q$SELECT count(*) FROM jsonb_test.r WHERE status ? 'fault' AND status ->> 'fault' = 'insulation'$q$);
SELECT count(*) AS rows_searched, pg_size_pretty(pg_relation_size('jsonb_test.r')) AS table_size FROM jsonb_test.r;
SELECT choice, find_ms, rows_found, index_size, add_100k_rows_ms FROM jsonb_test.result ORDER BY n;
DROP SCHEMA jsonb_test CASCADE;
