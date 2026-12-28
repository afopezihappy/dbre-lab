-- The owner of this business data. The TimescaleDB cluster holds a copy, kept up to date by
-- logical replication. Column names and types must match sql/migrations/V1 on the cluster.
-- Rule for every later change: the cluster gets a new column first, this database second.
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
GRANT USAGE ON SCHEMA app TO lab_app, lab_replicator;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA app TO lab_app;
-- Needed only for the first copy of a table, not for the changes after it.
GRANT SELECT ON ALL TABLES IN SCHEMA app TO lab_replicator;
