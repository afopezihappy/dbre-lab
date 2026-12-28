-- Run as the RDS master user in "app". Safe to run again. No password here:
-- lab_app, lab_migrator and lab_monitor log in with IAM tokens, lab_replicator gets its password from Ansible.
DO $$
DECLARE r text;
BEGIN
  FOREACH r IN ARRAY ARRAY['lab_migrator', 'lab_app', 'lab_replicator', 'lab_monitor'] LOOP
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = r) THEN
      EXECUTE format('CREATE ROLE %I LOGIN', r);
    END IF;
  END LOOP;
END $$;
GRANT rds_iam TO lab_migrator, lab_app, lab_monitor;
GRANT rds_replication TO lab_replicator;
GRANT pg_monitor TO lab_monitor;
ALTER ROLE lab_monitor SET statement_timeout = '10s';
-- Asking for the size of a locked table waits for the lock. Without this limit one locked table stops all metrics.
ALTER ROLE lab_monitor SET lock_timeout = '500ms';
ALTER ROLE lab_migrator SET lock_timeout = '5s';
ALTER ROLE lab_app SET statement_timeout = '60s';
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE CONNECT ON DATABASE app FROM PUBLIC;
GRANT CONNECT ON DATABASE app TO lab_app, lab_replicator, lab_monitor;
GRANT CONNECT, CREATE ON DATABASE app TO lab_migrator;
