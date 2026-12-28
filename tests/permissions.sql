-- What each role may do, and what it must be refused. Run as postgres in "telemetry".
-- Changes nothing: every attempt is rolled back.
\set QUIET on
\pset footer off
CREATE FUNCTION pg_temp.try(who text, wanted text, what text, stmt text) RETURNS TABLE (role text, action text, expected text, got text, result text)
LANGUAGE plpgsql AS $$
DECLARE outcome text := 'allowed';
BEGIN
  BEGIN
    EXECUTE format('SET LOCAL ROLE %I', who);
    EXECUTE stmt;
    RAISE EXCEPTION 'undo' USING ERRCODE = 'ZZ999';
  EXCEPTION
    WHEN SQLSTATE 'ZZ999' THEN NULL;
    WHEN insufficient_privilege THEN outcome := 'refused';
  END;
  RETURN QUERY SELECT who, what, wanted, outcome, CASE WHEN outcome = wanted THEN 'PASS' ELSE 'FAIL' END;
END $$;
SELECT t.* FROM (VALUES
  ('simulator',    'allowed', 'insert a reading',        $q$INSERT INTO telemetry.readings VALUES (now(), 1, 1, 1, 1, 1, '{}')$q$),
  ('simulator',    'allowed', 'read devices',            'SELECT 1 FROM app.devices LIMIT 1'),
  ('simulator',    'refused', 'change a reading',        'UPDATE telemetry.readings SET ac_power_w = 0 WHERE device_id = 1 AND ts = now()'),
  ('simulator',    'refused', 'delete readings',         'DELETE FROM telemetry.readings WHERE device_id = 1 AND ts = now()'),
  ('simulator',    'refused', 'add a device',            $q$INSERT INTO app.devices VALUES (999, 1, 1, 'x', now())$q$),
  ('simulator',    'refused', 'create a table',          'CREATE TABLE telemetry.x (i int)'),
  ('dashboard_ro', 'allowed', 'read hourly totals',      'SELECT 1 FROM telemetry.readings_1h LIMIT 1'),
  ('dashboard_ro', 'allowed', 'read readings',           'SELECT 1 FROM telemetry.readings LIMIT 1'),
  ('dashboard_ro', 'refused', 'insert a reading',        $q$INSERT INTO telemetry.readings VALUES (now(), 1, 1, 1, 1, 1, '{}')$q$),
  ('dashboard_ro', 'refused', 'see password hashes',     'SELECT 1 FROM pg_authid LIMIT 1'),
  ('monitor',      'allowed', 'see all sessions',        'SELECT query FROM pg_stat_activity'),
  ('monitor',      'refused', 'read readings',           'SELECT 1 FROM telemetry.readings LIMIT 1'),
  ('monitor',      'allowed', 'compare the totals',      'SELECT count(*) FROM monitor.aggregate_gap(interval ''1 day'')'),
  ('dashboard_ro', 'refused', 'compare the totals',      'SELECT count(*) FROM monitor.aggregate_gap(interval ''1 day'')'),
  ('migrator',     'allowed', 'add a column',            'ALTER TABLE app.sites ADD COLUMN x int'),
  ('migrator',     'refused', 'create a role',           'CREATE ROLE x'),
  ('migrator',     'refused', 'read a server file',      $q$SELECT pg_read_file('/etc/passwd')$q$)
) AS c(who, wanted, what, stmt), LATERAL pg_temp.try(c.who, c.wanted, c.what, c.stmt) t;
