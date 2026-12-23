"""Compare Vivado implementation reports of the HDL and HLS ESPERTA designs.

Usage (from this folder):
    python compare_reports.py
    python compare_reports.py --hdl hdl/reports --hls hls/fir_hls_prj --clock 10

It searches each folder (and subfolders) for the routed utilization and timing
reports, falls back to the HLS *_export.rpt summary, prints a table and saves
esperta_hdl_vs_hls.png.
"""
import argparse
import glob
import os
import re

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

RES_ROWS = {  # metric -> row names Vivado uses (7-series first)
    "LUT": ["Slice LUTs", "CLB LUTs"],
    "FF": ["Slice Registers", "CLB Registers"],
    "DSP": ["DSPs"],
    "BRAM": ["Block RAM Tile"],
}


def find(folder, patterns):
    for pat in patterns:
        hits = sorted(glob.glob(os.path.join(folder, "**", pat), recursive=True))
        if hits:
            return hits[0]
    return None


def parse_utilization(path):
    out = {}
    for line in open(path, errors="ignore"):
        cells = [c.strip() for c in line.split("|")]
        if len(cells) < 3:
            continue
        for key, names in RES_ROWS.items():
            if key not in out and cells[1] in names:
                try:
                    out[key] = float(cells[2])
                except ValueError:
                    pass
    return out


def parse_wns(path):
    lines = open(path, errors="ignore").read().splitlines()
    for i, line in enumerate(lines):
        if "WNS(ns)" in line:
            for nxt in lines[i + 1:i + 4]:
                nums = re.findall(r"-?\d+\.\d+", nxt)
                if nums:
                    return float(nums[0])
    return None


def parse_hls_export(path):
    """Vitis HLS export summary: 'LUT: 123', 'CP achieved post-implementation: 4.2'."""
    text = open(path, errors="ignore").read()
    out = {}
    for key, tag in [("LUT", "LUT"), ("FF", "FF"), ("DSP", "DSP"), ("BRAM", "BRAM")]:
        m = re.search(rf"^\s*{tag}\s*:\s*(\d+)", text, re.M)
        if m:
            out[key] = float(m.group(1))
    m = re.search(r"CP achieved post-implementation\s*:\s*([\d.]+)", text)
    cp = float(m.group(1)) if m else None
    return out, cp


def collect(name, folder, clock):
    util = find(folder, ["utilization.rpt", "*utilization_routed*.rpt", "*util*routed*.rpt"])
    timing = find(folder, ["timing.rpt", "*timing_summary_routed*.rpt", "*timing*routed*.rpt"])
    res, wns = {}, None
    if util:
        res = parse_utilization(util)
    if timing:
        wns = parse_wns(timing)
    if not res or wns is None:
        export = find(folder, ["*export.rpt"])
        if export:
            r2, cp = parse_hls_export(export)
            res = res or r2
            if wns is None and cp:
                wns = clock - cp
    print(f"{name}: utilization={util}\n{' ' * len(name)}  timing={timing}")
    if not res:
        raise SystemExit(f"No utilization numbers found for {name} under {folder}")
    fmax = 1000.0 / (clock - wns) if wns is not None else None
    return res, wns, fmax


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--hdl", default="hdl/reports")
    ap.add_argument("--hls", default="hls")
    ap.add_argument("--clock", type=float, default=10.0, help="target clock period in ns")
    ap.add_argument("--out", default="esperta_hdl_vs_hls.png")
    a = ap.parse_args()

    data = {"HDL": collect("HDL", a.hdl, a.clock), "HLS": collect("HLS", a.hls, a.clock)}

    keys = ["LUT", "FF", "DSP", "BRAM"]
    print(f"\n{'':8}{'HDL':>10}{'HLS':>10}{'HLS/HDL':>10}")
    for k in keys:
        h, s = data["HDL"][0].get(k, 0), data["HLS"][0].get(k, 0)
        ratio = f"{s / h:.2f}" if h else "-"
        print(f"{k:8}{h:>10.0f}{s:>10.0f}{ratio:>10}")
    for label, idx, fmt in [("WNS ns", 1, "{:.3f}"), ("Fmax MHz", 2, "{:.0f}")]:
        vals = [data[d][idx] for d in ("HDL", "HLS")]
        print(f"{label:8}" + "".join(f"{(fmt.format(v) if v is not None else '-'):>10}" for v in vals))

    col = {"HDL": "#257de0", "HLS": "#f47230"}
    fig, (ax, bx) = plt.subplots(1, 2, figsize=(10, 4), gridspec_kw={"width_ratios": [3, 1]})
    w = 0.38
    for j, d in enumerate(["HDL", "HLS"]):
        vals = [data[d][0].get(k, 0) for k in keys]
        xs = [i + (j - 0.5) * w for i in range(len(keys))]
        ax.bar(xs, vals, w, color=col[d], label=d)
        for x, v in zip(xs, vals):
            ax.text(x, v, f"{v:.0f}", ha="center", va="bottom", fontsize=9)
    ax.set_xticks(range(len(keys)), keys)
    ax.set_ylabel("Count")
    ax.set_title("Resources after routing")
    ax.legend(frameon=False)

    fm = [data[d][2] or 0 for d in ("HDL", "HLS")]
    bx.bar(["HDL", "HLS"], fm, color=[col["HDL"], col["HLS"]], width=0.6)
    for i, v in enumerate(fm):
        bx.text(i, v, f"{v:.0f}", ha="center", va="bottom", fontsize=9)
    bx.axhline(1000 / a.clock, color="#6b6b6b", ls=":", lw=1)
    bx.set_title("Fmax (MHz)")
    for axis in (ax, bx):
        for s in ("top", "right"):
            axis.spines[s].set_visible(False)
    fig.suptitle("multi-ESPERTA SEP warning: hand-written HDL vs Vitis HLS (xc7a35t, 10 ns target)", fontsize=11)
    fig.tight_layout()
    fig.savefig(a.out, dpi=200)
    print(f"\nSaved {a.out}")


if __name__ == "__main__":
    main()
