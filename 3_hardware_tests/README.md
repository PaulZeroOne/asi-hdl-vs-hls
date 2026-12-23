# Hardware tests

Same function, same ports and same test data, built once in HDL and once in HLS. Target: xc7a35tcpg236-1 (Basys3), 100 MHz.

## Results

| Block | Flow | LUT | FF | BRAM | DSP | Max clock | Failures per upset | Exposure |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| [FIR filter](fir) | HDL | 91 | 377 | 0 | 12 | 148 MHz | 78.0% | 294 |
|  | HLS | 141 | 353 | 0 | 12 | 235 MHz | 73.5% | 259 |
| [Star-tracker centroiding](star_tracker_centroiding) | HDL | 347 | 164 | 0 | 0 | 131 MHz | 40.6% | 67 |
|  | HLS | 253 | 516 | 0 | 2 | 169 MHz | 22.6% | 116 |
| [ADAPT front end](adapt_front_end) | HDL | 5754 | 3038 | 0 | 0 | 103 MHz | 55.2% | 1676 |
|  | HLS | 3489 | 3929 | 33.5 | 0 | 114 MHz | –³ | –³ |
| [ADAPT island detection](adapt_island_detection) | HDL | 497 | 684 | 0 | 17 | **28 MHz**² | 54.2% | 371 |
|  | HLS | 2278 | 3762 | 7.5 | 18 | 132 MHz | 27.7% | 1041 |
| [ESPERTA warning](esperta_warning) | HDL | 1453¹ | 178¹ | 0¹ | 4¹ | – | 13.2% | 23 |
|  | HLS | 2590 | 1972 | 0 | 24 | 108 MHz | 2.5% | 48 |
| [CloudSatNet last stage](cloudsatnet_last_stage) | both | not run yet | | | | | | |

- **Failures per upset:** share of injected bit-flips that gave a wrong output or a hang.
- **Exposure:** flip-flops × failure rate. It estimates how often the whole block fails, so it is the number to compare.
- **Max clock:** estimated from the timing slack at 100 MHz.
- ¹ Resources after synthesis only; the full HDL implementation was interrupted.
- ² Misses the 100 MHz target. The fault result is still valid because it checks logic, not timing, but it will change once the block is pipelined.
- ³ The fault-free check of this run fails, cause not found yet, so there is no result.

`python collect_results.py` rebuilds `results_summary.csv` and the chart from the raw reports in each `results/` folder. Computer and user names were removed from the Vivado reports; nothing else was changed.

## How the fault injection works

1. Vivado turns the design into a netlist of real FPGA cells.
2. `prepare.py` swaps every flip-flop for one that can be flipped on command.
3. Each run flips one random flip-flop at one random cycle and compares the output with the correct one.
4. The run counts as **masked** (no effect), **wrong output** or **hang**.

In the first ADAPT runs, some flips landed after the run had finished and always counted as masked. `collect_results.py` drops them, and the testbenches here no longer do this. In the FIR and centroiding runs, flips cover only the first part of each run.

## Run a block yourself

You need Vivado and Vitis HLS (2026.1 was used) on the PATH, and Python with matplotlib. In a Windows command prompt, from the block's folder:

```bat
cd hls
vitis-run --mode hls --tcl run_hls.tcl
cd ..\hdl
vivado -mode batch -source run_vivado.tcl
cd ..\fi
run_fi.bat hdl 2000
run_fi.bat hls 2000
python summarize.py
```

In PowerShell, write `.\run_fi.bat`. ESPERTA and CloudSatNet need a small change, given in their own pages.

To check only the HDL, without Vivado, use [Icarus Verilog](https://github.com/steveicarus/iverilog): copy `vectors/*.txt` into `hdl/`, then

```bash
iverilog -g2012 -o sim tb_fir.v fir.v && vvp sim     # prints PASS
```
