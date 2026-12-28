-- Same column as sql/rds/V4. In drill D9 it arrived here second and replication stopped.
ALTER TABLE app.devices ADD COLUMN firmware text;
