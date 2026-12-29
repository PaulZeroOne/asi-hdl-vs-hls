"""Test events for one ADAPT ALPHA front end. Run: python gen_vectors.py

Event 0 is the authors' own sample packet (paper/EventStream.dat) with their pedestals, window limits
and thresholds. The reference model must reproduce their published integrals. The other 99 events use
the same settings: pedestal + noise, and light pulses in a few channels.
samples.txt  256 lines per event, 16 x 16 bit      events.txt  bank, starting sample, base address
peds.txt     2 banks x 256 lines, 16 x 16 bit      golden.txt  4 lines per event, 16 x 32 bit
Channel 0 is in the lowest bits of every line."""
import os
import random
import re

here = os.path.dirname(os.path.abspath(__file__))
paper = os.path.join(here, "../paper")
random.seed(7)
E, NS, NC, NI = 100, 256, 16, 4
BOUNDS = [-5, 5, -10, 10, -15, 15, -20, 20]        # from 5-host_hls.cpp
THR = [-1000, -1000, -1000, 5]


def row(vals, bits):
    return "".join(f"{v & ((1 << bits) - 1):0{bits // 4}x}" for v in reversed(vals))


def model(samples, bank, ssn, base):
    """ped_subtract, integrate and zero_suppress of kernel version 5."""
    pref = [[0] * NC]
    for s in range(NS):
        p = peds[bank * NS + (ssn + s) % NS]
        pref.append([pref[-1][c] + samples[s][c] - p[c] for c in range(NC)])
    out = []
    for i in range(NI):
        start, end = BOUNDS[2 * i] + base, BOUNDS[2 * i + 1] + base
        start += NS if start < 0 else 0
        end -= NS if end >= NS else 0
        v = [(pref[NS][c] if end < start else 0) - pref[start][c] + pref[end + 1][c] for c in range(NC)]
        out.append([0 if x < THR[i] else x for x in v])
    return out


peds = [list(map(int, l.split()))[1:] for l in open(f"{paper}/peds.dat")]
assert len(peds) == 2 * NS and all(len(r) == NC for r in peds)

# the authors' packet: 16-bit words, one character per bit, separated by spaces
w = open(f"{paper}/EventStream.dat").read().split()
w = [int("".join(w[i:i + 16]), 2) for i in range(0, 4105 * 16, 16)]
assert w[0] == 0xA1FA and w[4104] == 0x0E6A
bank, fine, ssn = (w[1] >> 8) & 1, w[1] & 0xFF, w[6] & 0xFF
real = [[v & 0xFFF for v in w[8 + 16 * s:24 + 16 * s]] for s in range(NS)]
events = [(real, bank, ssn, (fine - ssn) % NS)]
published = [list(map(int, l.split(")")[1].split()))
             for l in open(f"{paper}/output_five_centroiding.txt") if re.match(r"\d \(", l)][:NI]
assert model(*events[0]) == published
print("authors' event: model reproduces the published integrals")

while len(events) < E:
    bank, ssn = random.randint(0, 1), random.randint(0, 255)
    base = 5 if random.random() < 0.5 else random.randint(0, 255)      # 5 samples of look-back in the authors' packet
    hit = {c: random.randint(20, 900) for c in random.sample(range(NC), random.randint(1, 5))}
    samples = []
    for s in range(NS):
        x, p = (s - base) % NS, peds[bank * NS + (ssn + s) % NS]
        samples.append([max(0, min(4095, round(p[c] + random.gauss(0, 5) + (hit.get(c, 0) * 0.85 ** x if x < 60 else 0))))
                        for c in range(NC)])
    events.append((samples, bank, ssn, base))

save = lambda name, lines: open(os.path.join(here, name), "w").write("\n".join(lines) + "\n")
save("samples.txt", [row(r, 16) for e in events for r in e[0]])
save("events.txt", [f"{b:02x}{s:02x}{a:04x}" for _, b, s, a in events])
save("peds.txt", [row(r, 16) for r in peds])
save("golden.txt", [row(r, 32) for e in events for r in model(*e)])
save("bounds.txt", [f"{b & 0xFFFF:04x}" for b in BOUNDS])
save("thr.txt", [f"{t & 0xFFFFFFFF:08x}" for t in THR])
print(E, "events written")
