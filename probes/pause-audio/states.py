#!/usr/bin/env python3
"""states.py <observe.jsonl>: each app's loudest level per half second, on the observer's clock, with other logs' events on the same clock."""
import json, sys
TICKS = 24e6 / 1000
def rows(path): return [json.loads(l) for l in open(path) if l.startswith("{")]
base = rows(sys.argv[1]); zero = next(r["host"] for r in base if r["event"] == "trigger")
for r in base:
    if r["event"] in ("candidates", "error"): print(r)
for path in sys.argv[2:]:
    other = rows(path); host = next((r for r in other if r["event"] == "host"), None)
    for r in other:
        if host and r["event"].split()[0] in ("sent", "answered"):
            print(f"  {(host['host']-zero)/TICKS + r['ms']-host['ms']:8.0f} ms {path.split('/')[-1]}: {r['event']} {r['to']} {r.get('error','')} {r.get('statuses','')}")
for r in base:
    if r["event"] != "levels": continue
    buckets = {}
    for ms, db in r["samples"]: buckets.setdefault(int(ms // 500), []).append(db)
    print(f"  {r['name']:32}", " ".join(f"{max(-99, max(v)):.0f}" for _, v in sorted(buckets.items())))
