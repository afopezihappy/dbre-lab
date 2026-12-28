#!/bin/bash
# patronictl with this server's password loaded from memory. Run as postgres or root.
set -euo pipefail
set -a
. /run/patroni/secrets.env
set +a
exec patronictl -c /etc/patroni/patroni.yml "$@"
