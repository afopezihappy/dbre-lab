#!/bin/bash
source "$(dirname "$0")/../lib.sh"
healthy_cluster
for n in 1 2 3; do check "etcd$n" active "$(on etcd$n 'systemctl is-active etcd')"; done
end
