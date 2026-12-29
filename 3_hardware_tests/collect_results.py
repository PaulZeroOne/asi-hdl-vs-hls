"""Rebuilds the results table and the comparison chart from the raw files in each block's results/ folder.
Usage (from this folder):  python collect_results.py        (needs matplotlib for the chart)
results_summary.csv: area, timing and exposure per version.   hls_vs_hdl.png: HLS exposure divided by HDL exposure."""
import csv
import math
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
BLOCKS = [("adapt_island_detection", "ADAPT island detection", "HLS"), ("adapt_front_end", "ADAPT front end", "HLS"),
          ("esperta_warning", "ESPERTA storm warning", "HDL"), ("star_tracker_centroiding", "Star-tracker centroiding", "HLS")]
KINDS = {"ff": 0, "cfg": 1, "ram": 2, "dsp": 2}               # position of the number of bits in counts.txt
GROUPS = {"stored": ("ff", "ram", "dsp"), "config": ("cfg",)}


def read(*p):
    p = os.path.join(HERE, *p)
    return open(p, encoding="utf-8", errors="replace").read() if os.path.exists(p) else ""


def wilson(k, n, z=1.96):
    p, d = k / n, 1 + z * z / n
    c, h = p + z * z / (2 * n), z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return (c - h) / d, (c + h) / d


def exposure(block, v, kinds):
    """Bits x failure rate, summed over the kinds of flips, with the 95 % range."""
    e = down = up = 0
    for k in kinds:
        text = read(block, "results", v, f"results_{k}.csv")
        if not text:
            continue
        size = int(read(block, "results", v, "counts.txt").split()[KINDS[k]])
        rows = list(csv.DictReader(text.splitlines()))
        n, bad = len(rows), sum(r["outcome"] != "0" for r in rows)
        lo, hi = wilson(bad, n)
        e += size * bad / n
        down += (size * (bad / n - lo)) ** 2
        up += (size * (hi - bad / n)) ** 2
    return e, e - math.sqrt(down), e + math.sqrt(up)


def verdict(card, better):
    other = "HDL" if card == "HLS" else "HLS"
    return "supported" if set(better) == {card} else "contradicted" if set(better) == {other} else "mixed"


table, chart = [], []
for block, title, card in BLOCKS:
    better, res = [], {}
    for g, kinds in GROUPS.items():
        a, b = (exposure(block, v, kinds) for v in ("hdl", "hls"))
        res[g] = {"hdl": a, "hls": b}
        better.append("HDL" if a[2] < b[1] else "HLS" if b[2] < a[1] else "tie")
        # range of the ratio, from the relative errors of both numbers
        r = b[0] / a[0]
        lo = r * math.exp(-math.hypot(math.log(b[0] / b[1]), math.log(a[2] / a[0])))
        hi = r * math.exp(math.hypot(math.log(b[2] / b[0]), math.log(a[0] / a[1])))
        chart.append((g, title, r, lo, hi, better[-1]))
    for v in ("hdl", "hls"):
        util, row = read(block, "results", v, "utilization.rpt"), dict(block=title, version=v.upper())
        for col, name in (("LUT", "Slice LUTs"), ("FF", "Slice Registers"), ("BRAM", "Block RAM Tile"), ("DSP", "DSPs")):
            row[col] = re.search(rf"\|\s*{name}\*?\s*\|\s*([\d.]+)", util).group(1)
        slack = float(re.search(r"WNS\(ns\)[^\n]*\n[^\n]*\n\s*(-?\d+\.\d+)", read(block, "results", v, "timing.rpt")).group(1))
        row.update(slack_ns=slack, meets_100MHz="yes" if slack >= 0 else "no")
        for g in GROUPS:
            row.update({g: round(res[g][v][0], 1), g + "_low": round(res[g][v][1], 1), g + "_high": round(res[g][v][2], 1)})
        row.update(card=card, lower_stored=better[0], lower_config=better[1], verdict=verdict(card, better))
        table.append(row)

with open(os.path.join(HERE, "results_summary.csv"), "w", newline="") as f:
    w = csv.DictWriter(f, table[0].keys(), lineterminator="\n")
    w.writeheader()
    w.writerows(table)
num = lambda x: f"{x:,.1f}" if x < 10 else f"{x:,.0f}"
for r in table:
    print(f"{r['block']:26}{r['version']}  LUT {r['LUT']:>5} FF {r['FF']:>5} BRAM {r['BRAM']:>4} DSP {r['DSP']:>3}  slack {r['slack_ns']:.2f} ns"
          f"  stored {num(r['stored']):>6}  config {num(r['config']):>7}  card {r['card']}: {r['verdict']}")

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

HDL, HLS, TIE = "#257de0", "#f47230", "#888888"
plt.rcParams.update({"font.size": 11})
fig, axes = plt.subplots(1, 2, figsize=(11, 4.1), sharey=True)
fig.subplots_adjust(left=0.2, right=0.98, top=0.72, bottom=0.17, wspace=0.08)
fig.text(0.015, 0.93, "Which version fails less often after a bit-flip?", fontsize=15, fontweight="bold")
fig.text(0.015, 0.865, "Each dot is the HLS exposure divided by the HDL exposure. Line: 95 % range.", color="#555")
for ax, (g, name) in zip(axes, (("stored", "Stored data"), ("config", "LUT configuration"))):
    rows = [c for c in chart if c[0] == g]
    for y, (_, _, r, lo, hi, b) in enumerate(rows):
        col = {"HDL": HDL, "HLS": HLS, "tie": TIE}[b]
        ax.plot([lo, hi], [y, y], color=col, lw=2.5, solid_capstyle="round")
        ax.plot(r, y, "o", color=col, ms=10)
        ax.text(r, y - 0.24, f"{r:.1f}×", ha="center", va="bottom", fontweight="bold")
    ax.axvline(1, color="#333", lw=1)
    ax.set_xscale("log"); ax.set_xlim(0.2, 5); ax.set_ylim(len(rows) - 0.5, -0.75)
    ax.set_xticks([0.25, 0.5, 1, 2, 4], ["¼", "½", "same", "2×", "4×"]); ax.minorticks_off()
    ax.set_yticks(range(len(rows)), [c[1] for c in rows]); ax.tick_params(length=0)
    ax.grid(axis="x", color="#eee"); ax.set_axisbelow(True)
    for s in ("top", "right", "left"):
        ax.spines[s].set_visible(False)
    ax.set_title(name, loc="center", fontweight="bold", pad=22, fontsize=12)
    ax.text(0.02, 1.02, "◄ HLS better", transform=ax.transAxes, color="#b34a12")
    ax.text(0.98, 1.02, "HDL better ►", transform=ax.transAxes, ha="right", color="#1b5fae")
fig.savefig(os.path.join(HERE, "hls_vs_hdl.png"), dpi=170)
