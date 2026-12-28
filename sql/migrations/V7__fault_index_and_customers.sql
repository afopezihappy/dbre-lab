-- Measured in sql/measure/jsonb-indexes.sql: as fast as GIN for this question, a fraction of
-- the size, and almost no cost for writes. New hypertable indexes lock writes, so on a busy
-- system create it with timescaledb.transaction_per_chunk outside a transaction instead.
CREATE INDEX readings_faults ON telemetry.readings ((status ->> 'fault'), ts) WHERE status ? 'fault';

-- Customers from a CRM export. The file is loaded as text, checked, then merged.
CREATE TABLE app.customers (
  crm_id     text        PRIMARY KEY,
  name       text        NOT NULL,
  site_id    int         NOT NULL REFERENCES app.sites,
  updated_at timestamptz NOT NULL
);
CREATE TABLE app.customers_rejected (
  loaded_at timestamptz NOT NULL DEFAULT now(),
  line      int         NOT NULL,
  raw       text        NOT NULL,
  reason    text        NOT NULL
);
CREATE FUNCTION app.merge_customers() RETURNS TABLE (added bigint, changed bigint, unchanged bigint, rejected bigint)
LANGUAGE plpgsql AS $$
BEGIN
  -- customers_import is a temporary table that the caller fills first.
  RETURN QUERY WITH checked AS (
    SELECT i.*, CASE
        WHEN coalesce(trim(crm_id), '') = '' THEN 'no CRM id'
        WHEN coalesce(trim(name), '') = '' THEN 'no name'
        WHEN NOT pg_input_is_valid(site_id, 'int') THEN 'site is not a number'
        WHEN NOT pg_input_is_valid(updated_at, 'timestamptz') THEN 'bad date'
        WHEN NOT EXISTS (SELECT FROM app.sites s WHERE s.site_id::text = i.site_id) THEN 'unknown site'
      END AS reason
    FROM customers_import i
  ), bad AS (
    INSERT INTO app.customers_rejected (line, raw, reason)
    SELECT line, concat_ws(',', crm_id, name, site_id, updated_at), reason FROM checked WHERE reason IS NOT NULL
    RETURNING 1
  ), newest AS ( -- the export can hold a customer twice, the latest row wins
    SELECT DISTINCT ON (crm_id) crm_id, trim(name) AS name, site_id::int, updated_at::timestamptz
    FROM checked WHERE reason IS NULL ORDER BY crm_id, updated_at::timestamptz DESC
  ), merged AS (
    INSERT INTO app.customers AS c SELECT * FROM newest
    ON CONFLICT (crm_id) DO UPDATE SET name = excluded.name, site_id = excluded.site_id, updated_at = excluded.updated_at
      WHERE excluded.updated_at > c.updated_at
    RETURNING (xmax = 0) AS is_new
  )
  SELECT (SELECT count(*) FROM merged WHERE is_new), (SELECT count(*) FROM merged WHERE NOT is_new),
         (SELECT count(*) FROM newest) - (SELECT count(*) FROM merged), (SELECT count(*) FROM bad);
END $$;
REVOKE EXECUTE ON FUNCTION app.merge_customers() FROM PUBLIC;
GRANT SELECT ON app.customers, app.customers_rejected TO dashboard_ro;
