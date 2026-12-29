"""Test stars for centre-of-gravity centroiding. Run: python gen_vectors.py

Input, 16-bit words per star: N (3 or 5), X, Y of the top-left pixel (10 bit), then N*N pixels (12 bit), row by row.
Output, two 14-bit words per star (10 integer + 4 fraction bits): X*16 + floor(16*Sx/S), then the same for Y.
S = sum(I), Sx = sum(I*dx). Word lengths from Panousopoulos et al. 2024: S 17 bit, Sx and Sy 20 bit, 4 fraction bits.
stream.txt: all words. sizes.txt: first word and number of words of every star. golden.txt: two words per star."""
import math
import os
import random

os.chdir(os.path.dirname(os.path.abspath(__file__)))
random.seed(7)


def star(n):
    cx, cy = ((n - 1) / 2 + random.uniform(-0.5, 0.5) for _ in range(2))
    sig, amp, bg = random.uniform(0.5, 1.3), random.uniform(150, 4000), random.uniform(0, 40)
    return [max(0, min(4095, int(amp * math.exp(-((x - cx) ** 2 + (y - cy) ** 2) / (2 * sig * sig)) + bg + random.gauss(0, 6))))
            for y in range(n) for x in range(n)]


stars = [(5, 1, 1, [4095] * 25), (5, 500, 600, [0] * 12 + [3000] + [0] * 12),      # saturated, single pixel
         (3, 1019, 1019, [1] * 9), (3, 0, 0, [0] * 8 + [4095])]                    # faint at the edge, all in one corner
while len(stars) < 2000:
    n = random.choice((3, 5))
    px = star(n)
    if sum(px):                                    # an empty cluster never leaves the clustering stage
        stars.append((n, random.randint(0, 1019), random.randint(0, 1019), px))

words, sizes, gold = [], [], []
for n, x, y, px in stars:
    s = sum(px)
    sx, sy = sum(p * (i % n) for i, p in enumerate(px)), sum(p * (i // n) for i, p in enumerate(px))
    sizes.append((len(words), 3 + n * n))
    words += [n, x, y] + px
    gold += [x * 16 + sx * 16 // s, y * 16 + sy * 16 // s]
open("stream.txt", "w").write("".join(f"{w:04x}\n" for w in words))
open("sizes.txt", "w").write("".join(f"{a:04x}{b:04x}\n" for a, b in sizes))
open("golden.txt", "w").write("".join(f"{g:04x}\n" for g in gold))
print(len(stars), "stars,", len(words), "words")
