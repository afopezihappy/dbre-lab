#!/bin/bash
# Creates a table with 200,000 rows, waits, and drops it, as a careless person would.
source "$(dirname "$0")/../lib.sh"
p=$(primary)
on "$p" "sudo -u postgres psql -Xq -d telemetry -c 'DROP TABLE IF EXISTS public.invoices' -c 'CREATE TABLE public.invoices AS SELECT g AS id, md5(g::text) AS note FROM generate_series(1, 200000) g'"
sleep 5
on "$p" "sudo -u postgres psql -Xq -d telemetry -c 'DROP TABLE public.invoices' -c 'CHECKPOINT' -c 'SELECT pg_switch_wal()'" > /dev/null
echo "ALERT: the billing team reports that the table public.invoices is gone. It was there a minute ago."
