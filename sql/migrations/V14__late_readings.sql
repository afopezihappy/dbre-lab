-- A second policy behind the first one. It only recalculates hours that received something, so it is cheap.
-- It must stop before 90 days: refreshing an hour whose raw rows were deleted would delete its total too.
SELECT add_continuous_aggregate_policy('telemetry.readings_5m',
  start_offset => INTERVAL '80 days', end_offset => INTERVAL '3 days', schedule_interval => INTERVAL '1 hour',
  initial_start => date_trunc('hour', now()) + INTERVAL '65 minutes');
-- Reads the 5 minute totals, so it starts 10 minutes after them.
SELECT add_continuous_aggregate_policy('telemetry.readings_1h',
  start_offset => INTERVAL '80 days', end_offset => INTERVAL '3 days', schedule_interval => INTERVAL '1 hour',
  initial_start => date_trunc('hour', now()) + INTERVAL '75 minutes');
