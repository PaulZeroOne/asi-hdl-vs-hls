# ADAPT island detection: HDL vs HLS under bit-flips

The block finds groups of neighbouring channels that saw light ("islands") and the centre of the signal.
It is one stage of the ADAPT gamma-ray instrument (Sudvarg et al., "HLS Taking Flight", ACM CF'24,
doi 10.1145/3649153.3649209, code MIT: github.com/McKelvey-Engineering-CSE/adapt_fpga).

## Result

**Contradicted.** The card said HLS (T 41, S 0.765), but HDL has the lower exposure for both kinds of flips.

| Exposure, lower is better (95% range) | HDL | HLS | Better |
| --- | --- | --- | --- |
| Stored data | 57 (51–63) | 83 (74–93) | **HDL** |
| LUT configuration | 1,029 (901–1,174) | 3,719 (3,466–3,988) | **HDL** |

| | LUT | Flip-flops | Block RAM | DSP | Slack at 100 MHz |
| --- | --- | --- | --- | --- | --- |
| HDL | 634 | 854 | 0 | 0 | 4.11 ns |
| HLS | 946 | 1,572 | 7.5 | 18 | 2.99 ns |

Both versions meet 100 MHz. Vivado 2026.1, Basys3 part.

More than half of the HLS configuration exposure (2,113 of 3,719) comes from logic that copies the input to the output
port. It is probably caused by testing the block on its own. Without that copy path HDL still wins both:
22 against 83 for stored data, 1,029 against 1,606 for LUT configuration.

![Outcome of one flip](results/fi_1_outcomes.png)

<details><summary>Outcomes per kind of flip, and recovery</summary>

| Flips | Version | Bits | Runs | Masked | SDC | Fatal |
| --- | --- | --- | --- | --- | --- | --- |
| Flip-flop | HDL | 854 | 5,000 | 93.4% | 6.5% | 0.2% |
| Flip-flop | HLS | 1,572 | 5,000 | 94.7% | 4.2% | 1.1% |
| LUT configuration | HDL | 24,498 | 5,000 | 95.8% | 3.7% | 0.5% |
| LUT configuration | HLS | 27,508 | 5,000 | 86.5% | 12.4% | 1.1% |

![Recovery after a failure](results/fi_2_recovery.png)

</details>

## What matches the paper

| Item | Paper | Here |
|---|---|---|
| Functions | `island_detection()` and `centroiding()`, kernel version 5 | Copied unchanged into `hls/isl.cpp` |
| Data | 5 ALPHAs x 16 channels x 4 integrals, 32 bit | Same |
| Clock | 10 ns | Same |
| Event interval | 302 cycles (version 5) | One event every 302 cycles in all fault runs |
| Test event | Sample packet, centroid 39, signal 475, 15 islands | Event 0, both versions reproduce it |
| Stage ports | Internal FIFOs | Streams without register slices |
| FPGA | Kintex-7 XC7K325T | Basys3 by default, change `part.tcl` for the Kintex |
| Tool | Vitis HLS 2021.1 | Yours (2026.1), so cycle and area numbers will differ |

The paper has no HDL version, so `hdl/isl.v` is ours. It does the same job and passes the same tests.

One mismatch inside the paper: the text keeps a centroid only for exactly one island, but the published code
does it for one or more. Both versions here follow the code.

The authors' own report gives 105 cycles, 158 FF, 1289 LUT for island detection and 137 cycles, 850 FF,
1182 LUT, 15 DSP for centroiding (`paper/5-csynth.rpt`).

## Run it (from this folder, tools on PATH)

```
cd hls
vitis-run --mode hls --tcl run_hls.tcl
cd ..\hdl
vivado -mode batch -source run_vivado.tcl
cd ..\fi
.\run_fi.bat hdl 2000
.\run_fi.bat hls 2000
python summarize.py
```

The HDL step must end with `timing met`. Try `.\run_fi.bat hdl 50` first to see how long a run takes.

## The two kinds of flips

New to this? Start with [how the fault injection works](../HOW_FAULT_INJECTION_WORKS.md).

- **Flip-flop flip:** one stored bit is inverted once. It usually clears by itself.
- **Configuration flip:** one bit of a LUT's truth table is inverted and stays wrong, as in a real FPGA
  until the memory is scrubbed.

Each run sends three events, puts the fault in the second and checks everything that comes out.
Exposure = number of bits x share of flips that cause a failure. Lower is better.

**Not covered:** configuration bits for the wiring (the largest part of the configuration memory), block RAM
contents and registers inside DSP blocks. Only the HLS version has block RAM and DSPs, so its real exposure is
higher than shown. Wiring bits need a test on the board.

## Signals to probe

merged_integrals_TVALID, merged_integrals_TREADY, integ_out_TVALID, integ_out_TDATA, cent_out_TVALID,
cent_out_TDATA, ff_on, cfg_on, fi_id, fi_bit, bad_b, bad_c. HDL only: dut.beat, dut.busy, dut.v4, dut.dividing.

Written with AI assistance, except the authors' functions and the files in `paper/`.
