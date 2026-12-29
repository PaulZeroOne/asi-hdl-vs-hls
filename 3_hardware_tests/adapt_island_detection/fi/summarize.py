"""Tables and plots for both fault-injection campaigns.
Usage (from this folder): python summarize.py            needs matplotlib

fi_1_outcomes.png  masked / SDC / fatal, and the exposure
fi_2_recovery.png  does the design recover by itself after a failure
fi_data.csv        the numbers

masked: no effect.   SDC: silent data corruption, a wrong output with no warning.
fatal : an output never arrives (hang)."""
import bisect
import csv
import math
import os
import re
import sys
from collections import Counter

root = sys.argv[1] if len(sys.argv) > 1 else "."
CARD = "HLS"
KINDS = {"ff": "Flip-flop flips", "cfg": "LUT configuration flips"}
PARTS = ["Data pass-through", "Island counting", "Sums for the centroid", "Divider", "Control and FIFOs"]
FLOW = {"hdl": "#257de0", "hls": "#f47230"}
GREY, SDC, FATAL = "#d5d5d5", "#b3261e", "#f2a33a"


def wilson(k, n, z=1.96):
    if n == 0:
        return 0, 0
    p, d = k / n, 1 + z * z / n
    c, h = p + z * z / (2 * n), z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return max(0, (c - h) / d), (c + h) / d


def part(version, module, name):
    """Sort a cell into one of PARTS from its instance name (HDL) or module and name (HLS)."""
    n = name.strip("\\ ")
    if n.startswith("integ_out_TDATA"):
        return PARTS[0]
    if version == "hdl":
        for p, rx in ((1, r"(nz1|st2|n3|cnt|prev)\b|(nz1|st2|n3|cnt|prev)_"), (2, r"([gh]\d|w[ab]2|sig\d?|pos\d?)(_|\[|$)"),
                      (3, r"(rem|quo|dbit|dividing|diff)")):
            if re.match(rx, n):
                return PARTS[p]
        return PARTS[4]
    if "udiv" in module:
        return PARTS[3]
    if "fifo" in module or "start_for" in module or re.match(r"ap_|i_fu|a_fu|i_\d|a_\d|grp_|mem_reg|mOutPtr|waddr|num_data_cnt|\w+_T(VALID|READY)", n):
        return PARTS[4]
    if re.match(r"(num_islands|in_island|icmp_ln19|empty_|centroid_count)", n):
        return PARTS[1]
    if re.search(r"position|signal|add_ln58|trunc_ln57|product", n) or "mac_" in module or "mul_" in module:
        return PARTS[2]
    if "flow_control" in module:
        return PARTS[4]
    return PARTS[1] if "island_detection_Pipeline" in module else PARTS[2] if "alphas" in module else PARTS[4]


def load(v, k):
    d = os.path.join(root, v)
    size = int(open(f"{d}/counts.txt").read().split()[k == "cfg"])
    rows = [{a: int(b) for a, b in r.items()} for r in csv.DictReader(open(f"{d}/results_{k}.csv"))]
    n = len(rows)
    seen, want = len({(r["cell"], r["bit"]) for r in rows}), size * (1 - (1 - 1 / size) ** n)
    if seen < 0.8 * want:
        sys.exit(f"{v} {k}: only {seen} different targets in {n} runs, about {want:.0f} expected. Random numbers are broken.")
    cells = {int(r["id"]): r for r in csv.DictReader(open(f"{d}/cells_{k}.csv"))}
    names = {i: r["instance"] for i, r in cells.items()}
    if "module" in next(iter(cells.values())):                # stored results carry the module name with them
        owner = {i: r["module"] for i, r in cells.items()}
    else:
        src = open(f"{d}/netlist_fi.v", errors="ignore").read()
        mods = [(m.start(), m.group(1)) for m in re.finditer(r"^module (\S+)", src, re.M)]
        starts = [a for a, _ in mods]
        cell = r"FD\w\w" if k == "ff" else r"LUT\d(?:_2)?"
        owner = {int(m.group(1)): mods[bisect.bisect(starts, m.start()) - 1][1]
                 for m in re.finditer(rf"\bFI_{cell} #\(\.FI_ID\((\d+)\)", src)}
    c = Counter(r["outcome"] for r in rows)
    bad = [r for r in rows if r["outcome"]]
    lo, hi = wilson(len(bad), n)
    eff = Counter("Output missing (fatal)" if r["outcome"] == 2 else
                  "Both" if r["bad_beats"] and r["bad_centroids"] else
                  "Centroid only" if r["bad_centroids"] else "Data only" for r in bad)
    per = Counter()
    top, hit = Counter(), Counter()
    for r in rows:
        p = part(v, owner[r["cell"]], names[r["cell"]])
        g = re.sub(r"(_reg)?(\[\d+\])+|(_i_\d+|_INST|_carry).*|_reg$", "", names[r["cell"]]).strip("\\ ")
        hit[g] += 1
        if r["outcome"]:
            per[p] += 1
            top[g] += 1
    return dict(n=n, size=size, masked=c[0], sdc=c[1], fatal=c[2], bad=len(bad), lo=lo, hi=hi, eff=eff, part=per,
                stay=sum(r["next_event_bad"] for r in bad), rows=rows, top=top, hit=hit)


res = {}
for v in FLOW:
    for k in KINDS:
        try:
            res[v, k] = load(v, k)
        except FileNotFoundError as e:
            print(f"{v} {k}: no results yet ({e.filename})")
if not res:
    sys.exit()
exposure = lambda r, count: r["size"] * count / r["n"]

