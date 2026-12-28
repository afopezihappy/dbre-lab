#!/bin/bash
# What each RDS login may do and must be refused, tested with real logins on ops1.
# Every attempt is rolled back.
try() { # user, expected, description, SQL
  out=$(/usr/local/bin/rds-sql "$1" -q -c "BEGIN; $4; ROLLBACK" 2>&1 >/dev/null) && got=allowed || got=refused
  # A refusal counts only if it is about rights, not a typing mistake or a lost connection.
  [ $got = refused ] && ! grep -qE 'permission denied|must be owner|must be superuser|must be able to SET ROLE|Only roles with' <<<"$out" && got="ERROR ${out:0:90}"
  printf '%-4s %-13s %-8s %s\n' "$([ "$got" = "$2" ] && echo PASS || echo FAIL)" "$1" "$got" "$3"
}
try lab_app      allowed 'read devices'            'SELECT 1 FROM app.devices LIMIT 1'
try lab_app      allowed 'change a site'           "UPDATE app.sites SET name = name WHERE site_id = 1"
try lab_app      refused 'add a column'            'ALTER TABLE app.sites ADD COLUMN x int'
try lab_app      refused 'create a table'          'CREATE TABLE app.x (i int)'
try lab_app      refused 'change the publication'  'ALTER PUBLICATION app_reference DROP TABLE app.sites'
try lab_app      refused 'create a role'           'CREATE ROLE x'
try lab_migrator allowed 'add a column'            'ALTER TABLE app.sites ADD COLUMN x int'
try lab_migrator refused 'create a role'           'CREATE ROLE x'
try lab_migrator refused 'become the master user'  'SET ROLE sutaadmin'
# No TLS, no entry.
source /etc/rds-lab.conf
out=$(PGPASSWORD=wrong /usr/pgsql-16/bin/psql "host=$RDS_HOST dbname=app user=lab_app sslmode=disable connect_timeout=5" -c 'SELECT 1' 2>&1)
grep -q 'no encryption' <<<"$out" && echo 'PASS lab_app       refused  log in without TLS' || echo "FAIL without TLS: ${out:0:120}"
