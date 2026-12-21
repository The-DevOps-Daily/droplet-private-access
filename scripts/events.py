#!/usr/bin/env python3
"""events.py PROBE_LOG T_EVENT: per method, seconds from T_EVENT to the first
failed probe and to the first success after that failure. Prints CSV rows
method,down_s,back_s (empty when the method never failed / never came back)."""
import sys
log, t0 = sys.argv[1], float(sys.argv[2])
rows = {}
for line in open(log):
    t, m, ok = line.split()
    rows.setdefault(m, []).append((float(t), ok == "1"))
for m in ("direct", "wg", "ts", "cf"):
    s = sorted(r for r in rows.get(m, []) if r[0] >= t0)
    down = next((t for t, ok in s if not ok), None)
    back = next((t for t, ok in s if ok and down is not None and t > down), None)
    f = lambda v: "" if v is None else f"{v - t0:.1f}"
    print(f"{m},{f(down)},{f(back)}")
