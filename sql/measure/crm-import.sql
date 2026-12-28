-- Loads an invented CRM export twice, then a newer one. Run as migrator or postgres.
\set ON_ERROR_STOP on
\pset footer off
BEGIN;
CREATE TEMP TABLE customers_import (line int GENERATED ALWAYS AS IDENTITY, crm_id text, name text, site_id text, updated_at text);
COPY customers_import (crm_id, name, site_id, updated_at) FROM STDIN WITH (FORMAT csv);
C-001,Sample Customer One,1,2026-12-01T10:00:00Z
C-002,Sample Customer Two,2,2026-12-01T10:00:00Z
C-002,Sample Customer Two Renamed,2,2026-12-05T10:00:00Z
C-003,Sample Customer Three,77,2026-12-01T10:00:00Z
C-004,,3,2026-12-01T10:00:00Z
C-005,Sample Customer Five,3,yesterday-ish
\.
\echo 'First load'
SELECT * FROM app.merge_customers();
\echo 'Same file again: nothing may be added or changed'
SELECT * FROM app.merge_customers();
UPDATE customers_import SET updated_at = '2026-12-20T10:00:00Z', name = 'Sample Customer One Moved', site_id = '4' WHERE crm_id = 'C-001';
\echo 'Newer file with one change'
SELECT * FROM app.merge_customers();
SELECT * FROM app.customers ORDER BY crm_id;
SELECT DISTINCT line, raw, reason FROM app.customers_rejected ORDER BY line;
ROLLBACK;
