"""Swap every flip-flop, LUT and DSP block of <version>/netlist.v for its fault-injectable version.
Usage: python prepare.py hdl | hls
Writes netlist_fi.v, cells_ff.csv, cells_cfg.csv, targets.txt (one LUT id and bit per line),
counts.txt (flip-flops, LUT bits, DSP register bits), dsps.txt and dsp_model.v (DSP registers), and
uncovered.txt (storage this method cannot reach)."""
import os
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

# DSP blocks: every register bit that the netlist switches on. The flips go into a copy of AMD's own simulation
# model, made here from the Vivado installation, so the copy stays on this computer.
REGS = [("AREG", 2, "qa_o_reg1", 30), ("AREG", 1, "qa_o_reg2", 30), ("BREG", 2, "qb_o_reg1", 18), ("BREG", 1, "qb_o_reg2", 18),
        ("CREG", 1, "qc_o_reg1", 48), ("DREG", 1, "qd_o_reg1", 25), ("ADREG", 1, "qad_o_reg1", 25), ("MREG", 1, "qmult_o_reg", 43),
        ("PREG", 1, "qp_o_reg1", 48), ("OPMODEREG", 1, "qopmode_o_reg1", 7), ("ALUMODEREG", 1, "qalumode_o_reg1", 4),
        ("INMODEREG", 1, "qinmode_o_reg", 5)]
text = "".join(out)
dsps, targets, new, pos = [], [], [], 0
for m in re.finditer(r"(?<![\w\\$.])DSP48E1\b\s*#\s*\(", text):
    k = match_paren(text, m.end())
    par = text[m.end():k]
    n = len(dsps)
    name = re.match(r"\s*(\\\S+|[\w$]+)", text[k:]).group(1)
    dsps.append(name)
    for r, (p, need, _, width) in enumerate(REGS):
        v = re.search(rf"\.{p}\s*\(\s*(?:32'\w)?(\d+)\s*\)", par)
        used = int(v.group(1)) if v else 1
        if p in ("DREG", "ADREG") and not re.search(r'\.USE_DPORT\s*\(\s*"TRUE"', par):
            used = 0
        if used >= need:
            targets.append((n, r, width))
    new += [text[pos:m.start()], f"FI_DSP48E1 #(.FI_ID({n}),"]
    pos = m.end()
new.append(text[pos:])
if len(re.findall(r"^\s*DSP48E1\b", src, re.M)) != len(dsps):
    sys.exit("some DSP blocks were not recognised in netlist.v")
open(f"{d}/netlist_fi.v", "w").write("".join(new))
dspbits = sum(w for _, _, w in targets)
if dsps:
    fn = os.environ.get("DSP_MODEL") or os.path.join(os.environ.get("XILINX_VIVADO", ""), "data/verilog/src/unisims/DSP48E1.v")
    if not os.path.exists(fn):
        sys.exit(f"DSP simulation model not found: {fn}. Set XILINX_VIVADO to the Vivado folder.")
    model = open(fn, errors="ignore").read()
    missing = [r for _, _, r, _ in REGS if not re.search(rf"\b{r}\b\s*<=", model)]
    if missing:
        sys.exit(f"this Vivado version names the DSP registers differently: {missing}")
    model, n1 = re.subn(r"\bmodule\s+DSP48E1\s*#\s*\(", "module FI_DSP48E1 #(parameter integer FI_ID = 0,", model, count=1)
    if n1 != 1:
        sys.exit("the DSP simulation model has an unexpected header")
    flips = "\n".join(f"        {r}: {reg} <= {reg} ^ ({w}'d1 << tb_fi.fi_bit);" for r, (_, _, reg, w) in enumerate(REGS))
    inject = f"\nalways @(posedge tb_fi.dsp_on) if (tb_fi.fi_id == FI_ID)\n    case (tb_fi.fi_reg)\n{flips}\n    endcase\n"
    i = model.rindex("endmodule")
    # timing checks are not needed and some simulators reject them
    model = re.sub(r"\bspecify\b.*?\bendspecify\b", "", model[:i], flags=re.S) + inject + model[i:]
    open(f"{d}/dsp_model.v", "w").write(model)
else:
    open(f"{d}/dsp_model.v", "w").write("// no DSP blocks in this version\n")
with open(f"{d}/dsps.txt", "w") as f:                      # DSP, register, width
    f.writelines(f"{n} {r} {w}\n" for n, r, w in targets)
with open(f"{d}/cells_dsp.csv", "w") as f:
    f.write("id,type,instance\n")
    f.writelines(f'{n},DSP48E1,"{name}"\n' for n, name in enumerate(dsps))
open(f"{d}/counts.txt", "w").write(f"{len(ffs)} {nbits} {dspbits}\n")

# what stays uncovered
cells = Counter(re.findall(r"^\s*((?:RAMB|RAM|SRL)\w*)\s*(?:#\s*\(|\\|[A-Za-z_])", src, re.M))
with open(f"{d}/uncovered.txt", "w") as f:
    f.writelines(f"{k},{v}\n" for k, v in sorted(cells.items()))
print(f"{d}: {len(ffs)} flip-flops, {len(luts)} LUTs ({nbits} truth-table bits), {len(dsps)} DSP blocks ({dspbits} register bits)")
print("  not covered:", ", ".join(f"{v} x {k}" for k, v in sorted(cells.items())) or "none")
