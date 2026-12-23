"""Summarise the fault-injection campaigns of both designs.
Usage (from this folder):  python summarize.py"""
import csv
import math
import re
from collections import Counter, defaultdict

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

LABEL = {0: "masked", 1: "wrong logits, right class", 3: "wrong cloud decision", 2: "hang"}


def wilson(k, n, z=1.96):
    if n == 0:
        return 0, 0
    p = k / n
    c = (p + z * z / (2 * n)) / (1 + z * z / n)
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / (1 + z * z / n)
    return max(0, c - h), min(1, c + h)


def load(d):
    rows = list(csv.DictReader(open(f"{d}/results.csv")))
    names = {int(r["ff_id"]): r["instance"] for r in csv.DictReader(open(f"{d}/ff_map.csv"))}
    nff = int(open(f"{d}/nff.txt").read())
    return rows, names, nff


res = {}
for d in ("hdl", "hls"):
    try:
        res[d] = load(d)
    except FileNotFoundError:
        print(f"{d}: no results yet")
if not res:
    raise SystemExit

print(f"\n{'':6}{'FFs':>6}{'runs':>7}{'masked':>9}{'right class':>13}{'WRONG CLASS':>20}{'hang':>18}{'FF x critical':>15}")
summary = {}
for d, (rows, names, nff) in res.items():
    n = len(rows)
    c = Counter(int(r["outcome"]) for r in rows)
    fail = (c[2] + c[3]) / n
    summary[d] = (nff, n, c, fail)
    cell = lambda k: f"{100 * c[k] / n:5.1f}% [{100 * wilson(c[k], n)[0]:.1f}-{100 * wilson(c[k], n)[1]:.1f}]"
    print(f"{d.upper():6}{nff:>6}{n:>7}{100 * c[0] / n:>8.1f}%{100 * c[1] / n:>12.1f}%{cell(3):>20}{cell(2):>18}{nff * fail:>15.1f}")
print("\n% of injected upsets, 95% Wilson interval in brackets.")
print("Critical = wrong cloud decision or hang. FF x critical = flip-flop count x critical rate,")
print("proportional to the design's critical register cross-section (compare the HDL/HLS ratio).")

for d, (rows, names, nff) in res.items():
    grp = defaultdict(lambda: [0, 0])
    for r in rows:
        g = re.sub(r"\[\d+\]", "", names.get(int(r["ff_id"]), "?")).strip("\\ ")
        grp[g][0] += 1
        grp[g][1] += int(r["outcome"]) >= 2
    worst = sorted(((f / t, t, g) for g, (t, f) in grp.items() if t >= 5), reverse=True)[:5]
    print(f"\n{d.upper()} most critical register groups (wrong decision or hang, injections):")
    for rate, t, g in worst:
        print(f"  {rate:6.1%}  {t:5d}  {g}")

fig, (ax, bx) = plt.subplots(1, 2, figsize=(10, 4), gridspec_kw={"width_ratios": [2, 1]})
ds = list(summary)
col = {0: "#c8c8c8", 1: "#e8b4b0", 3: "#b3261e", 2: "#f2a33a"}
for i, d in enumerate(ds):
    nff, n, c, fail = summary[d]
    left = 0
    for k in (3, 2, 1, 0):
        v = 100 * c[k] / n
        ax.barh(i, v, left=left, color=col[k], label=LABEL[k] if i == 0 else None)
        if v >= 6:
            ax.text(left + v / 2, i, f"{v:.1f}%", ha="center", va="center", fontsize=9)
        left += v
ax.set_yticks(range(len(ds)), [d.upper() for d in ds])
ax.set_xlabel("Outcome of one injected flip-flop upset (%)")
ax.set_xlim(0, 100)
ax.legend(frameon=False, ncol=2, loc="upper center", bbox_to_anchor=(0.5, 1.24))
vals = [summary[d][0] * summary[d][3] for d in ds]
bx.bar([d.upper() for d in ds], vals, color=["#257de0", "#f47230"][:len(ds)], width=0.6)
for i, v in enumerate(vals):
    bx.text(i, v, f"{v:.1f}", ha="center", va="bottom", fontsize=9)
bx.set_title("FFs x critical rate", fontsize=10)
for a in (ax, bx):
    for s in ("top", "right"):
        a.spines[s].set_visible(False)
fig.tight_layout()
fig.savefig("fi_cloud_hdl_vs_hls.png", dpi=200)
print("\nSaved fi_cloud_hdl_vs_hls.png")
