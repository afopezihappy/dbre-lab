-- Named tables, not ALL TABLES: a new table is published only when somebody decides so.
CREATE PUBLICATION app_reference FOR TABLE app.sites, app.device_models, app.devices;
