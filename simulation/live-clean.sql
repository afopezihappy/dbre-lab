-- Removes site 11, the invented site of this test, and nothing else.
DELETE FROM telemetry.readings WHERE device_id BETWEEN 101 AND 110;
