-- Runs after sql/migrations/V9 on the cluster.
ALTER TABLE app.devices ADD COLUMN warranty_until date;