# ---------------------------------------------------------------- tables
for k, title in KINDS.items():
    print(f"\n{title}\n{'':5}{'bits':>8}{'runs':>7}{'masked':>9}{'SDC':>21}{'fatal':>19}{'exposure (95 % range)':>25}")
    for v in FLOW:
        if (v, k) in res:
            r = res[v, k]
            cell = lambda c: f"{c / r['n']:.1%} ({wilson(c, r['n'])[0]:.1%}-{wilson(c, r['n'])[1]:.1%})"
            print(f"{v.upper():5}{r['size']:8}{r['n']:7}{r['masked'] / r['n']:9.1%}{cell(r['sdc']):>21}{cell(r['fatal']):>19}"
                  f"{exposure(r, r['bad']):8.0f} ({r['size'] * r['lo']:.0f} to {r['size'] * r['hi']:.0f})")
print("\nExposure without the data pass-through (the copy of the input to the output port)")
for k, title in KINDS.items():
    for v in FLOW:
        if (v, k) in res:
            r = res[v, k]
            c = r["bad"] - r["part"][PARTS[0]]
            lo, hi = wilson(c, r["n"])
            print(f"  {title:26}{v.upper()} {exposure(r, c):6.0f} ({r['size'] * lo:.0f} to {r['size'] * hi:.0f})")
for (v, k), r in res.items():
    print(f"\n{v.upper()}, {KINDS[k].lower()}: names behind the most failures (failures / flips there)")
    print("  " + ", ".join(f"{g} {f}/{r['hit'][g]}" for g, f in r["top"].most_common(6)))
for v in FLOW:
    fn = os.path.join(root, v, "uncovered.txt")
    if os.path.exists(fn):
        print(f"\nNot injected in {v.upper()}:", ", ".join(l.strip().replace(",", " ") for l in open(fn)))
if len(res) == 4:
    better = []
    for k in KINDS:
        a, b = res["hdl", k], res["hls", k]
        better.append("HDL" if a["size"] * a["hi"] < b["size"] * b["lo"] else
                      "HLS" if b["size"] * b["hi"] < a["size"] * a["lo"] else "tie")
    verdict = "SUPPORTED" if set(better) == {CARD} else "MIXED" if CARD in better or "tie" in better else "CONTRADICTED"
    print(f"\nLower exposure: flip-flops {better[0]}, configuration {better[1]}. Card said {CARD}: {verdict}"
          "\n(valid only if both versions meet 100 MHz, see PASS_RULE.md)")

# ---------------------------------------------------------------- numbers behind the plots
with open(os.path.join(root, "fi_data.csv"), "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["plot", "flow", "flips", "item", "runs", "count", "exposure"])
    for (v, k), r in res.items():
        for a in ("masked", "sdc", "fatal"):
            w.writerow(["outcomes", v, k, a, r["n"], r[a], round(exposure(r, r[a]), 1) if a != "masked" else ""])
        for a, c in r["eff"].items():
            w.writerow(["effects", v, k, a, r["n"], c, round(exposure(r, c), 1)])
        w.writerow(["effects", v, k, "next event also wrong", r["n"], r["stay"], round(exposure(r, r["stay"]), 1)])
        for a in PARTS:
            w.writerow(["where", v, k, a, r["n"], r["part"][a], round(exposure(r, r["part"][a]), 1)])

try:
    import matplotlib
except ImportError:
    sys.exit("Install matplotlib for the plots")
matplotlib.use("Agg")
import matplotlib.pyplot as plt

plt.rcParams.update({"font.size": 12})
order = [(v, k) for k in KINDS for v in FLOW if (v, k) in res]
pos = {("hdl", "ff"): 0, ("hls", "ff"): 1, ("hdl", "cfg"): 2.9, ("hls", "cfg"): 3.9}


def frame(title, subtitle, right):
    fig, ax = plt.subplots(figsize=(10.5, 4.9))
    fig.subplots_adjust(left=0.08, right=right, top=0.74, bottom=0.04)
    fig.text(0.02, 0.93, title, fontsize=16, fontweight="bold")
    fig.text(0.02, 0.865, subtitle, color="#555")
    ax.set_xlim(0, 100); ax.set_ylim(4.45, -1.0); ax.axis("off")
    for k, t in KINDS.items():
        ax.text(0, pos["hdl", k] - 0.62, t, fontweight="bold")
    for v, k in order:
        ax.text(-1.5, pos[v, k], v.upper(), ha="right", va="center")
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
for key in order:
    r, y, left = res[key], pos[key], 0
    for (q, x, _, c), fill in zip(cols, (GREY, SDC, FATAL)):
        p = 100 * r[q] / r["n"]
        ax.barh(y, p, left=left, color=fill, height=0.72)
        ax.text(x, y, f"{p:.1f}%", ha="center", va="center", color=c)
        left += p
    ax.text(156, y, f"{exposure(r, r['bad']):,.0f}", ha="center", va="center", fontweight="bold", fontsize=14)
save(fig, "fi_1_outcomes.png")

fig, ax = frame("Does the design recover by itself after a failure?", "Share of failures where the next event was also wrong. Lower is better.", 0.90)
for key in order:
    r, y = res[key], pos[key]
    p = 100 * r["stay"] / max(1, r["bad"])
    ax.barh(y, 100, color="#eeeeee", height=0.72)
    ax.barh(y, p, color=FLOW[key[0]], height=0.72)
    ax.text(101.5, y, f"{p:.0f}%", va="center", fontweight="bold", fontsize=14)
save(fig, "fi_2_recovery.png")
