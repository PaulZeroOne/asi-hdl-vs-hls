"""Swap every flip-flop and LUT of <version>/netlist.v for its fault-injectable version, and give every
RAM in the Verilog that Vitis generated a port for flipping one stored bit (written to <version>/ram/).
Usage: python prepare.py hdl | hls
Writes netlist_fi.v, cells_ff.csv, cells_cfg.csv, targets.txt (one LUT id and bit per line),
counts.txt (flip-flops, LUT bits, RAM bits), rams.txt (words and width of every RAM) and uncovered.txt (storage this method cannot reach)."""
import glob
import os
import re
import shutil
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

# RAMs: <signal>[0:words-1] with a ram_style attribute, one per module. BRAM contents start at 0 as on the FPGA.
rams = []
shutil.rmtree(f"{d}/ram", ignore_errors=True)
if d == "hls":
    os.makedirs(f"{d}/ram")
    files = {f: open(f).read() for f in glob.glob("../hls/afe_hls_prj/sol1/syn/verilog/*.v")}
    whole = "\n".join(files.values())
    for fn, text in sorted(files.items()):
        for m in re.finditer(r"\bmodule\s+(\w+)(.*?)\bendmodule", text, re.S):
            mod, body = m.groups()
            a = re.search(r"ram_style\s*=[^*]*\*\)\s*reg\s*\[(\w+)\s*-\s*1\s*:\s*0\]\s*(\w+)\s*\[\s*0\s*:\s*(\w+)\s*-\s*1\s*\]", body)
            if not a:
                continue
            if len(re.findall(rf"^\s*{mod}\b(?!\s*;)", whole, re.M)) != 1:
                sys.exit(f"{mod} is used more than once; the RAM part of prepare.py needs one module per RAM")
            val = lambda p: int(re.search(rf"\b{p}\s*=\s*(\d+)", body).group(1))
            width, name, words = val(a.group(1)), a.group(2), val(a.group(3))
            # FIFOs: the wrapper keeps DEPTH - 1 words here, the last one is in the output register
            owner = re.search(rf"\bmodule\s+{mod[:-4]}\b", whole) if mod.endswith("_ram") else None
            if owner:
                words -= 1
            inject = f"""
    integer fi_k;
    initial for (fi_k = 0; fi_k < {words}; fi_k = fi_k + 1) {name}[fi_k] = 0;
    always @(posedge tb_fi.ram_on) if (tb_fi.fi_id == {len(rams)})
        {name}[tb_fi.fi_addr] <= {name}[tb_fi.fi_addr] ^ ({{{{{width - 1}{{1'b0}}}}, 1'b1}} << tb_fi.fi_bit);
"""
            files[fn] = files[fn].replace(m.group(0), m.group(0)[:-len("endmodule")] + inject + "endmodule")
            rams.append((words, width, mod))
    for fn, text in files.items():
        open(f"{d}/ram/{os.path.basename(fn)}", "w").write(text)
    with open(f"{d}/ram_files.f", "w") as f:               # xvlog on Windows does not expand *.v
        f.writelines(f"ram/{os.path.basename(fn)}\n" for fn in sorted(files))
with open(f"{d}/rams.txt", "w") as f:
    f.writelines(f"{w} {b}\n" for w, b, _ in rams)
rambits = sum(w * b for w, b, _ in rams)
open(f"{d}/counts.txt", "w").write(f"{len(ffs)} {nbits} {rambits}\n")
for w, b, m in rams:
    print(f"  RAM {m}: {w} words x {b} bit")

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
    print("  WARNING: Vitis register slices found at the ports; check the ap_fifo lines in hls/afe.cpp")
if d == "hls" and not rams:
    print("  WARNING: no RAM found in the generated Verilog, so the RAM campaign has nothing to hit")
