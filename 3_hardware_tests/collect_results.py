"""Rebuilds the results table and chart from the raw files in each block's results/ folder.
Usage (from this folder):  python collect_results.py        (needs matplotlib for the chart)"""
import csv
import math
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
BLOCKS = [("fir", "FIR filter"), ("star_tracker_centroiding", "Star-tracker centroiding"),
          ("adapt_front_end", "ADAPT front end"), ("adapt_island_detection", "ADAPT island detection"),
          ("esperta_warning", "ESPERTA warning"), ("cloudsatnet_last_stage", "CloudSatNet last stage")]
# Length of the fault-free run in cycles (from the simulator log). The first version of these two
# testbenches also injected upsets after the run had ended; those injections are dropped here.
LAST_CYCLE = {("adapt_front_end", "hdl"): 549, ("adapt_island_detection", "hdl"): 156,
              ("adapt_island_detection", "hls"): 358}


def read(*p):
    p = os.path.join(HERE, *p)
    return open(p, encoding="utf-8", errors="replace").read() if os.path.exists(p) else None


def used(txt, name):
    m = re.search(rf"\|\s*{name}\*?\s*\|\s*([\d.]+)", txt or "")
    return m.group(1) if m else ""


def wilson(k, n, z=1.96):
    p = k / n
    c, d = p + z * z / (2 * n), 1 + z * z / n
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return (c - h) / d, (c + h) / d


rows = []
for b, title in BLOCKS:
    for v in ("hdl", "hls"):
        r = dict(block=title, flow=v.upper())
        util = read(b, "results", v, "utilization.rpt")
        for col, name in (("LUT", "Slice LUTs"), ("FF", "Slice Registers"), ("BRAM", "Block RAM Tile"), ("DSP", "DSPs")):
            r[col] = used(util, name)
        t = re.search(r"WNS\(ns\)[^\n]*\n[^\n]*\n\s*(-?\d+\.\d+)", read(b, "results", v, "timing.rpt") or "")
        if t:
            r["WNS_ns"] = t.group(1)
            r["max_MHz"] = round(1000 / (10 - float(t.group(1))))
        fi = os.path.join(HERE, b, "results", v, "fault_injection.csv")
        if os.path.exists(fi):
            d = list(csv.DictReader(open(fi)))
            last = LAST_CYCLE.get((b, v))
            if last:
                d = [x for x in d if int(x["cycle"]) <= last]
            n, k = len(d), sum(int(x["outcome"]) > 0 for x in d)
            nff = int(read(b, "results", v, "nff.txt"))
            lo, hi = wilson(k, n)
            r.update(injections=n, injected_FF=nff, wrong_pct=round(100 * sum(x["outcome"] == "1" for x in d) / n, 1),
                     hang_pct=round(100 * sum(x["outcome"] == "2" for x in d) / n, 1),
                     fail_pct=round(100 * k / n, 1), exposure=round(nff * k / n, 1),
                     exposure_low=round(nff * lo, 1), exposure_high=round(nff * hi, 1))
        if len(r) > 2 and any(r.get(c) for c in ("LUT", "injections")):
            rows.append(r)

cols = ["block", "flow", "LUT", "FF", "BRAM", "DSP", "WNS_ns", "max_MHz", "injections", "injected_FF",
        "wrong_pct", "hang_pct", "fail_pct", "exposure", "exposure_low", "exposure_high"]
with open(os.path.join(HERE, "results_summary.csv"), "w", newline="") as f:
    w = csv.DictWriter(f, cols, restval="", lineterminator="\n")
    w.writeheader()
    w.writerows(rows)
for r in rows:
    print("  ".join(f"{c}={r[c]}" for c in cols if r.get(c, "") != ""))

try:
    import matplotlib
except ImportError:
    raise SystemExit("results_summary.csv written; install matplotlib for the chart")
matplotlib.use("Agg")
import matplotlib.pyplot as plt

pairs = [t for _, t in BLOCKS if sum(r["block"] == t and "exposure" in r for r in rows) == 2]
fig, axes = plt.subplots(1, len(pairs), figsize=(2.6 * len(pairs), 3.6))
for ax, t in zip(axes, pairs):
    for i, (v, c) in enumerate((("HDL", "#257de0"), ("HLS", "#f47230"))):
        r = next(x for x in rows if x["block"] == t and x["flow"] == v)
        e = r["exposure"]
        ax.bar(i, e, width=0.55, color=c, yerr=[[e - r["exposure_low"]], [r["exposure_high"] - e]], ecolor="#444", capsize=3)
        ax.text(i, r["exposure_high"], f"{e:.0f}", ha="center", va="bottom", fontsize=11)
    ax.set_xticks([0, 1], ["HDL", "HLS"], fontsize=10)
    ax.set_title(t, fontsize=10)
    ax.set_xlim(-0.6, 1.6)
    ax.set_yticks([])
    ax.margins(y=0.12)
    for s in ("top", "right", "left"):
        ax.spines[s].set_visible(False)
    ax.tick_params(length=0)
fig.suptitle("Upset exposure: flip-flops × failure rate (lower is better; each panel has its own scale)", x=0.01, ha="left", fontsize=11)
fig.tight_layout()
fig.savefig(os.path.join(HERE, "upset_exposure.png"), dpi=160)
