-- Storage and dashboard speed. Run as postgres in "telemetry" on the primary, after a backfill.
-- Query times are the middle one of 5 runs.
\set ON_ERROR_STOP on
\pset footer off
SET timezone = 'UTC';
CREATE FUNCTION pg_temp.ms(stmt text) RETURNS numeric LANGUAGE plpgsql AS $$
DECLARE t timestamptz; r numeric[] := '{}';
BEGIN
  FOR i IN 1..5 LOOP
    t := clock_timestamp();
    EXECUTE 'SELECT count(*) FROM (' || stmt || ') q';
    r := r || round(extract(epoch FROM clock_timestamp() - t) * 1000, 1);
  END LOOP;
  RETURN (SELECT percentile_disc(0.5) WITHIN GROUP (ORDER BY x) FROM unnest(r) x);
END $$;
SELECT (date_trunc('day', now()) - INTERVAL '14 days')::text AS since, date_trunc('day', now())::text AS until \gset
-- The dashboard panel: energy per site and hour for 14 days.
SELECT format($q$SELECT time_bucket('1 hour', r.ts) AS hour, d.site_id, sum(r.ac_power_w) AS w, count(*) AS n
  FROM telemetry.readings r JOIN app.devices d USING (device_id)
  WHERE r.ts >= %L AND r.ts < %L GROUP BY 1, 2$q$, :'since', :'until') AS raw,
 format($q$SELECT h.bucket AS hour, d.site_id, sum(h.sum_power_w) AS w, sum(h.samples) AS n
  FROM telemetry.readings_1h h JOIN app.devices d USING (device_id)
  WHERE h.bucket >= %L AND h.bucket < %L GROUP BY 1, 2$q$, :'since', :'until') AS hourly,
 format($q$SELECT ts, ac_power_w FROM telemetry.readings WHERE device_id = 42 AND ts >= %L::timestamptz - INTERVAL '5 days' AND ts < %L::timestamptz - INTERVAL '4 days'$q$, :'since', :'since') AS one \gset
ANALYZE telemetry.readings;
\echo '== 1. Before'
SELECT count(*) AS rows, count(DISTINCT ts::date) AS days, pg_size_pretty(hypertable_size('telemetry.readings')) AS size,
       round(hypertable_size('telemetry.readings') / count(*)::numeric) AS bytes_per_row FROM telemetry.readings;
SELECT pg_temp.ms(:'raw') AS panel_ms, pg_temp.ms(:'one') AS one_device_old_day_ms;
\echo '== 2. Compress days older than 7'
SELECT format('CALL convert_to_columnstore(%L)', c) FROM show_chunks('telemetry.readings', older_than => INTERVAL '7 days') c \gexec
VACUUM ANALYZE telemetry.readings;
SELECT number_compressed_chunks AS days_compressed, pg_size_pretty(before_compression_total_bytes) AS before,
       pg_size_pretty(after_compression_total_bytes) AS after,
       round(before_compression_total_bytes / after_compression_total_bytes::numeric, 1) AS times_smaller
FROM hypertable_columnstore_stats('telemetry.readings');
SELECT pg_size_pretty(hypertable_size('telemetry.readings')) AS total_size_now;
SELECT pg_temp.ms(:'raw') AS panel_ms, pg_temp.ms(:'one') AS one_device_old_day_ms;
\echo '== 3. Fill the aggregates'
CALL refresh_continuous_aggregate('telemetry.readings_5m', NULL, date_trunc('hour', now()));
CALL refresh_continuous_aggregate('telemetry.readings_1h', NULL, date_trunc('hour', now()));
ANALYZE telemetry.readings_1h;
SELECT pg_temp.ms(:'hourly') AS panel_from_hourly_ms,
       pg_size_pretty(hypertable_size('telemetry.readings_5m')) AS size_5m, pg_size_pretty(hypertable_size('telemetry.readings_1h')) AS size_1h;
\echo '== 4. Same answer from both? Must be 0 rows different'
SELECT count(*) AS different FROM (( :raw ) EXCEPT ( :hourly ) UNION ALL (( :hourly ) EXCEPT ( :raw ))) x;
\echo '== 5. Plan of the slow panel, then of the fast one'
EXPLAIN (ANALYZE, BUFFERS, COSTS off, TIMING off, SUMMARY on) :raw;
EXPLAIN (ANALYZE, BUFFERS, COSTS off, TIMING off, SUMMARY on) :hourly;
