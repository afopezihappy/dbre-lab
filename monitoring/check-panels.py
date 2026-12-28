#!/usr/bin/python3
"""On mon1: runs the query of every panel, for every server in the selector. An empty panel is a failure."""
import glob
import json
import math
import sys
import urllib.parse
import urllib.request


def ask(query):
    url = "http://127.0.0.1:9090/api/v1/query?" + urllib.parse.urlencode({"query": query})
    try:
        return json.load(urllib.request.urlopen(url, timeout=10))["data"]["result"]
    except urllib.error.HTTPError as e:
        return "ERROR " + json.load(e)["error"][:150]


checked = bad = 0
for path in sorted(glob.glob("/etc/grafana-lab/dashboards/*.json")):
    d = json.load(open(path))
    choices = [{}]
    if d["templating"]["list"]:
        choices = [{"$Server": s, "$Database": "app" if s == "rds" else "telemetry"}
                   for s in sorted({r["metric"]["instance"] for r in ask("pg_up")})]
    for p in d["panels"]:
        for t in p.get("targets", []):
            for choice in choices:
                q = t["expr"]
                for name, value in choice.items():
                    q = q.replace(name, value)
                r = ask(q)
                checked += 1
                if isinstance(r, str) or not r or all(math.isnan(float(x["value"][1])) for x in r):
                    bad += 1
                    print(f"EMPTY  {d['title']} | {p['title']} | {t['legendFormat']} | {choice.get('$Server', '')} | {r if isinstance(r, str) else ''}")
print(f"{checked} queries checked, {bad} empty. RESULT: {'FAIL' if bad else 'PASS'}")
sys.exit(bool(bad))
