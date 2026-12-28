-- Removes stored statement texts that may hold a password, and the thousands of copies of one insert.
SHOW pg_stat_statements.track_utility;
SELECT count(*) AS before, count(*) FILTER (WHERE query ~* 'password|connection') AS may_hold_a_password FROM pg_stat_statements;
SELECT pg_stat_statements_reset() IS NOT NULL AS reset;
