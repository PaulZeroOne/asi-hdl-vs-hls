# Star-tracker centroiding: HDL vs HLS under bit-flips

Finds the centre of a star from a 3x3 or 5x5 patch of pixels (centre of gravity). The authors built it in both VHDL
and HLS: Panousopoulos et al., J. Real-Time Image Processing 21:16 (2024), doi 10.1007/s11554-023-01391-8, with more
detail in Panousopoulos' NTUA thesis (2022, dspace.lib.ntua.gr/xmlui/handle/123456789/55897).

## Result

**Contradicted.** The card said HLS (T 38, S 0.71), but HDL has the lower exposure for both kinds of flips. The authors also found their HDL version faster and smaller.

| Exposure, lower is better (95% range) | HDL | HLS | Better |
| --- | --- | --- | --- |
| Stored data | 84 (81–88) | 132 (124–140) | **HDL** |
| LUT configuration | 894 (847–943) | 1,279 (1,209–1,353) | **HDL** |

| | LUT | Flip-flops | Block RAM | DSP | Slack at 100 MHz |
| --- | --- | --- | --- | --- | --- |
| HDL | 293 | 404 | 0 | 3 | 3.88 ns |
| HLS | 1,057 | 1,695 | 0 | 2 | 3.92 ns |

Both versions meet 100 MHz. Vivado 2026.1, Basys3 part.

![Outcome of one flip](results/fi_1_outcomes.png)

<details><summary>Outcomes per kind of flip, and recovery</summary>

| Flips | Version | Bits | Runs | Masked | SDC | Fatal |
| --- | --- | --- | --- | --- | --- | --- |
| Flip-flop | HDL | 404 | 10,000 | 88.1% | 11.0% | 0.9% |
| Flip-flop | HLS | 1,695 | 10,000 | 93.7% | 5.5% | 0.8% |
| DSP register | HDL | 315 | 10,000 | 88.5% | 11.5% | 0.0% |
| DSP register | HLS | 278 | 10,000 | 91.0% | 9.0% | 0.0% |
| LUT configuration | HDL | 7,582 | 10,000 | 88.2% | 10.3% | 1.5% |
| LUT configuration | HLS | 11,868 | 10,000 | 89.2% | 9.6% | 1.2% |

![Recovery after a failure](results/fi_2_recovery.png)

</details>

## What matches the paper

| Item | Paper / thesis | Here |
|---|---|---|
| Code | Not published | **Both versions are ours**, written from the authors' description |
| Word lengths | S 17 bit, Sx and Sy 20 bit, quotient 24 bit, output 10.4 | Same |
| Input order | N, X, Y, pixels, on a 16-bit stream | Same |
| HDL structure | Input block with 2 MACs and an accumulator, one shared radix-2 divider, output block | Same |
| HDL rate | One star every N*N + 3 clocks | Same, measured |
| HLS structure | Two functions in DATAFLOW, five 2-slot FIFOs, pipelined loops, one shared divider | Same |
| Divider in HDL | AMD core, one division every 8 clocks | Plain RTL, one every 6. AMD's core is encrypted and cannot be injected, and 8 is too slow for 3x3 stars at N*N + 3 |
| FIFOs in HDL | Two block RAMs | A holding register |
| Ports | FIFO (HDL), AXI4-Stream (HLS) | FIFO for both, so Vitis adds no extra port registers |
| FPGA and clock | Zynq-7020, 320 MHz (HDL), 250 MHz (HLS) | Basys3, 100 MHz for both |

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

C simulation must print `PASS: 2000 stars, 0 errors`, co-simulation must pass, and the HDL step must end with
`timing met`. Try `.\run_fi.bat hls 50` first.

## The three kinds of flips

New to this? Start with [how the fault injection works](../HOW_FAULT_INJECTION_WORKS.md).

- **Flip-flop:** one stored bit is inverted once.
- **DSP register:** one register bit inside a multiplier block is inverted.
- **LUT configuration:** one truth-table bit is inverted and stays wrong until the FPGA is reconfigured.

Each run sends two stars 70 clocks apart, the shortest spacing the clustering stage in front can deliver, with the
fault at a random clock of the first. Any wrong output bit counts as a failure, even an error far below a pixel.
Exposure = number of bits x share of flips that cause a failure. Lower is better. `PASS_RULE.md` has the verdict rule.

**Not covered:** configuration bits for the wiring and for the DSP settings. If the HLS version uses block RAM or
LUT shift registers, `prepare.py` lists them.

## Signals to probe

pix_empty_n, pix_read, cent_write, cent_din, ff_on, cfg_on, dsp_on, fi_id, fi_reg, fi_bit, no, bad.
HDL only: dut.st, dut.cnt, dut.sx, dut.sy, dut.s, dut.hold, dut.ph, dut.v.

Written with AI assistance.
