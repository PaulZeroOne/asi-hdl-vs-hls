# HDL or HLS? A decision card for spaceborne FPGA blocks

MSc tesina, Politecnico di Milano · Abhronil Paul · Supervisor: Prof. Serena Curzel

A spacecraft FPGA design is made of many blocks. Each one can be written by hand in **HDL** (Verilog/VHDL) or generated from C++ with **HLS**.

This project builds a scorecard, the **Aerospace Suitability Index (ASI)**, that makes the choice from the requirements alone, before any code exists. It then tests the card in two ways.

| Step | Question | Result so far |
| --- | --- | --- |
| [1. The card](1_card) | How is the choice made? | Six metrics, one score, one answer |
| [2. Literature check](2_literature_check) | Does it agree with real space designs? | **45 of 52** published blocks (κ 0.61) |
| [3. Hardware tests](3_hardware_tests) | Is the answer actually better when built? | Five of six blocks measured, **mixed** |

## 1. How the card works

```mermaid
flowchart LR
    A[Block requirements] --> B{Safety or<br>interface gate?}
    B -- yes --> HDL([HDL])
    B -- no --> C[Score six metrics<br>1 to 5 each]
    C --> D{Any metric at its<br>hard limit?}
    D -- yes --> HDL
    D -- no --> E{Total T<br>10 to 50}
    E -- "27 or less" --> HDL
    E -- "33 or more" --> HLS([HLS])
    E -- "in between" --> F{Algorithm likely<br>to change?}
    F -- no --> HDL
    F -- yes --> HLS
```

The six metrics: error tolerance, latency slack, dataflow regularity, algorithm volatility, throughput slack and interface complexity. A high score favours HLS.

## 2. Does it match what space teams did?

![Card score against the flow used in 52 published blocks](2_literature_check/literature_check.png)

Twenty of the 52 blocks are decided by a gate and are easy. On the 32 blocks that need scoring, the card matches **25** (κ 0.53). The [seven misses](2_literature_check#the-seven-misses) are explained one by one.

## 3. Does the choice hold up in hardware?

Each block is built twice, in HDL and in HLS, for the same FPGA (Artix-7 on a Basys3) at 100 MHz. Then thousands of single bit-flips are injected in simulation to see how often each version fails.

![Upset exposure of the HDL and HLS versions](3_hardware_tests/upset_exposure.png)

| Block | Card | What the build shows | Card supported? |
| --- | --- | --- | --- |
| [FIR filter](3_hardware_tests/fir) (warm-up) | HLS | HLS has 12% less upset exposure | Yes |
| [Star-tracker centroiding](3_hardware_tests/star_tracker_centroiding) | HLS | HLS is fast enough, but HDL has 43% less exposure | Partly |
| [ADAPT front end](3_hardware_tests/adapt_front_end) | HDL | HLS also meets the 300-cycle deadline (278 vs 274) | Not confirmed |
| [ADAPT island detection](3_hardware_tests/adapt_island_detection) | HDL | HDL has 64% less exposure, but misses 100 MHz | Open |
| [ESPERTA solar-storm warning](3_hardware_tests/esperta_warning) | HDL | HDL has 52% less exposure | Yes |
| [CloudSatNet last stage](3_hardware_tests/cloudsatnet_last_stage) | HLS | Not run yet | – |

**What this says so far:** a flip-flop in the HLS version is less likely to cause a failure in every block compared. But HLS often uses many more flip-flops, so in three of four blocks the hand-written version has less total exposure.

## Known limits

- Literature inputs are partly assumed. Interface complexity is a default value for all 52 blocks.
- Only flip-flops are injected. Configuration memory, block RAM and DSP registers are not, and configuration memory is a major upset target in SRAM FPGAs.
- Everything is simulation of the synthesised netlist. Nothing has run on the board or under a beam.
- Apart from the ADAPT HLS functions, both versions of each block were written for this project, with AI assistance. See [THIRD_PARTY.md](THIRD_PARTY.md) for what comes from others.

## Next steps

1. Pipeline the island-detection HDL so it meets 100 MHz, then rerun it.
2. Fix the HLS fault run of the ADAPT front end, which stops at its fault-free check.
3. Run the ESPERTA HDL implementation and the CloudSatNet block.
4. Read interface complexity and severity from each paper instead of assuming them.
"# asi-hdl-vs-hls" 
