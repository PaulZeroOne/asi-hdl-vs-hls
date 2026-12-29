# How the fault injection works

In space, a particle can flip a bit inside the FPGA. We copy that in simulation: **flip one bit on purpose, then check whether the output is still right.** Repeat thousands of times and count.

```mermaid
flowchart LR
    A[Design in<br>HDL or HLS] --> B[Vivado turns it into<br>a netlist of real FPGA cells]
    B --> C[Swap every cell for<br>a copy with a flip switch]
    C --> D[Simulate and<br>flip one random bit]
    D --> E{Output<br>correct?}
    E -- yes --> M([Masked])
    E -- wrong --> S([SDC])
    E -- nothing comes out --> F([Fatal])
    M & S & F -. repeat 5,000 to 20,000 times .-> D
```

## One run, step by step

1. Reset the design. Without any fault it must give the right answer, otherwise the campaign stops.
2. Send in real input data, such as one star or one detector event.
3. At a random clock cycle, flip **one** random bit.
4. Compare the output with the known correct answer.
5. Send one more input, to see whether the design has recovered.
6. Write the outcome to a CSV file and start again.

HDL and HLS get the same inputs, the same timing and the same number of flips.

## What gets flipped

| Flip | What it is in the FPGA | How long it lasts | Used in |
| --- | --- | --- | --- |
| **Flip-flop** | One stored bit | Until new data is written | All blocks |
| **DSP register** | One stored bit inside a multiplier block | Until new data is written | ESPERTA, star tracker |
| **RAM content** | One bit in a memory | Until new data is written | ADAPT front end |
| **LUT configuration** | One bit of the logic itself, so the circuit now computes something else | Until the FPGA is reconfigured | All blocks |

The first three together are called **stored data** in the results.

## How a bit is flipped

`prepare.py` replaces each cell in the netlist with a copy that has a number and one extra line. For a flip-flop, simplified:

```verilog
wire hit = ff_on && (fi_id == FI_ID);      // is this cell the target, right now?
always @(posedge C) q <= D ^ hit;          // normal value, or its opposite when hit
```

The testbench picks a cell number at random and switches `ff_on` on for one clock. For a LUT, one bit of its truth table is inverted instead, and it stays inverted to the end of the run.

## What can happen

| Outcome | Meaning |
| --- | --- |
| **Masked** | Nothing. The bit was not in use, or was overwritten in time |
| **SDC** (silent data corruption) | A wrong answer with no warning |
| **Fatal** | The design hangs and an answer never arrives |

## The number to compare: exposure

A design with a low failure rate can still be worse if it has many more bits to hit. Exposure combines both:

> **exposure = number of bits × share of flips that cause a failure**

Example, flip-flops in ADAPT island detection:

| | Bits | Failures in 5,000 flips | Exposure |
| --- | --- | --- | --- |
| HDL | 854 | 332 (6.6%) | **57** |
| HLS | 1,572 | 264 (5.3%) | **83** |

A flip-flop in the HLS version is a little less likely to cause a failure, but there are almost twice as many, so HDL is better. **Lower is better.** Compare exposure only within one block, not between blocks.

Every exposure has a 95% range (Wilson interval), because the flips are random. If the ranges of HDL and HLS overlap, we call it a tie.

## What this does not tell you

- **Wiring is not tested.** Most of the FPGA's configuration memory sets the wiring between cells. A netlist simulation cannot reach it; that needs a test on the board.
- **A few small stores are left out.** LUT shift registers are not flipped. In ADAPT island detection, neither are the block RAMs and DSP registers, which only the HLS version has. Each `uncovered.txt` lists them.
- **It is not a failure rate in orbit.** That also needs the particle rate of the orbit and the sensitivity of the chip.
- **All bits are treated as equally easy to hit.**
- **One flip at a time.** No double upsets and no protection such as triplication or scrubbing.

## Which file does what

| File in `fi/` | Job |
| --- | --- |
| `run_fi.bat` | Runs everything below for one version |
| `make_netlist.tcl` | Vivado: design to netlist |
| `prepare.py` | Swaps the cells and lists everything that can be hit |
| `fi_cells.v` | The flip-flops and LUTs with a flip switch |
| `tb_fi.v` | The testbench: picks the target, flips it, checks the output |
| `summarize.py` | Tables, plots and verdict |

The raw outcome of every run is in each block's `results/` folder. To redraw the plots without Vivado, run `python summarize.py ../results` from `fi/`.
