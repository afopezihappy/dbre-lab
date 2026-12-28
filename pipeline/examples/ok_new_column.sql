-- A quick change that needs a strong lock for a moment. Accepted: it gives up after 0.5 s and tries again.
ALTER TABLE telemetry.readings ADD COLUMN received_by text;
