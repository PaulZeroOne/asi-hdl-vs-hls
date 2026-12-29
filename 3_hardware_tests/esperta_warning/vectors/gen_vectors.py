"""Coefficients, test flares and reference warnings for ESPERTA. Run from this folder: python gen_vectors.py

  eta = b0 + b1*log10(X) + b2*log10(R) + b3*log10(X)*log10(R)      P = 1 / (1 + exp(-eta))
  X: soft X-ray fluence (J/m2), R: about 1 MHz radio fluence (sfu*min). Warning if P > threshold.
Alberti et al. 2017, doi 10.3847/1538-4357/aa5cb8; Laurenza et al. 2018, doi 10.3847/1538-4357/aab712.
Six models (3 longitude bands x S1/S2) x 4 weights = 24 parameters, the number in Antunes et al. 2026.
That the six are bands x severities is our inference. Base 10 is inferred too: it reproduces all 10 east and
intermediate events of Alberti Table 1, the natural logarithm does not.
West b0: three publications print 5.02 (negative), but only 3 of the 13 west events then come out as published.
The printed value is used. --west-b0 -4.02 gives 13 of 13, but that value is not published anywhere we found.

flares.txt: {log10 R, log10 X, longitude}, 3 x fp32.   golden.txt: bits 0-2 S1 east/intermediate/west, 3-5 S2."""
import argparse
import math
import os
import random
import struct

ap = argparse.ArgumentParser()
ap.add_argument("--west-b0", type=float, default=-5.02)
W0 = ap.parse_args().west_b0
os.chdir(os.path.dirname(os.path.abspath(__file__)))

EAST, MID, WEST = (-6.07, -1.75, 1.14, 0.56), (-7.44, -2.99, 1.21, 0.69), (W0, -1.74, 0.64, 0.40)
COEF = [EAST, MID, WEST, EAST, MID, WEST]
TH = [0.23, 0.28, 0.28, 0.23, 0.28, 0.35]
BAND = [(-120, -41), (-40, 19), (20, 120)]        # degrees, west positive
FX, FC = 18, 21                                    # fraction bits of the inputs and of the weights

# Alberti et al. 2017, Table 1, flares >= M2 with data: longitude, X, R, warned
EVENTS = [(-79, 6.12e-1, 1.90e6, 1), (23, 5.88e-1, 1.82e7, 1), (59, 1.38e-1, 1.12e4, 0), (64, 4.91e-2, 1.80e7, 1),
          (49, 6.07e-2, 8.78e6, 1), (83, 1.77e-1, 5.71e6, 1), (-74, 4.78e-1, 4.32e6, 1), (36, 3.97e-2, 5.26e5, 0),
          (71, 2.33e-1, 4.38e6, 1), (-15, 6.89e-1, 2.19e7, 1), (62, 2.65e-1, 2.92e6, 1), (89, 1.21e-1, 9.08e6, 1),
          (50, 5.33e-2, 1.21e7, 1), (9, 5.28e-1, 7.54e5, 1), (-12, 7.11e-2, 3.38e7, 1), (-51, 1.19e-1, 1.58e4, 0),
          (70, 1.77e-1, 5.74e5, 1), (-66, 8.11e-2, 6.18e4, 0), (11, 2.95e-1, 7.85e6, 1), (67, 7.38e-2, 1.75e6, 1),
          (-82, 4.64e-1, 6.83e6, 1), (41, 1.13e-1, 7.98e6, 1), (-6, 3.88e-1, 3.49e7, 1)]

bits = lambda x: struct.unpack("<I", struct.pack("<f", x))[0]
f32 = lambda x: struct.unpack("<f", struct.pack("<f", x))[0]


def model(lon, lx, lr):
    mask, margin = 0, 1.0
    for k, (b0, b1, b2, b3) in enumerate(COEF):
        lo, hi = BAND[k % 3]
        if lo <= lon <= hi:
            p = 1 / (1 + math.exp(-(b0 + b1 * lx + b2 * lr + b3 * lx * lr)))
            mask |= (p > TH[k]) << k
            margin = min(margin, abs(p - TH[k]))
    return mask, margin


random.seed(5)
beats, gold = [], []


def add(lon, x, r):
    lon, lx, lr = f32(lon), f32(math.log10(x)), f32(math.log10(r))
    m, margin = model(lon, lx, lr)
    if margin < 1e-5:                              # rounding could decide these either way
        return None
    beats.append(f"{bits(lr):08x}{bits(lx):08x}{bits(lon):08x}")
    gold.append(f"{m:02x}")
    return m


score = {"east": [0, 0], "intermediate": [0, 0], "west": [0, 0]}
for lon, x, r, hit in EVENTS:
    m = add(lon, x, r)
    s = score["east" if lon <= -41 else "intermediate" if lon <= 19 else "west"]
    s[0] += int((m & 7) != 0) == hit
    s[1] += 1
while len(gold) < 3000:                            # synthetic flares; beyond 120 degrees no model applies
    add(random.randint(-130, 130), 10 ** random.uniform(-3, 0.5), 10 ** random.uniform(3, 8))
open("flares.txt", "w").write("\n".join(beats) + "\n")
open("golden.txt", "w").write("\n".join(gold) + "\n")

# P > th is the same as b0 - ln(th / (1 - th)) + b1*x + b2*y + b3*x*y > 0, so no exponential is needed
W = [[round(b * 2 ** FC) for b in row[1:]] for row in COEF]
C = [round((row[0] - math.log(t / (1 - t))) * 2 ** (FX + FC)) for row, t in zip(COEF, TH)]
with open("../hls/esperta_coef.h", "w") as f:
    f.write("// written by vectors/gen_vectors.py: b1..b3 with 21 fraction bits, b0 - logit(threshold) with 39\n")
    f.write("static const ap_int<24> B[6][3] = {" + ", ".join("{" + ", ".join(map(str, r)) + "}" for r in W) + "};\n")
    f.write("static const ap_int<48> C[6] = {" + ", ".join(f"{c}LL" for c in C) + "};\n")
with open("../hdl/esperta_coef.vh", "w") as f:
    f.write("// written by vectors/gen_vectors.py: b1..b3 with 21 fraction bits, b0 - logit(threshold) with 39\n")
    f.write("function signed [23:0] weight(input [2:0] m, input [1:0] n);\n    case ({m, n})\n")
    for k, r in enumerate(W):
        for j, b in enumerate(r):
            f.write(f"        5'd{4 * k + j}: weight = {'-' if b < 0 else ''}24'sd{abs(b)};\n")
    f.write("        default: weight = 24'sd0;\n    endcase\nendfunction\n")
    f.write("function signed [47:0] offset(input [2:0] m);\n    case (m)\n")
    for k, c in enumerate(C):
        f.write(f"        3'd{k}: offset = {'-' if c < 0 else ''}48'sd{abs(c)};\n")
    f.write("        default: offset = 48'sd0;\n    endcase\nendfunction\n")
print("published events reproduced:", ", ".join(f"{b} {a}/{n}" for b, (a, n) in score.items()))
print(len(gold), "flares; warnings per model:", [sum(int(g, 16) >> k & 1 for g in gold) for k in range(6)])
