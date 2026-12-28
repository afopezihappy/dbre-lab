-- Business data. In stage 5 these rows arrive from RDS by logical replication, so the
-- column names and types must stay the same on both sides.
CREATE SCHEMA app;
CREATE TABLE app.sites (
  site_id  int  PRIMARY KEY,
  name     text NOT NULL,
  region   text NOT NULL
);
CREATE TABLE app.device_models (
  model_id  int  PRIMARY KEY,
  name      text NOT NULL,
  rated_w   int  NOT NULL CHECK (rated_w > 0)
);
CREATE TABLE app.devices (
  device_id    int  PRIMARY KEY,
  site_id      int  NOT NULL REFERENCES app.sites,
  model_id     int  NOT NULL REFERENCES app.device_models,
  serial       text NOT NULL UNIQUE,
  installed_on date NOT NULL
);
CREATE INDEX devices_site_id ON app.devices (site_id);
GRANT USAGE ON SCHEMA app TO simulator, dashboard_ro;
GRANT SELECT ON ALL TABLES IN SCHEMA app TO simulator, dashboard_ro;
