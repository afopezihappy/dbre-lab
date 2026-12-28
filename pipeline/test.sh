#!/bin/bash
# Tests the pipeline itself: three bad migrations must be refused, the good ones accepted. Three at a time.
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
one() { # expected exit code, file
  python3 pipeline/check.py "$2" > "$out/$(basename "$2").txt" 2>&1; code=$?
  [ $code = "$1" ] && echo "as expected" >> "$out/$(basename "$2").txt" || echo "NOT AS EXPECTED (exit $code)" >> "$out/$(basename "$2").txt"
}
one 1 pipeline/examples/rebuild_totals.sql & one 1 pipeline/examples/wider_power_column.sql & one 1 pipeline/examples/index_on_readings.sql & wait
one 0 pipeline/examples/ok_new_column.sql & one 0 sql/migrations/V12__aggregate_check.sql & one 0 sql/migrations/V14__late_readings.sql & wait
cat "$out"/*.txt
if grep -q "NOT AS" "$out"/*.txt; then echo "PIPELINE TEST: FAIL"; exit 1; fi
echo "PIPELINE TEST: PASS, $(cat "$out"/*.txt | grep -c '^as expected') of 6 as expected"
