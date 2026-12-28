-- What a tired colleague does at 3 in the morning: two changes on the server that are in no file.
CREATE INDEX customers_name_hotfix ON app.customers (name);
ALTER ROLE dashboard_ro SET statement_timeout = '10min';
