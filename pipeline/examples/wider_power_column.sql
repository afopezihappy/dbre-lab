-- Works on an empty test database. Refused by the pipeline, because its database holds compressed chunks.
ALTER TABLE telemetry.readings ALTER COLUMN ac_power_w TYPE bigint;
