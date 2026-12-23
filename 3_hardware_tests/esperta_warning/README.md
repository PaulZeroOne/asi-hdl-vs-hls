# ESPERTA solar-storm warning

Predicts from a solar flare's X-ray and radio strength whether a radiation storm will follow. Antunes et al. ([arXiv:2603.14091](https://arxiv.org/abs/2603.14091)) built it with HLS but did not publish the code, so both versions here are written from the published equations.

**Card:** HDL in a harsh orbit such as GEO (T 37, S 0.67, error-tolerance limit). In low orbit (SSO) it says HLS (S 0.75), which is what the authors used.

| ET | LS | DR | AV | TS | IC |
| --- | --- | --- | --- | --- | --- |
| **2** (harsh) / 3 (SSO) | 5 | 5 | 1 | 5 | 5 |

The score was corrected once, before the fault runs. The first version counted the six internal models as an independent check, which they are not.

**Result:** supports HDL for the harsh orbit. HDL has 52% less upset exposure (23 vs 48) with 178 flip-flops against 1972. Only 2,000 flips each, so the HLS value is uncertain (37 to 64). The HDL place-and-route run still has to be completed.

**Equation:** `eta = b0 + b1·log10(X) + b2·log10(R) + b3·log10(X)·log10(R)`, one set of coefficients per solar longitude band. A warning is raised when the probability from `eta` passes a threshold.

| Band | b0 | b1 | b2 | b3 | S1 threshold | S2 threshold |
| --- | --- | --- | --- | --- | --- | --- |
| East | -6.07 | -1.75 | 1.14 | 0.56 | 0.23 | 0.23 |
| Intermediate | -7.44 | -2.99 | 1.21 | 0.69 | 0.28 | 0.28 |
| West | -5.02 | -1.74 | 0.64 | 0.40 | 0.28 | 0.35 |

**Open question:** the printed west b0 (-5.02) reproduces only 3 of 13 published west events, while -4.02 gives all 13. It may be a misprint, not confirmed. The printed value is used; `python gen_vectors.py --west-b0 -4.02` switches it. The papers do not state the log base; base 10 is inferred.

**Two HLS versions**

- `hls_fx/`: fixed point, same number formats as the HDL. Used for every result here.
- `hls/`: 32-bit floating point, like the paper. Its floating-point cores are encrypted, so most of its registers cannot be injected.

**To run:** use `hls_fx` in place of `hls`, for example `run_fi.bat hls_fx 2000`.

**Signals to probe:** flare_in_TVALID, flare_in_TREADY, flare_in_TDATA, warn_out_TVALID, warn_out_TREADY, warn_out_TDATA, dut.state, dut.band, dut.k, dut.acc (HDL only).
