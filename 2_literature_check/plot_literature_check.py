"""Rebuilds the literature-check chart and prints the agreement.
Usage (from this folder):  python plot_literature_check.py   (needs pandas, openpyxl, matplotlib)"""
import pandas as pd, matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
df = pd.read_excel("../1_card/ASI_card_v2.4_calculator.xlsx", sheet_name="Literature", header=5)
df = df[df.Block.notna() & df["Published flow"].notna()].copy()
df["T"] = df["T (paper card)"]
ok = df["Agree v2.4"] == 1
df["type"] = "Outlier"
df.loc[ok & (df["Published flow"] == "HDL"), "type"] = "Accepted HDL"
df.loc[ok & (df["Published flow"] == "HLS"), "type"] = "Accepted HLS"
C = {"Accepted HDL": "#257de0", "Accepted HLS": "#f47230", "Outlier": "#b3261e"}
Y = {"Accepted HLS": 2, "Accepted HDL": 1, "Outlier": 0}
plt.rcParams.update({"font.family": "DejaVu Sans", "font.size": 10})
fig, ax = plt.subplots(figsize=(12, 5.2))
ax.axvspan(10, 27, color="#257de0", alpha=0.07, lw=0); ax.axvspan(27, 33, color="#ececec", lw=0); ax.axvspan(33, 50, color="#f47230", alpha=0.07, lw=0)
for x, t, c in [(18.5, "Card: HDL", "#257de0"), (30, "Uncertain band", "#6b6b6b"), (41.5, "Card: HLS", "#f47230")]:
    ax.text(x, 2.62, t, ha="center", fontsize=10, color=c, fontweight="bold")
step = 0.075
for t, d in df.groupby("type"):
    for T, g in d.groupby("T"):
        n = len(g); rows = min(n, 6); cols = -(-n // rows)
        for k in range(n):
            c, r = divmod(k, rows); nr = min(rows, n - c * rows)
            ax.scatter(T + (c - (cols - 1) / 2) * 0.3, Y[t] + (r - (nr - 1) / 2) * 0.11, s=70, color=C[t],
                       edgecolor="white", linewidth=0.8, zorder=3)
counts = df.type.value_counts()
def kappa(d):
    a, b = d["DECISION"], d["Published flow"]
    po = (a == b).mean(); pe = sum((a == f).mean() * (b == f).mean() for f in ("HDL", "HLS"))
    return (po - pe) / (1 - pe)
scored = df[~df["Decided by"].str.startswith("gate")]
for name, d in [("all blocks", df), ("scored blocks", scored)] + [(f"scored, {k} set", g) for k, g in scored.groupby("Set")]:
    print(f"{name}: {int(d['Agree v2.4'].sum())}/{len(d)}, kappa {kappa(d):.2f}")
ax.set_yticks([2, 1, 0])
ax.set_yticklabels([f"Accepted HLS  (n={counts['Accepted HLS']})", f"Accepted HDL  (n={counts['Accepted HDL']})", f"Outliers  (n={counts['Outlier']})"], fontsize=10.5)
for lab, t in zip(ax.get_yticklabels(), ["Accepted HLS", "Accepted HDL", "Outlier"]): lab.set_color(C[t]); lab.set_fontweight("bold")
ax.set_xlim(10, 50); ax.set_ylim(-0.75, 2.85); ax.set_xticks(range(10, 51, 5))
ax.set_xlabel("Paper-card total T")
for s in ["top", "right", "left"]: ax.spines[s].set_visible(False)
ax.tick_params(axis="y", length=0)
for yy in (0.5, 1.5): ax.axhline(yy, color="#dddddd", lw=0.8)
fig.suptitle("ASI card v2.4 vs 52 published blocks", x=0.01, ha="left", fontsize=13.5, fontweight="bold")
fig.text(0.01, 0.89, f"Card matches the published flow in {int(ok.sum())} of {len(df)} blocks (κ {kappa(df):.2f}).", fontsize=10, color="#6b6b6b")
fig.tight_layout(rect=(0, 0, 1, 0.88))
fig.savefig("literature_check.png", dpi=200)
print(counts)
