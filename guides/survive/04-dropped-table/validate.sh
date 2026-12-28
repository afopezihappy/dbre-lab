#!/bin/bash
source "$(dirname "$0")/../lib.sh"
check "rows in public.invoices" 200000 "$(sql 'SELECT count(*) FROM public.invoices')"
check "fingerprint" "$(sql "SELECT md5(string_agg(g || md5(g::text), ',' ORDER BY g)) FROM generate_series(1, 200000) g")" "$(sql "SELECT md5(string_agg(id || note, ',' ORDER BY id)) FROM public.invoices")"
left=0; for s in pg1 pg2 pg3; do left=$((left + $(on $s 'ls -d /pgdata/side 2>/dev/null | wc -l'))); done
check "restored copies left on the servers" 0 "$left"
end
