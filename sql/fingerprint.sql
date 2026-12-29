-- One line for every table: name, rows, and a checksum of all rows that does not depend on their order.
-- It runs on the live database and on the restored copy. Equal lines mean equal data.
SET timezone = 'UTC';
SET datestyle = 'ISO';
SET extra_float_digits = 1;
SELECT format('SELECT %L || ''|'' || count(*) || ''|'' || coalesce(sum(hashtextextended(t::text, 0)), 0) FROM %I.%I t',
              schemaname || '.' || tablename, schemaname, tablename)
FROM pg_tables
WHERE schemaname !~ '^(pg_|information_schema|_timescaledb|timescaledb)'
ORDER BY schemaname, tablename
\gexec
