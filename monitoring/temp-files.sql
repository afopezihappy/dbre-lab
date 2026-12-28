SELECT r.rolname, s.calls, s.temp_blks_written, round(s.total_exec_time) AS ms, left(regexp_replace(s.query, '\s+', ' ', 'g'), 110) AS query
FROM pg_stat_statements s JOIN pg_roles r ON r.oid = s.userid
WHERE s.temp_blks_written > 0 AND s.query ~* '^\s*(select|with|insert|copy)' ORDER BY s.temp_blks_written DESC LIMIT 5;
SELECT count(*) AS statements, pg_size_pretty(sum(length(query))) AS text_size, current_setting('work_mem') AS work_mem FROM pg_stat_statements;
SELECT count(*) AS statements, pg_size_pretty(sum(length(query))) AS text, left(regexp_replace(query, '[0-9]+', '#', 'g'), 90) AS kind
FROM pg_stat_statements GROUP BY 3 ORDER BY 1 DESC LIMIT 6;
