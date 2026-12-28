#!/bin/bash
# On mon1, every minute: tells CloudWatch whether Prometheus answers and has fresh data.
# If this server is gone nothing arrives, and the CloudWatch alarm counts that as a failure.
ok=$(curl -s -m 5 --data-urlencode 'query=count(up == 1 and timestamp(up) > time() - 60)' http://127.0.0.1:9090/api/v1/query |
  python3 -c 'import json,sys; r=json.load(sys.stdin)["data"]["result"]; print(1 if r and float(r[0]["value"][1]) > 5 else 0)' 2>/dev/null)
aws cloudwatch put-metric-data --region us-east-1 --namespace dbre-lab --metric-name PrometheusHealthy --value "${ok:-0}"
