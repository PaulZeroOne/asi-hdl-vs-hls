# ADAPT front end: HDL vs HLS under bit-flips

First stage of the ADAPT gamma-ray instrument, for one ALPHA chip (16 channels x 256 samples). It subtracts
the pedestals, sums four time windows per channel and sets small sums to zero.
Sudvarg et al., "HLS Taking Flight", ACM CF'24, doi 10.1145/3649153.3649209, code MIT:
github.com/McKelvey-Engineering-CSE/adapt_fpga.

## Result

**Mixed.** The card said HLS (T 39, S 0.73). HDL is better for stored data, HLS for LUT configuration.

| Exposure, lower is better (95% range) | HDL | HLS | Better |
| --- | --- | --- | --- |
| Stored data | 1,426 (1,396–1,456) | 2,087 (1,801–2,422) | **HDL** |
| LUT configuration | 16,652 (15,929–17,394) | 11,319 (10,758–11,901) | **HLS** |

| | LUT | Flip-flops | Block RAM | DSP | Slack at 100 MHz |
| --- | --- | --- | --- | --- | --- |
| HDL | 2,842 | 2,248 | 0 | 0 | 3.50 ns |
| HLS | 2,833 | 2,498 | 29.5 | 0 | 2.08 ns |

Both versions meet 100 MHz. Vivado 2026.1, Basys3 part.

HLS keeps the event data in RAM, HDL in flip-flops. Flip-flops alone (HDL 1,426, HLS 188) would have made HLS look far
better. RAM contents add 1,898 to the HLS side.

![Outcome of one flip](results/fi_1_outcomes.png)

<details><summary>Outcomes per kind of flip, and recovery</summary>

| Flips | Version | Bits | Runs | Masked | SDC | Fatal |
| --- | --- | --- | --- | --- | --- | --- |
| Flip-flop | HDL | 2,248 | 5,000 | 36.6% | 63.0% | 0.4% |
| Flip-flop | HLS | 2,498 | 5,000 | 92.5% | 6.6% | 1.0% |
| RAM content | HLS | 263,680 | 20,000 | 99.3% | 0.7% | 0.0% |
| LUT configuration | HDL | 58,634 | 5,000 | 71.6% | 28.2% | 0.2% |
| LUT configuration | HLS | 48,916 | 5,000 | 76.9% | 22.2% | 0.9% |

![Recovery after a failure](results/fi_2_recovery.png)

</details>

## What matches the paper

| Item | Paper | Here |
|---|---|---|
| Functions | `ped_subtract()`, `integrate()`, `zero_suppress()`, kernel version 5 | Copied unchanged into `hls/afe.cpp` |
| Structure | `dataflow_alpha()`: FIFO in, FIFO out, internal FIFOs of 256 and 4 | Same. `read_samples()`, which only copies the packet from the bus, is left out |
| Clock | 10 ns | Same |
| Event interval | 302 cycles (version 5) | Same in all fault runs |
| Window limits, thresholds | -5..5, -10..10, -15..15, -20..20 and -1000, -1000, -1000, 5 | Same |
| Test event | Authors' sample packet and pedestals | Event 0, both versions reproduce the published integrals |
| FPGA and tool | Kintex-7 XC7K325T, Vitis HLS 2021.1 | Basys3 and your version, so area numbers differ. Change `part.tcl` for the Kintex |

The paper has no HDL version, so `hdl/afe.v` is ours. It keeps a running sum per window instead of storing
all samples, so it needs no block RAM.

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

C simulation must print `PASS: 100 events, 0 errors`, co-simulation must pass, and the HDL step must end with
`timing met`. Try `.\run_fi.bat hdl 50` first. This block is about four times larger than island detection, so
runs are slower; `hdl` and `hls` can run at the same time in two terminals.

## The three kinds of flips

New to this? Start with [how the fault injection works](../HOW_FAULT_INJECTION_WORKS.md).

- **Flip-flop:** one stored bit is inverted once.
- **RAM content:** one bit in a FIFO or in the prefix-sum memory is inverted and stays until it is overwritten.
  New for this block: HLS keeps the event data in RAM and HDL keeps it in flip-flops, so testing only
  flip-flops would favour HLS. Done on the Verilog from Vitis, where the stored bits are the same.
- **LUT configuration:** one truth-table bit is inverted and stays wrong until the FPGA is reconfigured.

Each run sends two events and puts the fault at a random clock of the first.
Exposure = number of bits x share of flips that cause a failure. Lower is better. `PASS_RULE.md` has the verdict rule.

**Not covered:** configuration bits for the wiring and for block RAM settings, output registers inside block
RAMs, and shift registers built from LUTs.

## Signals to probe

ap_start, ap_ready, packet_samples_empty_n, packet_samples_read, zeroed_integrals_write, zeroed_integrals_din,
ff_on, cfg_on, ram_on, fi_id, fi_bit, fi_addr, no, bad. HDL only: dut.state, dut.scnt, dut.v2, dut.oidx.

Written with AI assistance, except the authors' functions and the files in `paper/`.
