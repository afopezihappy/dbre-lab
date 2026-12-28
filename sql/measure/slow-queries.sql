-- Opens the slow dashboard panel 5 times, then finds it in pg_stat_statements without knowing it in advance.
\pset footer off
SELECT pg_stat_statements_reset() IS NOT NULL AS counting_from_zero;
\o /dev/null
SELECT time_bucket('1 hour', r.ts) AS hour, d.site_id, sum(r.ac_power_w) FROM telemetry.readings r JOIN app.devices d USING (device_id) WHERE r.ts >= date_trunc('day', now()) - INTERVAL '14 days' GROUP BY 1, 2;
SELECT time_bucket('1 hour', r.ts) AS hour, d.site_id, sum(r.ac_power_w) FROM telemetry.readings r JOIN app.devices d USING (device_id) WHERE r.ts >= date_trunc('day', now()) - INTERVAL '14 days' GROUP BY 1, 2;
SELECT time_bucket('1 hour', r.ts) AS hour, d.site_id, sum(r.ac_power_w) FROM telemetry.readings r JOIN app.devices d USING (device_id) WHERE r.ts >= date_trunc('day', now()) - INTERVAL '14 days' GROUP BY 1, 2;
SELECT time_bucket('1 hour', r.ts) AS hour, d.site_id, sum(r.ac_power_w) FROM telemetry.readings r JOIN app.devices d USING (device_id) WHERE r.ts >= date_trunc('day', now()) - INTERVAL '14 days' GROUP BY 1, 2;
SELECT time_bucket('1 hour', r.ts) AS hour, d.site_id, sum(r.ac_power_w) FROM telemetry.readings r JOIN app.devices d USING (device_id) WHERE r.ts >= date_trunc('day', now()) - INTERVAL '14 days' GROUP BY 1, 2;
SELECT time_bucket('1 day', h.bucket) AS day, sum(h.samples) FROM telemetry.readings_1h h GROUP BY 1;
SELECT count(*) FROM app.devices;
\o
SELECT calls, round(mean_exec_time::numeric, 1) AS avg_ms, round(total_exec_time::numeric) AS total_ms,
       round(100 * total_exec_time::numeric / sum(total_exec_time) OVER ()::numeric) AS pct, left(regexp_replace(query, '\s+', ' ', 'g'), 90) AS query
FROM pg_stat_statements WHERE dbid = (SELECT oid FROM pg_database WHERE datname = 'telemetry') ORDER BY total_exec_time DESC LIMIT 8;
