#!/usr/bin/env python3
"""The first version of 20-latency.sh passed one `-o /dev/null` for 51 URLs, so
curl printed every later response body ("pong") into the timing stream and awk
turned each body line into a 0 ms "warm" sample: exactly 50 per round and path,
next to the 50 real timings. This drops those rows (no real timing was below
0.39 ms) and writes results/raw/latency.csv. 20-latency.sh is fixed since."""
import csv
from pathlib import Path
raw = Path(__file__).resolve().parent.parent / "results" / "raw"
rows = list(csv.DictReader(open(raw / "latency-original.csv")))
bad = [r for r in rows if r["metric"] == "warm" and float(r["ms"]) == 0.0]
assert len(bad) == 4 * 5 * 50, len(bad)
with open(raw / "latency.csv", "w", newline="") as f:
    w = csv.DictWriter(f, fieldnames=["method", "run", "metric", "ms"])
    w.writeheader()
    w.writerows(r for r in rows if not (r["metric"] == "warm" and float(r["ms"]) == 0.0))
print(f"dropped {len(bad)} body lines, kept {len(rows) - len(bad)} samples")
