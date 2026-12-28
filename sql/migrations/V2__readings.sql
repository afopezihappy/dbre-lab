CREATE SCHEMA telemetry;
-- One chunk per day. The key removes duplicates: the same device and time can exist once.
-- No foreign key to app.devices: a reading may arrive before its device has been replicated.
CREATE TABLE telemetry.readings (
  ts              timestamptz NOT NULL,
  device_id       int         NOT NULL,
  ac_power_w      int         NOT NULL,
  ac_voltage_v    real,
  inverter_temp_c real,
  irradiance_wm2  real,
  status          jsonb       NOT NULL,
  PRIMARY KEY (device_id, ts)
) WITH (
  tsdb.hypertable,
  tsdb.partition_column = 'ts',
  tsdb.chunk_interval = '1 day',
  tsdb.segmentby = 'device_id',
  tsdb.orderby = 'ts DESC',
  tsdb.create_default_indexes = false
);
-- Changes in the same transaction as the readings, so it can never be ahead of them.
CREATE TABLE telemetry.ingest_checkpoint (
  device_id int         PRIMARY KEY,
  last_ts   timestamptz NOT NULL,
  received  bigint      NOT NULL,
  stored    bigint      NOT NULL
);
GRANT USAGE ON SCHEMA telemetry TO simulator, dashboard_ro;
GRANT SELECT, INSERT ON telemetry.readings TO simulator;
GRANT SELECT, INSERT, UPDATE ON telemetry.ingest_checkpoint TO simulator;
GRANT SELECT ON ALL TABLES IN SCHEMA telemetry TO dashboard_ro;
