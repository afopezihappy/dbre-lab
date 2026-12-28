-- Sample fleet: 10 sites, 100 devices. The names are invented.
INSERT INTO app.sites SELECT g, 'Site ' || g, (ARRAY['west', 'central', 'east'])[1 + g % 3] FROM generate_series(1, 10) g;
INSERT INTO app.device_models VALUES (1, 'Model A', 1200), (2, 'Model B', 1500);
INSERT INTO app.devices
SELECT g, 1 + (g - 1) / 10, 1 + g % 2, 'LAB-' || lpad(g::text, 5, '0'), DATE '2026-01-01' + g
FROM generate_series(1, 100) g;
