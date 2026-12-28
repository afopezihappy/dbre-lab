-- Planned outages. The GiST rule stops two outages of one device from overlapping,
-- which a unique index cannot do.
CREATE TABLE app.outages (
  outage_id bigint    GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  device_id int       NOT NULL REFERENCES app.devices,
  during    tstzrange NOT NULL CHECK (NOT isempty(during)),
  reason    text      NOT NULL,
  CONSTRAINT outages_no_overlap EXCLUDE USING gist (device_id WITH =, during WITH &&)
);
GRANT SELECT ON app.outages TO dashboard_ro;
