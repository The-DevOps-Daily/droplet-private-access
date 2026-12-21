#!/usr/bin/env python3
"""Turn results/raw/*.csv into results/summary.md and results/summary.json.
Medians with the spread (min-max of the per-run medians, or of the runs)."""
import csv, json, statistics as st
from collections import defaultdict
from pathlib import Path

R = Path(__file__).resolve().parent.parent / "results"
RAW = R / "raw"
NAMES = {"direct": "Direct (IP allowlist)", "wg": "WireGuard", "ts": "Tailscale", "cf": "Cloudflare quick tunnel"}
ORDER = ["direct", "wg", "ts", "cf"]
out, md = {}, ["# Results summary", "", "Medians; spread in brackets. Raw data in `raw/`.", ""]

def rows(name):
    p = RAW / name
    return list(csv.DictReader(open(p))) if p.exists() else []

def med(xs): return round(st.median(xs), 2) if xs else None

# latency
lat = defaultdict(lambda: defaultdict(list))
for r in rows("latency.csv"):
    lat[(r["method"], r["metric"])][int(r["run"])].append(float(r["ms"]))
if lat:
    md += ["## Latency (ms)", "", "| Path | metric | median | per-run medians | p90 | samples |", "|---|---|---|---|---|---|"]
    for m in ORDER:
        for metric in ("icmp", "warm", "cold"):
            runs = lat.get((m, metric))
            if not runs: continue
            allv = [v for vs in runs.values() for v in vs]
            pr = [st.median(v) for v in runs.values()]
            p90 = sorted(allv)[int(0.9 * (len(allv) - 1))]
            out.setdefault("latency", {}).setdefault(m, {})[metric] = {"median": med(allv), "run_min": round(min(pr), 2), "run_max": round(max(pr), 2), "p90": round(p90, 2), "n": len(allv)}
            md.append(f"| {NAMES[m]} | {metric} | {med(allv)} | {min(pr):.2f}-{max(pr):.2f} | {p90:.2f} | {len(allv)} |")
    md.append("")

# throughput
tp = defaultdict(list)
for r in rows("throughput.csv"): tp[r["method"]].append(float(r["mbit_s"]))
if tp:
    md += ["## Throughput, 100 MiB download (Mbit/s)", "", "| Path | median | min-max | runs |", "|---|---|---|---|"]
    for m in ORDER:
        if tp.get(m):
            v = tp[m]; out.setdefault("throughput", {})[m] = {"median": med(v), "min": min(v), "max": max(v), "n": len(v)}
            md.append(f"| {NAMES[m]} | {med(v)} | {min(v)}-{max(v)} | {len(v)} |")
    md.append("")

# setup
su = defaultdict(lambda: defaultdict(list))
for r in rows("setup.csv"):
    for k in ("seconds", "installed_s", "configured_s", "dns_s"):
        if r.get(k): su[r["method"]][k].append(float(r[k]))
if su:
    md += ["## Setup time from a clean droplet pair (s)", "", "| Method | total median | min-max | packages installed at | configured at | runs |", "|---|---|---|---|---|---|"]
    for m in ("wg", "ts", "cf"):
        d = su.get(m)
        if not d: continue
        t = d["seconds"]
        out.setdefault("setup", {})[m] = {k: med(v) for k, v in d.items()} | {"min": min(t), "max": max(t), "n": len(t)}
        md.append(f"| {NAMES[m]} | {med(t)} | {min(t)}-{max(t)} | {med(d['installed_s'])} | {med(d['configured_s'])} | {len(t)} |")
    if su.get("cf", {}).get("dns_s"):
        md.append(f"\nQuick tunnel: hostname resolvable at 1.1.1.1 after a median {med(su['cf']['dns_s'])} s.")
    md.append("")

# reboot and network change
for name, title, extra in (("reboot.csv", "Server reboot: seconds after `reboot` until the path answers again", True),
                           ("netchange.csv", "Client network change: seconds after the network comes back until the path answers", False)):
    ev = defaultdict(list); never = defaultdict(int); runs = set(); sshb, reg = [], []
    for r in rows(name):
        runs.add(r["run"])
        if r["back_s"]: ev[r["method"]].append(float(r["back_s"]))
        elif r["down_s"] == "":  # first probe after the event already answered
            never[r["method"]] += 1; ev[r["method"]].append(0.0)
        if extra and r["method"] == "direct":
            sshb.append(float(r["ssh_back_s"])); reg.append(float(r["tunnel_registered_s"]))
    if not runs: continue
    key = name.split(".")[0]
    md += [f"## {title}", "", "| Path | median | min-max | runs answered again | runs where the first probe already answered |", "|---|---|---|---|---|"]
    for m in ORDER:
        v = ev.get(m, [])
        out.setdefault(key, {})[m] = {"median": med(v), "min": min(v) if v else None, "max": max(v) if v else None, "recovered": len(v), "never_failed": never[m], "runs": len(runs)}
        md.append(f"| {NAMES[m]} | {med(v)} | {(str(min(v)) + '-' + str(max(v))) if v else '-'} | {len(v)}/{len(runs)} | {never[m]} |")
    if extra and sshb:
        out[key]["ssh_back_median"] = med(sshb); out[key]["tunnel_registered_median"] = med(reg)
        md.append(f"\nSSH answered again after a median {med(sshb)} s; cloudflared logged its first registered tunnel connection after {med(reg)} s.")
    md.append("")

# CPU during five back-to-back 100 MiB downloads (one sample per path)
cpu = rows("cpu.csv")
if cpu:
    md += ["## CPU busy during 5 x 100 MiB downloads (%, one sample each)", "", "| Path | server | client | Mbit/s |", "|---|---|---|---|"]
    for r in cpu:
        md.append(f"| {NAMES[r['method']]} | {r['server_busy_pct']} | {r['client_busy_pct']} | {r['mbit_s']} |")
        out.setdefault("cpu", {})[r["method"]] = {k: float(v) for k, v in r.items() if k != "method"}
    md.append("")
for name, title in (("setup-failures.txt", "Setup failures"), ("lockdown.txt", "Lockdown: only SSH inbound, new sessions")):
    p = RAW / name
    if p.exists():
        md += [f"## {title}", "", "```text", p.read_text().strip(), "```", ""]

(R / "summary.json").write_text(json.dumps(out, indent=1) + "\n")
(R / "summary.md").write_text("\n".join(md) + "\n")
print("\n".join(md))
