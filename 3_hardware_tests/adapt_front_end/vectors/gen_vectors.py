"""Stimulus and golden output for one ADAPT ALPHA front end (16 channels x 256 samples).

Stream in (256-bit beats, 16 x 16-bit elements, element k at bits [16k+15:16k]):
  beat 0 = header: element 0 bank (0/1), element 1 starting_sample_number, element 2 fine_time
  beats 1..256 = samples[s][c]
Memories: peds[2*256] (256-bit rows, bank*256 + cell), bounds[8] (int16), thresholds[4] (int32).
Stream out: 4 beats of 512 bits (16 x int32), integral i = 0..3.
Golden model = the prefix-sum algorithm of the published HLS code (version 5)."""
import random

random.seed(11)
NS, NC, NI = 256, 16, 4
E = 64
BOUNDS = [-8, 40, 0, 100, -20, 5, 2, 60]          # (start, end) per integral, relative to trigger
THR = [100, 500, -1000, 2000]

peds = [[random.randint(1000, 3000) for _ in range(NC)] for _ in range(2 * NS)]


def hexrow(vals, bits):
    word = 0
    for k, v in enumerate(vals):
        word |= (v & ((1 << bits) - 1)) << (bits * k)
    return f"{word:0{len(vals) * bits // 4}x}"


pk, gold = [], []
for e in range(E):
    bank = random.randint(0, 1)
    ssn = random.randint(0, 255)
    base = random.randint(0, 6) if e % 8 == 0 else random.randint(0, 195)  # keeps every window in range
    fine = (ssn + base) % 256
    samples = []
    for s in range(NS):
        idx = (ssn + s) % NS
        row = []
        for c in range(NC):
            v = peds[bank * NS + idx][c] + random.randint(-15, 15)
            x = s - base
            if c in (3, 4, 5, 11) and 0 <= x < 80:            # scintillation pulse after trigger
                v += int((2000 if c == 4 else 600) * (x / 4.0 if x < 4 else 0.97 ** (x - 4)))
            row.append(max(0, min(65535, v)))
        samples.append(row)
    pk.append(hexrow([bank, ssn, fine] + [0] * 13, 16))
    pk += [hexrow(r, 16) for r in samples]

    # --- published algorithm: ped_subtract -> prefix sums -> windows -> zero suppression
    pref = [[0] * NC]
    for s in range(NS):
        idx = (ssn + s) % NS
        d = [samples[s][c] - peds[bank * NS + idx][c] for c in range(NC)]
        pref.append([pref[-1][c] + d[c] for c in range(NC)])
    for i in range(NI):
        start = BOUNDS[2 * i] + base
        start = start + NS if start < 0 else start
        end = BOUNDS[2 * i + 1] + base
        end = end - NS if end >= NS else end
        assert 0 <= start < NS and 0 <= end < NS
        if end < start:
            integ = [pref[NS][c] - pref[start][c] + pref[end + 1][c] for c in range(NC)]
        else:
            integ = [pref[end + 1][c] - pref[start][c] for c in range(NC)]
        integ = [0 if v < THR[i] else v for v in integ]
        gold.append(hexrow(integ, 32))

open("packets.txt", "w").write("\n".join(pk) + "\n")
open("golden.txt", "w").write("\n".join(gold) + "\n")
open("peds.txt", "w").write("\n".join(hexrow(r, 16) for r in peds) + "\n")
open("bounds.txt", "w").write("\n".join(f"{b & 0xFFFF:04x}" for b in BOUNDS) + "\n")
open("thr.txt", "w").write("\n".join(f"{t & 0xFFFFFFFF:08x}" for t in THR) + "\n")
print(E, "events,", len(pk), "input beats,", len(gold), "output beats")
