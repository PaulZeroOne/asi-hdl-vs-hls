"""Tables and plots for the fault-injection campaigns.
Usage (from this folder): python summarize.py            needs matplotlib

fi_1_outcomes.png  masked / SDC / fatal, and the exposure
fi_2_recovery.png  does the design recover by itself after a failure
fi_data.csv        the numbers

masked: no effect.   SDC: silent data corruption, a wrong output with no warning.
fatal : an output never arrives (hang)."""
import csv
import math
import os
import re
import sys
from collections import Counter

root = sys.argv[1] if len(sys.argv) > 1 else "."
CARD = "HLS"
KINDS = {"ff": "Flip-flop flips", "ram": "RAM content flips", "cfg": "LUT configuration flips"}
COLUMN = {"ff": 0, "cfg": 1, "ram": 2}                       # position in counts.txt
FLOW = {"hdl": "#257de0", "hls": "#f47230"}
GREY, SDC, FATAL = "#d5d5d5", "#b3261e", "#f2a33a"


def wilson(k, n, z=1.96):
    p, d = k / n, 1 + z * z / n
    c, h = p + z * z / (2 * n), z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return max(0, (c - h) / d), (c + h) / d


def load(v, k):
    d = os.path.join(root, v)
    size = int(open(f"{d}/counts.txt").read().split()[COLUMN[k]])
    if size == 0:
        return None                                           # nothing of this kind in this version
    rows = [{a: int(b) for a, b in r.items()} for r in csv.DictReader(open(f"{d}/results_{k}.csv"))]
    n = len(rows)
    seen, want = len({(r["cell"], r["bit"], r["word"]) for r in rows}), size * (1 - (1 - 1 / size) ** n)
    if seen < 0.8 * want:
        sys.exit(f"{v} {k}: only {seen} different targets in {n} runs, about {want:.0f} expected. Random numbers are broken.")
    if k == "ram":
        names = [f"RAM {i}" for i in range(len(open(f"{d}/rams.txt").readlines()))]
    else:
        names = [r["instance"] for r in csv.DictReader(open(f"{d}/cells_{k}.csv"))]
    c = Counter(r["outcome"] for r in rows)
    bad = [r for r in rows if r["outcome"]]
    group = lambda r: re.sub(r"(_reg)?(\[\d+\])+|(_i_\d+|_INST|_carry).*|_reg$", "", names[r["cell"]]).strip("\\ ")
    lo, hi = wilson(len(bad), n)
    return dict(n=n, size=size, masked=c[0], sdc=c[1], fatal=c[2], bad=len(bad), exp=size * len(bad) / n,
                lo=size * lo, hi=size * hi, stay=sum(r["next_event_bad"] for r in bad),
                top=Counter(map(group, bad)), hit=Counter(map(group, rows)))


res = {}
for v in FLOW:
    for k in KINDS:
        try:
            res[v, k] = load(v, k)
        except FileNotFoundError as e:
            print(f"{v} {k}: no results yet ({e.filename})")
if not any(res.values()):
    sys.exit()

# ---------------------------------------------------------------- tables
for k, title in KINDS.items():
    print(f"\n{title}\n{'':5}{'bits':>8}{'runs':>7}{'masked':>9}{'SDC':>8}{'fatal':>8}{'exposure (95 % range)':>27}")
    for v in FLOW:
        r = res.get((v, k))
        if r:
            print(f"{v.upper():5}{r['size']:8}{r['n']:7}{r['masked'] / r['n']:9.1%}{r['sdc'] / r['n']:8.1%}{r['fatal'] / r['n']:8.1%}"
                  f"{r['exp']:10.0f} ({r['lo']:.0f} to {r['hi']:.0f})")
        elif (v, k) in res:
            print(f"{v.upper():5}{0:8}   (none in this version)")
for (v, k), r in res.items():
    if r and k != "ram":
        print(f"\n{v.upper()}, {KINDS[k].lower()}: names behind the most failures (failures / flips there)")
        print("  " + ", ".join(f"{g} {f}/{r['hit'][g]}" for g, f in r["top"].most_common(6)))
for v in FLOW:
    fn = os.path.join(root, v, "uncovered.txt")
    if os.path.exists(fn):
        print(f"\nNot injected in the {v.upper()} netlist:", ", ".join(l.strip().replace(",", " ") for l in open(fn)))


def total(v, kinds):
    """Exposure of several kinds added together, with its 95 % range."""
    rs = [res[v, k] for k in kinds if res[v, k]]
    e = sum(r["exp"] for r in rs)
    return (e, e - math.sqrt(sum((r["exp"] - r["lo"]) ** 2 for r in rs)), e + math.sqrt(sum((r["hi"] - r["exp"]) ** 2 for r in rs)))


