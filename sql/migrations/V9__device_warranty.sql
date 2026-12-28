-- Subscriber first. Until sql/rds/V5 runs, the extra column here stays empty and nothing stops.
ALTER TABLE app.devices ADD COLUMN warranty_until date;
