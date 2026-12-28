-- Compares the hourly totals with the raw readings. Late readings can be stored and still be missing from
-- the totals, and no job fails then. Goes back 80 days: raw readings are deleted after 90.
CREATE FUNCTION monitor.aggregate_gap(since interval DEFAULT '80 days')
RETURNS TABLE (device_id int, hours_wrong bigint, readings_missing numeric, raw_kwh numeric, shown_kwh numeric)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = pg_catalog, public AS $$
  WITH raw AS (
    SELECT time_bucket('1 hour', ts) AS bucket, r.device_id, count(*) AS samples, sum(ac_power_w) AS watts
    FROM telemetry.readings r
    WHERE ts >= time_bucket('1 hour', now() - since) AND ts < time_bucket('1 hour', now()) GROUP BY 1, 2
  ), shown AS (
    SELECT a.bucket, a.device_id, a.samples, a.sum_power_w AS watts
    FROM telemetry.readings_1h a
    WHERE a.bucket >= time_bucket('1 hour', now() - since) AND a.bucket < time_bucket('1 hour', now())
  )
  -- Average power of an hour in W is its energy in Wh, however often the device reports.
  SELECT device_id, count(*) FILTER (WHERE (raw.samples, raw.watts) IS DISTINCT FROM (shown.samples, shown.watts)),
         sum(coalesce(raw.samples, 0) - coalesce(shown.samples, 0)),
         sum(coalesce(raw.watts::numeric / raw.samples, 0)) / 1000, sum(coalesce(shown.watts::numeric / shown.samples, 0)) / 1000
  FROM raw FULL JOIN shown USING (bucket, device_id) GROUP BY 1
$$;
REVOKE EXECUTE ON FUNCTION monitor.aggregate_gap(interval) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION monitor.aggregate_gap(interval) TO monitor;
