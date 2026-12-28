#!/bin/bash
source "$(dirname "$0")/../lib.sh"
healthy_cluster
check "PgBouncer tests passed" 3 "$(scripts/play.sh pooler-primary-test.yml | grep -c PASS)"
end
