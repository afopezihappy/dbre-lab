-- Starts the refresh policies now instead of waiting for their time, the 5 minute totals first.
SELECT format('CALL run_job(%s)', job_id) FROM timescaledb_information.jobs
WHERE proc_name = 'policy_refresh_continuous_aggregate' ORDER BY hypertable_name = 'readings_1h', job_id
\gexec
