"""Stimulus and golden output for the centre-of-gravity (CG) centroiding block.

Stream format (16-bit words, as in Panousopoulos et al. 2024): for each cluster
  N (cluster side, 3 or 5), X, Y (absolute position of the top-left pixel, 10 bit),
  then N*N pixel intensities (12 bit), row-major.
Output (one 32-bit word per cluster): [13:0] xc, [29:16] yc, both 10.4 fixed point:
  xc = X*16 + floor(16*Sx/S),  Sx = sum(I*dx),  S = sum(I)   (same for y; 0 if S == 0)
Word lengths follow the paper: S 17 bit, Sx/Sy 20 bit, quotient 4 fractional bits."""
import math
import random

random.seed(7)
clusters = []


def star(n):
    cx = (n - 1) / 2 + random.uniform(-0.5, 0.5)
    cy = (n - 1) / 2 + random.uniform(-0.5, 0.5)
    sig = random.uniform(0.5, 1.3)
    amp = random.uniform(150, 4000)
    bg = random.uniform(0, 40)
    px = []
    for dy in range(n):
        for dx in range(n):
            v = amp * math.exp(-((dx - cx) ** 2 + (dy - cy) ** 2) / (2 * sig * sig)) + bg + random.gauss(0, 6)
            px.append(max(0, min(4095, int(v))))
    return px


# edge cases first
clusters.append((5, 1, 1, [4095] * 25))                # saturated cluster
clusters.append((5, 500, 600, [0] * 12 + [3000] + [0] * 12))   # single bright pixel
clusters.append((3, 1019, 1019, [1] * 9))               # faint, near the image edge
clusters.append((3, 0, 0, [0, 0, 0, 0, 0, 0, 0, 0, 4095]))  # all weight in the corner
for _ in range(2000):
    n = random.choice((3, 5))
    clusters.append((n, random.randint(0, 1019), random.randint(0, 1019), star(n)))

words, gold = [], []
for n, x, y, px in clusters:
    s = sx = sy = 0
    for i, p in enumerate(px):
        dx, dy = i % n, i // n
        s, sx, sy = s + p, sx + p * dx, sy + p * dy
    qx = (sx * 16 // s) & 0x7F if s else 0
    qy = (sy * 16 // s) & 0x7F if s else 0
    xc, yc = (x * 16 + qx) & 0x3FFF, (y * 16 + qy) & 0x3FFF
    words += [n, x, y] + px
    gold.append((yc << 16) | xc)

open("stream.txt", "w").write("\n".join(map(str, words)) + "\n")
open("golden.txt", "w").write("\n".join(map(str, gold)) + "\n")
print(len(clusters), "clusters,", len(words), "words")
