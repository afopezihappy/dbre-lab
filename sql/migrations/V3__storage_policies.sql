-- CREATE TABLE adds its own columnstore policy with the chunk interval (1 day). Late readings
-- arrive for days, so replace it: compress after 7 days, delete raw rows after 90.
CALL remove_columnstore_policy('telemetry.readings', if_exists => true);
CALL add_columnstore_policy('telemetry.readings', after => INTERVAL '7 days');
SELECT add_retention_policy('telemetry.readings', drop_after => INTERVAL '90 days');
