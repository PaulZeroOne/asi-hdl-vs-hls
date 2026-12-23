"""Generate the shared stimulus and golden output for both FIR versions.
Arithmetic is bit-exact with the RTL: 16-bit inputs, Q15 coefficients,
36-bit accumulator, output = acc >> 15 (arithmetic shift) as 32-bit."""
import random
C = [0, 183, 259, -541, -1665, 0, 6025, 12124, 12124, 6025, 0, -1665, -541, 259, 183, 0]
random.seed(1)
x = [0] * 4 + [32767] + [0] * 20                    # impulse
x += [16000] * 40                                   # step
x += [random.randint(-32768, 32767) for _ in range(2000)]   # full-scale noise
x += [32767, -32768] * 30                           # worst-case alternation
sr = [0] * 16; y = []
for s in x:
    sr = [s] + sr[:-1]
    y.append(sum(a * b for a, b in zip(sr, C)) >> 15)
open("input.txt", "w").write("\n".join(map(str, x)) + "\n")
open("golden.txt", "w").write("\n".join(map(str, y)) + "\n")
print(len(x), "samples")
