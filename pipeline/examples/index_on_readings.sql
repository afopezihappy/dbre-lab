-- A plain index stops all writes until it is finished. Refused by the pipeline.
CREATE INDEX readings_power ON telemetry.readings (ac_power_w, ts);
