-- The obvious fix for late readings: build the totals again with a longer window. Refused by the pipeline.
DROP MATERIALIZED VIEW telemetry.readings_1h;
DROP MATERIALIZED VIEW telemetry.readings_5m;
CREATE MATERIALIZED VIEW telemetry.readings_5m
WITH (timescaledb.continuous, timescaledb.materialized_only = false) AS
SELECT time_bucket('5 minutes', ts) AS bucket, device_id,
       count(*) AS samples, sum(ac_power_w) AS sum_power_w, max(ac_power_w) AS max_power_w,
       max(inverter_temp_c) AS max_temp_c
FROM telemetry.readings GROUP BY 1, 2 WITH NO DATA;
CREATE MATERIALIZED VIEW telemetry.readings_1h
WITH (timescaledb.continuous, timescaledb.materialized_only = false) AS
SELECT time_bucket('1 hour', bucket) AS bucket, device_id,
       sum(samples) AS samples, sum(sum_power_w) AS sum_power_w, max(max_power_w) AS max_power_w,
       max(max_temp_c) AS max_temp_c
FROM telemetry.readings_5m GROUP BY 1, 2 WITH NO DATA;
SELECT add_continuous_aggregate_policy('telemetry.readings_5m',
  start_offset => INTERVAL '80 days', end_offset => INTERVAL '5 minutes', schedule_interval => INTERVAL '5 minutes');
SELECT add_continuous_aggregate_policy('telemetry.readings_1h',
  start_offset => INTERVAL '80 days', end_offset => INTERVAL '1 hour', schedule_interval => INTERVAL '30 minutes');
GRANT SELECT ON telemetry.readings_5m, telemetry.readings_1h TO dashboard_ro, monitor;
