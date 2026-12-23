"""Stimulus and golden output for the ADAPT island-detection + centroiding stage.

Input stream: 20 beats of 16 x int32 (512 bit), integral i = 0..3 outer, ALPHA a = 0..4 inner,
exactly as merge_integrals() produces them in the published HLS code (version 5).
Outputs: the same 20 beats passed through (integ_out), then one centroid beat
(cent_out, 48 bit: [15:0] position, [31:16] signal, [47:32] count).
Only integral 3 (INTEGRAL_NUM) is used, across 80 channels (pos = a*16 + c).
uint16 wrap-around of position and signal is kept, as in the C code."""
import random

random.seed(3)
E = 400
NI, NA, NC, INT = 4, 5, 16, 3
beats, gold_i, gold_c = [], [], []


def hexrow(vals, bits):
    w = 0
    for k, v in enumerate(vals):
        w |= (v & ((1 << bits) - 1)) << (bits * k)
    return f"{w:0{len(vals) * bits // 4}x}"


e = 0
while e < E:
    ints = [[[random.randint(-3000, 30000) if random.random() < 0.5 else 0 for _ in range(NC)]
             for _ in range(NA)] for _ in range(NI)]
    # integral 3: 0-3 islands of consecutive non-zero channels
    row = [0] * (NA * NC)
    for _ in range(random.choice((0, 1, 1, 1, 2, 3))):
        start, width = random.randint(0, 76), random.randint(1, 5)
        for ch in range(start, min(80, start + width)):
            row[ch] = random.randint(2000, 20000)
    for a in range(NA):
        ints[INT][a] = row[a * NC:(a + 1) * NC]
    # published algorithm
    in_isl, n = False, 0
    for v in row:
        if v and not in_isl:
            in_isl, n = True, n + 1
        elif not v and in_isl:
            in_isl = False
    pos_acc = sig_acc = 0
    for p, v in enumerate(row):
        pos_acc = (pos_acc + p * v) & 0xFFFF
        sig_acc = (sig_acc + v) & 0xFFFF
    if n > 0 and sig_acc == 0:
        continue                                  # would divide by zero in the C code
    position = pos_acc // sig_acc if n > 0 else 0
    signal = sig_acc if n > 0 else 0
    for i in range(NI):
        for a in range(NA):
            beats.append(hexrow(ints[i][a], 32))
            gold_i.append(hexrow(ints[i][a], 32))
    gold_c.append(f"{(n & 0xFFFF) << 32 | signal << 16 | position:012x}")
    e += 1

open("integrals.txt", "w").write("\n".join(beats) + "\n")
open("golden_integrals.txt", "w").write("\n".join(gold_i) + "\n")
open("golden_centroid.txt", "w").write("\n".join(gold_c) + "\n")
print(E, "events,", len(beats), "beats; islands:", {k: sum(int(g[:4], 16) == k for g in gold_c) for k in range(4)})
