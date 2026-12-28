"""Prints the results of late_site.py --matrix as a Markdown table."""
import json
import sys

rows = json.load(open(sys.argv[1]))
print("| Offline | Sent twice | Late readings | Made, kWh | Shown before, kWh | Off before | Off after | Failed jobs |\n|---|---|---|---|---|---|---|---|")
for r in rows:
    b = r["before"]
    print(f"| {r['days']} days | {r['twice_percent']}% | {r['late']['stored']:,} | {b['raw_kwh']:.1f} | {b['shown_kwh']:.1f} | {b['off_percent']:.1f}% | {r['after']['off_percent']:.1f}% | {r['jobs_failed']} |")
