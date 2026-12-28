-- TimescaleDB tells how far an aggregate has got only to users who may read it.
GRANT SELECT ON telemetry.readings_5m, telemetry.readings_1h TO monitor;
