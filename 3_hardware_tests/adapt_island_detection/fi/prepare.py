"""Swap every flip-flop and LUT of <version>/netlist.v for its fault-injectable version.
Usage: python prepare.py hdl | hls
Writes netlist_fi.v, cells_ff.csv, cells_cfg.csv, targets.txt (one LUT id and bit per line),
counts.txt (flip-flops, LUT bits) and uncovered.txt (storage this method cannot reach)."""
import re
import sys
from collections import Counter

d = sys.argv[1]
src = open(f"{d}/netlist.v", errors="ignore").read()
pat = re.compile(r"(?<![\w\\$.])(FDRE|FDSE|FDCE|FDPE|LUT[1-6]_2|LUT[1-6])\b(\s*)(#\s*\(|(?=\\|[A-Za-z_]))")
out, pos, ffs, luts = [], 0, [], []


def match_paren(s, i):
    depth = 1
    while depth:
        depth += {"(": 1, ")": -1}.get(s[i], 0)
        i += 1
    return i


for m in pat.finditer(src):
    kind, i = m.group(1), m.end()
    table = ffs if kind.startswith("FD") else luts
    if m.group(3).startswith("#"):
        k = match_paren(src, i)
        head = f"FI_{kind} #(.FI_ID({len(table)}),"
    else:
        k = i
        head = f"FI_{kind} #(.FI_ID({len(table)})) "
    name = re.match(r"\s*(\\\S+|[\w$]+)", src[k:]).group(1)
    table.append((kind, name))
    out += [src[pos:m.start()], head]
    pos = i
out.append(src[pos:])
open(f"{d}/netlist_fi.v", "w").write("".join(out))

bits = lambda t: 64 if t == "LUT6_2" else 2 ** int(t[3])
for fn, table in (("ff", ffs), ("cfg", luts)):
    with open(f"{d}/cells_{fn}.csv", "w") as f:
        f.write("id,type,instance\n")
        f.writelines(f'{n},{t},"{name}"\n' for n, (t, name) in enumerate(table))
with open(f"{d}/targets.txt", "w") as f:
    f.writelines(f"{n} {b}\n" for n, (t, _) in enumerate(luts) for b in range(bits(t)))
nbits = sum(bits(t) for t, _ in luts)
open(f"{d}/counts.txt", "w").write(f"{len(ffs)} {nbits}\n")

# what stays uncovered
cells = Counter(re.findall(r"^\s*((?:DSP48|RAMB|RAM|SRL)\w*)\s*(?:#\s*\(|\\|[A-Za-z_])", src, re.M))
dsp_bits = 0
for m in re.finditer(r"DSP48E1\s*#\s*\(", src):
    p = src[m.end():match_paren(src, m.end())]
    g = lambda k: int((re.search(rf"\.{k}\((\d+)\)", p) or [0, 1])[1])
    dsp_bits += 30 * g("AREG") + 18 * g("BREG") + 48 * g("CREG") + 43 * g("MREG") + 48 * g("PREG")
with open(f"{d}/uncovered.txt", "w") as f:
    f.writelines(f"{k},{v}\n" for k, v in sorted(cells.items()))
    f.write(f"dsp_register_bits_at_most,{dsp_bits}\n")
print(f"{d}: {len(ffs)} flip-flops and {len(luts)} LUTs ({nbits} truth-table bits) ready for injection")
print("  not covered:", ", ".join(f"{v} x {k}" for k, v in sorted(cells.items())) or "none",
      f"(up to {dsp_bits} DSP register bits)" if dsp_bits else "")
if "regslice" in src:
    print("  WARNING: Vitis register slices found at the ports. The paper's stage has none and they dominate the"
          "\n  results. Check that register_mode=off is still in hls/isl.cpp and rerun the HLS step.")
