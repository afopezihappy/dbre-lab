-- The cluster needs sql/migrations/V8 before this one.
ALTER TABLE app.devices ADD COLUMN firmware text;
