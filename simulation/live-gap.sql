-- Site 11 and all other sites: raw readings against the hourly totals, and the state of the refresh jobs.
\timing on
SELECT to_char(now(), 'HH24:MI:SS') AS at, CASE WHEN device_id > 100 THEN 'site 11' ELSE 'sites 1 to 10' END AS who,
       sum(hours_wrong) AS hours_wrong, round(sum(raw_kwh), 1) AS raw_kwh, round(sum(shown_kwh), 1) AS shown_kwh,
       round((sum(shown_kwh) / sum(raw_kwh) - 1) * 100, 1) AS off_percent
FROM monitor.aggregate_gap() GROUP BY 2 ORDER BY 2;
SELECT job_id, j.hypertable_name, config ->> 'start_offset' AS looks_back, last_run_status, to_char(last_successful_finish, 'HH24:MI:SS') AS finished
FROM timescaledb_information.jobs j JOIN timescaledb_information.job_stats USING (job_id)
WHERE proc_name = 'policy_refresh_continuous_aggregate' ORDER BY 1;
