#!/usr/bin/python3
"""On mon1: what Prometheus collects, which alerts fired in the last 24 hours, and what was sent."""
import datetime
import json
import urllib.parse
import urllib.request


def get(url):
    return json.load(urllib.request.urlopen("http://127.0.0.1:" + url, timeout=20))


def ask(query):
    return get("9090/api/v1/query?" + urllib.parse.urlencode({"query": query}))["data"]["result"]


targets = get("9090/api/v1/targets")["data"]["activeTargets"]
down = [t for t in targets if t["health"] != "up"]
print(f"TARGETS {len(targets) - len(down)} of {len(targets)} up")
for t in down:
    print("  DOWN", t["labels"]["job"], t["labels"]["instance"], t["lastError"][-110:])
rules = sorted(r["name"] for g in get("9090/api/v1/rules?type=alert")["data"]["groups"] for r in g["rules"])
broken = [r["name"] + ": " + r["lastError"] for g in get("9090/api/v1/rules")["data"]["groups"] for r in g["rules"] if r.get("lastError")]
print("RULE ERRORS", broken or "none")
now = datetime.datetime.now(datetime.timezone.utc).timestamp()
series = get("9090/api/v1/query_range?" + urllib.parse.urlencode(
    {"query": 'count by (alertname) (ALERTS{alertstate="firing"})', "start": now - 86400, "end": now, "step": 10}))["data"]["result"]
seen = {s["metric"]["alertname"]: s["values"] for s in series}
print(f"FIRED {len(set(rules) & set(seen))} of {len(rules)}")
for r in rules:
    v = seen.get(r)
    if v:
        first = datetime.datetime.fromtimestamp(v[0][0], datetime.timezone.utc).strftime("%H:%M:%S")
        print(f"  yes {r:22} first {first} UTC{'   FIRING NOW' if now - v[-1][0] < 30 else ''}")
    else:
        print(f"  no  {r}")
for name in ("notifications_total", "notifications_failed_total"):
    print(name, sum(float(x["value"][1]) for x in ask(f'alertmanager_{name}{{integration="sns"}}')))
