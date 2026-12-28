-- Site 11 (devices 101 to 110) exists only for this test. It was offline for 5 days and now sends everything.
-- Its readings are copies of site 1's, 10% of them sent twice.
\timing on
SELECT to_char(now(), 'HH24:MI:SS') AS reconnected_at;
WITH late AS (
  SELECT ts, device_id + 100 AS device_id, ac_power_w, ac_voltage_v, inverter_temp_c, irradiance_wm2, status
  FROM telemetry.readings WHERE device_id BETWEEN 1 AND 10 AND ts BETWEEN now() - interval '5 days' AND now()
), sent AS (SELECT * FROM late UNION ALL SELECT * FROM late WHERE extract(minute FROM ts)::int % 10 = 0),
stored AS (INSERT INTO telemetry.readings SELECT * FROM sent ON CONFLICT DO NOTHING RETURNING 1)
SELECT (SELECT count(*) FROM sent) AS sent, (SELECT count(*) FROM stored) AS stored;
