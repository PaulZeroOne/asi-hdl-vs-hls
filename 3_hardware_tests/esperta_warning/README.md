# ESPERTA solar-storm warning: HDL vs HLS under bit-flips

From a flare's position, X-ray fluence and radio fluence, predicts whether a radiation storm will follow.
Hardware reference: Antunes et al. 2026, arXiv 2603.14091. Equations: Alberti et al. 2017 (doi
10.3847/1538-4357/aa5cb8), Laurenza et al. 2018 (doi 10.3847/1538-4357/aab712).

## Result

**Mixed, leaning against the card.** The card said HDL for a harsh orbit (T 37, S 0.67, error-tolerance cap). Stored data is a tie and HLS is better for LUT configuration.

| Exposure, lower is better (95% range) | HDL | HLS | Better |
| --- | --- | --- | --- |
| Stored data | 5.7 (4.9–6.7) | 7.1 (5.9–9.1) | Tie |
| LUT configuration | 301 (250–360) | 97 (72–130) | **HLS** |

| | LUT | Flip-flops | Block RAM | DSP | Slack at 100 MHz |
| --- | --- | --- | --- | --- | --- |
| HDL | 276 | 168 | 0 | 2 | 0.75 ns |
| HLS | 399 | 296 | 0 | 8 | 2.40 ns |

Both versions meet 100 MHz. Vivado 2026.1, Basys3 part.

The harsh orbit is our assumption; the paper names none. In low Earth orbit the card says HLS.

![Outcome of one flip](results/fi_1_outcomes.png)

<details><summary>Outcomes per kind of flip, and recovery</summary>

| Flips | Version | Bits | Runs | Masked | SDC | Fatal |
| --- | --- | --- | --- | --- | --- | --- |
| Flip-flop | HDL | 168 | 5,000 | 97.1% | 2.9% | 0.0% |
| Flip-flop | HLS | 296 | 5,000 | 98.0% | 1.7% | 0.3% |
| DSP register | HDL | 210 | 5,000 | 99.6% | 0.4% | 0.0% |
| DSP register | HLS | 1,092 | 5,000 | 99.9% | 0.1% | 0.0% |
| LUT configuration | HDL | 13,300 | 5,000 | 97.7% | 1.6% | 0.6% |
| LUT configuration | HLS | 11,256 | 5,000 | 99.1% | 0.7% | 0.2% |

![Recovery after a failure](results/fi_2_recovery.png)

</details>

## What matches the paper

| Item | Paper | Here |
|---|---|---|
| Function | Six ESPERTA models, 24 parameters | Same. Which six is our reading: 3 longitude bands x S1/S2 |
| Code | Not published | **Both versions are ours**, written from the published equations |
| HLS style | Plain translation, no performance directives | Same |
| Control and data | Start/done, inputs and result in registers | Same signals, without the AXI-Lite wrapper |
| Clock | 100 MHz | Same |
| Number format | fp32 | fp32 inputs, fixed-point sums. Vivado's floating-point cores are encrypted and cannot be injected |
| Last step | Sigmoid, then compare with a threshold | Compares before the sigmoid, which gives the same warning |
| FPGA | ZCU104 | Basys3, so area numbers cannot be compared |

**Limits to state in the thesis**
- The west coefficient b0 = -5.02 reproduces only 3 of 13 published west events (east 5/5, intermediate 5/5).
  Three publications print the same value, so it is kept. `python vectors\gen_vectors.py --west-b0 -4.02` tries the other.
- The logarithm base (10) is inferred, not stated.

## Run it (from this folder, tools on PATH)

```
cd hls
vitis-run --mode hls --tcl run_hls.tcl
cd ..\hdl
vivado -mode batch -source run_vivado.tcl
cd ..\fi
.\run_fi.bat hdl 10000
.\run_fi.bat hls 10000
python summarize.py
```

C simulation must print `PASS: 3000 flares, 0 errors`, co-simulation must pass, and the HDL step must end with
`timing met`. Try `.\run_fi.bat hls 50` first.

## The three kinds of flips

New to this? Start with [how the fault injection works](../HOW_FAULT_INJECTION_WORKS.md).

- **Flip-flop:** one stored bit is inverted once.
- **DSP register:** one register bit inside a multiplier block is inverted. New for this block, because most of the
  arithmetic sits there. `prepare.py` makes an injectable copy of AMD's DSP48E1 model from your Vivado folder.
- **LUT configuration:** one truth-table bit is inverted and stays wrong until the FPGA is reconfigured.

Each run sends two flares 200 clocks apart, with the fault at a random clock of the first. In reality the block is
idle for minutes, so the stored-data exposure is only for comparing the two versions.
Exposure = number of bits x share of flips that cause a failure. Lower is better. `PASS_RULE.md` has the verdict rule.

**Not covered:** configuration bits for the wiring and for the DSP settings. If the HLS version uses block RAM or
LUT shift registers, `prepare.py` lists them.

## Signals to probe

ap_start, ap_done, warn, warn_ap_vld, ff_on, cfg_on, dsp_on, fi_id, fi_reg, fi_bit, no, bad.
HDL only: dut.t, dut.k, dut.j, dut.eta, dut.mask.

Written with AI assistance.
