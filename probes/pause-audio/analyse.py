#!/usr/bin/env python3
"""analyse.py <log.jsonl>…: when each recorded level went quiet after the trigger, and when it came back after release."""
import json, sys
from statistics import median

QUIET_FOR = 150  # ms the level has to stay down to count as silence

def level(samples, start, end):
    inside = [db for ms, db in samples if start <= ms < end]
    return median(inside) if inside else None

def first_run(samples, start, test):
    began = None
    for ms, db in samples:
        if ms < start:
            continue
        if not test(db):
            began = None
        elif began is None:
            began = ms
        elif ms - began >= QUIET_FOR:
            return began
    return None

for path in sys.argv[1:]:
    rows = [json.loads(line) for line in open(path) if line.startswith("{")]
    at = {row["event"]: row["ms"] for row in rows if row["event"] in ("trigger", "release")}
    print(f"== {path}")
    for row in rows:
        if row["event"].split()[0] in ("sent", "answered", "heard", "not", "error", "tap", "mic") or row["event"].startswith("output"):
            rest = {k: round(v, 1) if isinstance(v, float) else v for k, v in row.items() if k not in ("event", "ms", "pid")}
            print(f"  {row['ms']:9.1f}  {row['event']}  {rest}")
    for row in (r for r in rows if r["event"] == "levels"):
        samples = row["samples"]
        if not samples:
            print(f"  {row['name']}: delivered nothing")
            continue
        release = at.get("release", samples[-1][0])
        before = level(samples, -800, 0)
        if before is None:
            before = level(samples, samples[0][0], samples[0][0] + 50)
        held = level(samples, release - 800, release)
        middle = (before + held) / 2
        print(f"  {row['name']}: before {before:.0f} dB, held {held:.0f} dB, {len(samples)} samples from {samples[0][0]:.0f} ms")
        if before - held < 6:
            print("    never went quiet")
            continue
        # Music dips on its own, so silence means staying under the midpoint.
        quiet = first_run(samples, 0, lambda db: db < middle)
        back = first_run(samples, release, lambda db: db > middle)
        print(f"    quiet at {quiet} ms; back {'never' if back is None else f'{back - release:.0f} ms after release'}")
