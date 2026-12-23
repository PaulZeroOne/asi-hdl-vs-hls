"""Swap every flip-flop primitive in <design>/netlist.v for an FI_* cell.
Writes <design>/netlist_fi.v, ff_map.csv (id, type, instance) and nff.txt.
Usage: python prepare.py hdl   |   python prepare.py hls"""
import re
import sys
from collections import Counter

d = sys.argv[1]
src = open(f"{d}/netlist.v", errors="ignore").read()
FF = ("FDRE", "FDSE", "FDCE", "FDPE")
pat = re.compile(r"(?<![\w\\$])(FDRE|FDSE|FDCE|FDPE)\b(\s*)(#\s*\(|(?=\\|\w))")
out, pos, ffs = [], 0, []


def skip_ws(s, i):
    while i < len(s) and s[i].isspace():
        i += 1
    return i


# encrypted IP sections cannot be edited: skip them
prot = [m.span() for m in re.finditer(r"`pragma protect begin_protected.*?`pragma protect end_protected", src, re.S)]

for m in pat.finditer(src):
    if any(a <= m.start() < b for a, b in prot):
        continue
    i = m.end()
    if m.group(3).startswith("#"):           # FDRE #( ... ) name (
        depth, j = 1, i
        while depth:
            depth += {"(": 1, ")": -1}.get(src[j], 0)
            j += 1
        k = skip_ws(src, j)
        new_head = f"FI_{m.group(1)}{m.group(2)}#(.FI_ID({len(ffs)}),"
    else:                                     # FDRE name (
        k = i
        new_head = f"FI_{m.group(1)} #(.FI_ID({len(ffs)})) "
    name = re.match(r"(\\\S+|[\w$]+)", src[k:]).group(1)
    ffs.append((m.group(1), name))
    out.append(src[pos:m.start()])
    out.append(new_head)
    pos = i
out.append(src[pos:])
open(f"{d}/netlist_fi.v", "w").write("".join(out))
with open(f"{d}/ff_map.csv", "w") as f:
    f.write("ff_id,type,instance\n")
    for n, (t, name) in enumerate(ffs):
        f.write(f'{n},{t},"{name}"\n')
open(f"{d}/nff.txt", "w").write(f"{len(ffs)}\n")

cells = Counter(re.findall(r"^\s*(\w+)\s*(?:#\s*\(|\\|[A-Za-z_])", src, re.M))
other = {k: v for k, v in cells.items() if re.match(r"(DSP48|SRL|RAM|RAMB)", k)}
print(f"{d}: {len(ffs)} flip-flops instrumented "
      f"({', '.join(f'{t} {c}' for t, c in Counter(t for t, _ in ffs).items())})")
if other:
    print("  Not instrumented (internal state not reachable):",
          ", ".join(f"{k} x{v}" for k, v in sorted(other.items())))

# coverage: instrumented flip-flops against Vivado's own count
try:
    m = re.search(r"\|\s*(?:Slice|CLB) Registers\s*\|\s*(\d+)", open(f"{d}/utilization.rpt", errors="ignore").read())
    total = int(m.group(1))
    print(f"  Coverage: {len(ffs)} of {total} flip-flops ({100 * len(ffs) / total:.0f}%), {len(prot)} encrypted sections")
    if len(ffs) < 0.95 * total:
        print("  WARNING: flip-flops inside encrypted IP are NOT injected. Do not compare this design's")
        print("  failure rate or FF x fail with a fully covered design.")
except (OSError, AttributeError):
    pass
