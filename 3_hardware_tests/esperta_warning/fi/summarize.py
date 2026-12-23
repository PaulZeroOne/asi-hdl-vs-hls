"""Summarise the fault-injection campaigns of both designs.
Usage (from this folder):  python summarize.py
HLS bar = fixed-point HLS (hls_fx, same arithmetic as the HDL) when it has been run,
otherwise the fp32 version (hls), whose encrypted IP registers are not injected."""
import csv
import math
import re
from collections import Counter, defaultdict

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

LABEL = {0: "masked", 1: "SDC", 2: "hang"}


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
for d, folders in (("hdl", ["hdl"]), ("hls", ["hls_fx", "hls"])):
    for folder in folders:
        try:
            res[d] = load(folder)
            print(f"{d.upper()} results from fi/{folder}")
            break
        except FileNotFoundError:
            print(f"{folder}: no results yet")
if not res:
    raise SystemExit

print(f"\n{'':6}{'FFs':>6}{'runs':>7}{'masked':>10}{'SDC':>18}{'hang':>18}{'FF x fail':>11}")
summary = {}
for d, (rows, names, nff) in res.items():
    n = len(rows)
    c = Counter(int(r["outcome"]) for r in rows)
    fail = (c[1] + c[2]) / n
    summary[d] = (nff, n, c, fail)
    cell = lambda k: f"{100 * c[k] / n:5.1f}% [{100 * wilson(c[k], n)[0]:.1f}-{100 * wilson(c[k], n)[1]:.1f}]"
    print(f"{d.upper():6}{nff:>6}{n:>7}{100 * c[0] / n:>9.1f}%{cell(1):>18}{cell(2):>18}{nff * fail:>11.0f}")
print("\nSDC/hang: % of injected upsets, 95% Wilson interval in brackets.")
print("FF x fail: flip-flop count x failure rate = expected failures per upset rate per flip-flop")
print("(proportional to the design's register error cross-section; compare HDL vs HLS ratio).")

for d, (rows, names, nff) in res.items():
    grp = defaultdict(lambda: [0, 0])
    for r in rows:
        g = re.sub(r"\[\d+\]", "", names.get(int(r["ff_id"]), "?")).strip("\\ ")
        grp[g][0] += 1
        grp[g][1] += int(r["outcome"]) > 0
    worst = sorted(((f / t, t, g) for g, (t, f) in grp.items() if t >= 5), reverse=True)[:5]
    print(f"\n{d.upper()} most sensitive register groups (failure rate, injections):")
    for rate, t, g in worst:
        print(f"  {rate:6.1%}  {t:5d}  {g}")

fig, (ax, bx) = plt.subplots(1, 2, figsize=(10, 4), gridspec_kw={"width_ratios": [2, 1]})
ds = list(summary)
col = {0: "#c8c8c8", 1: "#b3261e", 2: "#f2a33a"}
for i, d in enumerate(ds):
    nff, n, c, fail = summary[d]
    left = 0
    for k in (1, 2, 0):
        v = 100 * c[k] / n
        ax.barh(i, v, left=left, color=col[k], label=LABEL[k] if i == 0 else None)
        if v >= 4:
            ax.text(left + v / 2, i, f"{v:.1f}%", ha="center", va="center", fontsize=9)
        left += v
ax.set_yticks(range(len(ds)), [d.upper() for d in ds])
ax.set_xlabel("Outcome of one injected flip-flop upset (%)")
ax.set_xlim(0, 100)
ax.legend(frameon=False, ncol=3, loc="upper center", bbox_to_anchor=(0.5, 1.15))
vals = [summary[d][0] * summary[d][3] for d in ds]
bx.bar([d.upper() for d in ds], vals, color=["#257de0", "#f47230"][:len(ds)], width=0.6)
for i, v in enumerate(vals):
    bx.text(i, v, f"{v:.0f}", ha="center", va="bottom", fontsize=9)
bx.set_title("FFs x failure rate", fontsize=10)
for a in (ax, bx):
    for s in ("top", "right"):
        a.spines[s].set_visible(False)
fig.tight_layout()
fig.savefig("fi_esperta_hdl_vs_hls.png", dpi=200)
print("\nSaved fi_esperta_hdl_vs_hls.png")
