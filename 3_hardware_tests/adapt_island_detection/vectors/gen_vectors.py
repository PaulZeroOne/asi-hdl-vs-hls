"""Test events for the island-detection + centroiding stage. Run: python gen_vectors.py

Event 0 is the authors' own sample event: the integrals and the centroid are read from their
published output file (paper/output_five_centroiding.txt), and our reference model must reproduce
the published centroid. The other 399 are generated on the same scale:
80 % one island (the case the paper keeps), 10 % none, 10 % two.
Beat order: integral 0..3 outer, ALPHA 0..4 inner, 16 x int32 per beat, as in merge_integrals()."""
import os
import random
import re

here = os.path.dirname(os.path.abspath(__file__))
random.seed(7)
E, NI, NA, NC = 400, 4, 5, 16


def model(row):
    """count_islands + centroid as in the published kernel (row: 80 values of integral 3)."""
    n = sum(1 for i, v in enumerate(row) if v and not (i and row[i - 1]))
    pos = sum(i * v for i, v in enumerate(row)) & 0xFFFF
    sig = sum(row) & 0xFFFF
    return (pos // sig, sig, n) if n > 0 else (0, 0, 0)


txt = open(os.path.join(here, "../paper/output_five_centroiding.txt")).read()
rows = [list(map(int, m.group(2).split())) for m in re.finditer(r"^(\d) \([-\d,]+\)\s+([-\d ]+)$", txt, re.M)]
assert len(rows) == NI * NA and all(len(r) == NC for r in rows)
events = [[[rows[a * NI + i] for a in range(NA)] for i in range(NI)]]
published = tuple(int(re.search(rf"centroid_{k}: (\d+)", txt).group(1)) for k in ("position", "signal", "count"))
flat = [v for a in range(NA) for v in events[0][3][a]]
assert model(flat) == published, (model(flat), published)
print("authors' event: model reproduces the published centroid", published)

while len(events) < E:
    ev = [[[round(random.gauss(0, 9 + 6 * i)) for _ in range(NC)] for _ in range(NA)] for i in range(3)]
    row = [0] * (NA * NC)
    k = random.choices((1, 0, 2), (80, 10, 10))[0]
    starts = [random.randint(0, 74)] if k < 2 else [random.randint(0, 30), random.randint(40, 74)]
    for s in starts[:k]:
        w = random.randint(1, 5)
        for j in range(w):
            row[s + j] = random.randint(6, 150)                     # above the published threshold (5)
            for i in range(3):                                      # same pulse in the shorter windows
                ev[i][(s + j) // NC][(s + j) % NC] += row[s + j] * (i + 1) // 4
    ev.append([row[a * NC:(a + 1) * NC] for a in range(NA)])
    events.append(ev)

beats, cents = [], []
for ev in events:
    for i in range(NI):
        for a in range(NA):
            beats.append("".join(f"{v & 0xFFFFFFFF:08x}" for v in reversed(ev[i][a])))
    p, s, n = model([v for a in range(NA) for v in ev[3][a]])
    cents.append(f"{n:04x}{s:04x}{p:04x}")
open(os.path.join(here, "beats.txt"), "w").write("\n".join(beats) + "\n")
open(os.path.join(here, "centroids.txt"), "w").write("\n".join(cents) + "\n")
print(E, "events;", {k: sum(int(c[:4], 16) == k for c in cents) for k in (0, 1, 2)}, "by island count (plus the authors' event)")