if len(res) == 6:
    better = []
    print("\nExposure used for the verdict (95 % range)")
    for title, kinds in (("Stored data (flip-flops + RAM)", ("ff", "ram")), ("LUT configuration", ("cfg",))):
        a, b = total("hdl", kinds), total("hls", kinds)
        better.append("HDL" if a[2] < b[1] else "HLS" if b[2] < a[1] else "tie")
        print(f"  {title:32}HDL {a[0]:.0f} ({a[1]:.0f} to {a[2]:.0f})   HLS {b[0]:.0f} ({b[1]:.0f} to {b[2]:.0f})   lower: {better[-1]}")
    other = "HDL" if CARD == "HLS" else "HLS"
    verdict = "SUPPORTED" if set(better) == {CARD} else "CONTRADICTED" if set(better) == {other} else "MIXED"
    print(f"Card said {CARD}: {verdict}  (valid only if both versions meet 100 MHz, see PASS_RULE.md)")

with open(os.path.join(root, "fi_data.csv"), "w", newline="") as f:
    w = csv.writer(f)
    w.writerow("flow,flips,bits,runs,masked,sdc,fatal,next_event_also_wrong,exposure,exposure_low,exposure_high".split(","))
    for (v, k), r in res.items():
        if r:
            w.writerow([v, k] + [r[a] for a in ("size", "n", "masked", "sdc", "fatal", "stay")] + [round(r[a], 1) for a in ("exp", "lo", "hi")])

try:
    import matplotlib
except ImportError:
    sys.exit("Install matplotlib for the plots")
matplotlib.use("Agg")
import matplotlib.pyplot as plt

plt.rcParams.update({"font.size": 12})
kinds = [k for k in KINDS if any(res.get((v, k)) for v in FLOW)]
pos = {(v, k): 2.9 * i + j for i, k in enumerate(kinds) for j, v in enumerate(FLOW)}


def frame(title, subtitle, right):
    bottom = 2.9 * (len(kinds) - 1) + 1.55
    height = 1.25 + 0.67 * (bottom + 1)
    fig, ax = plt.subplots(figsize=(10.5, height))
    fig.subplots_adjust(left=0.08, right=right, top=1 - 1.25 / height, bottom=0.02)
    fig.text(0.02, 1 - 0.38 / height, title, fontsize=16, fontweight="bold")
    fig.text(0.02, 1 - 0.70 / height, subtitle, color="#555")
    ax.set_xlim(0, 100); ax.set_ylim(bottom, -1.0); ax.axis("off")
    for k in kinds:
        ax.text(0, pos["hdl", k] - 0.62, KINDS[k], fontweight="bold")
        for v in FLOW:
            ax.text(-1.5, pos[v, k], v.upper(), ha="right", va="center")
            if (v, k) in res and res[v, k] is None:
                ax.text(0, pos[v, k], "none in this version", va="center", color="#777", style="italic")
    return fig, ax


def save(fig, name):
    try:
        fig.savefig(os.path.join(root, name), dpi=170)
        print("Saved", name)
    except OSError as e:
        print("Could not save", name, e)
    plt.close(fig)


print()
fig, ax = frame("What happens after one bit-flip", "Share of injected flips. Exposure = number of bits × failure rate; lower is better.", 0.60)
cols = (("masked", 108, "Masked", "#777"), ("sdc", 124, "SDC", SDC), ("fatal", 138, "Fatal", "#b36b00"))
for q, x, t, c in cols:
    ax.text(x, -0.62, t, ha="center", color=c, fontweight="bold")
ax.text(156, -0.62, "Exposure", ha="center", fontweight="bold")
for key, y in pos.items():
    r, left = res.get(key), 0
    if not r:
        continue
    for (q, x, _, c), fill in zip(cols, (GREY, SDC, FATAL)):
        p = 100 * r[q] / r["n"]
        ax.barh(y, p, left=left, color=fill, height=0.72)
        ax.text(x, y, f"{p:.1f}%", ha="center", va="center", color=c)
        left += p
    ax.text(156, y, f"{r['exp']:,.0f}", ha="center", va="center", fontweight="bold", fontsize=14)
save(fig, "fi_1_outcomes.png")

fig, ax = frame("Does the design recover by itself after a failure?", "Share of failures where the next event was also wrong. Lower is better.", 0.90)
for key, y in pos.items():
    r = res.get(key)
    if not r:
        continue
    p = 100 * r["stay"] / max(1, r["bad"])
    ax.barh(y, 100, color="#eeeeee", height=0.72)
    ax.barh(y, p, color=FLOW[key[0]], height=0.72)
    ax.text(101.5, y, f"{p:.0f}%", va="center", fontweight="bold", fontsize=14)
save(fig, "fi_2_recovery.png")
