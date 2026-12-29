# Hardware tests

Same function, same ports and same test data, built once in HDL and once in HLS. Target: xc7a35tcpg236-1 (Basys3), 100 MHz.

**New here? Read [how the fault injection works](HOW_FAULT_INJECTION_WORKS.md) first.**

## Results

![HLS exposure compared with HDL](hls_vs_hdl.png)

| Block | Version | LUT | Flip-flops | Block RAM | DSP | Exposure, stored data | Exposure, LUT configuration |
| --- | --- | --- | --- | --- | --- | --- | --- |
| [ADAPT island detection](adapt_island_detection) | HDL | 634 | 854 | 0 | 0 | 57 | 1,029 |
|  | HLS | 946 | 1,572 | 7.5 | 18 | 83 | 3,719 |
| [ADAPT front end](adapt_front_end) | HDL | 2,842 | 2,248 | 0 | 0 | 1,426 | 16,652 |
|  | HLS | 2,833 | 2,498 | 29.5 | 0 | 2,087 | 11,319 |
| [ESPERTA storm warning](esperta_warning) | HDL | 276 | 168 | 0 | 2 | 5.7 | 301 |
|  | HLS | 399 | 296 | 0 | 8 | 7.1 | 97 |
| [Star-tracker centroiding](star_tracker_centroiding) | HDL | 293 | 404 | 0 | 3 | 84 | 894 |
|  | HLS | 1,057 | 1,695 | 0 | 2 | 132 | 1,279 |

- **Exposure** = number of bits × share of flips that cause a failure. Lower is better. Compare HDL with HLS inside one block only.
- **Stored data** = flip-flops, plus DSP registers or RAM contents where they were tested.
- The verdict rule of each block is in its `PASS_RULE.md`, written before its new runs.

`python collect_results.py` rebuilds `results_summary.csv` and the chart from the raw files in each `results/` folder.

## Other blocks

| Block | Status |
| --- | --- |
| [FIR filter](fir) | Warm-up on a textbook block, flip-flops only. HLS had 12% less exposure (259 against 294). Not used to judge the card |
| [CloudSatNet last stage](cloudsatnet_last_stage) | Written but never run, and dropped from the study: too slow to simulate, and the authors have no HDL version |

## Run a block yourself

You need Vivado and Vitis HLS (2026.1 was used) on the PATH, and Python with matplotlib. In a Windows terminal, from the block's folder:

```bat
cd hls
vitis-run --mode hls --tcl run_hls.tcl
cd ..\hdl
vivado -mode batch -source run_vivado.tcl
cd ..\fi
.\run_fi.bat hdl 5000
.\run_fi.bat hls 5000
python summarize.py
```

Try `.\run_fi.bat hdl 50` first. If Vivado is not in `C:\AMDDesignTools\2026.1\Vivado`, set `XILINX_VIVADO` to its folder.

To check only the HDL, without Vivado, use [Icarus Verilog](https://github.com/steveicarus/iverilog): copy `vectors/*.txt` into `hdl/`, then for example

```bash
iverilog -g2012 -o sim tb_cg.v cg.v && vvp sim       # prints PASS
```
