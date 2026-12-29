# HDL or HLS? A decision card for spaceborne FPGA blocks

MSc tesina, Politecnico di Milano · Abhronil Paul · Supervisor: Prof. Serena Curzel

A spacecraft FPGA design is made of many blocks. Each one can be written by hand in **HDL** (Verilog/VHDL) or generated from C++ with **HLS**.

This project builds a scorecard, the **Aerospace Suitability Index (ASI)**, that makes the choice from the requirements alone, before any code exists. It then tests the card in two ways.

| Step | Question | Result so far |
| --- | --- | --- |
| [1. The card](1_card) | How is the choice made? | Six metrics, one score, one answer |
| [2. Literature check](2_literature_check) | Does it agree with real space designs? | **45 of 52** published blocks (κ 0.61) |
| [3. Hardware tests](3_hardware_tests) | Does the chosen version also fail less often? | **No clear link**: 2 of 4 blocks contradict the card, 2 are mixed |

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

## 3. Does the chosen version also fail less often?

Four published space blocks are built twice, in HDL and in HLS, for the same FPGA (Artix-7 on a Basys3) at 100 MHz. Then thousands of single bits are flipped in simulation to see how often each version fails. **[How the fault injection works, in simple steps](3_hardware_tests/HOW_FAULT_INJECTION_WORKS.md)**

![HLS exposure compared with HDL](3_hardware_tests/hls_vs_hdl.png)

| Block | Card said | Stored data | LUT configuration | Card and reliability |
| --- | --- | --- | --- | --- |
| [ADAPT island detection](3_hardware_tests/adapt_island_detection) | HLS | HDL better | HDL better | Contradicted |
| [ADAPT front end](3_hardware_tests/adapt_front_end) | HLS | HDL better | HLS better | Mixed |
| [ESPERTA solar-storm warning](3_hardware_tests/esperta_warning) | HDL | Tie | HLS better | Mixed |
| [Star-tracker centroiding](3_hardware_tests/star_tracker_centroiding) | HLS | HDL better | HDL better | Contradicted |

All eight versions meet 100 MHz.

**What this says**

- The card predicts which flow space teams choose. It does **not** predict which version survives bit-flips better, so an HLS answer is not a reliability claim.
- For stored data, HDL was better in three blocks and tied in one. For LUT configuration it is two against two.
- What is tested matters. In the ADAPT front end, flipping only flip-flops would have made HLS look over seven times better, because it keeps its data in RAM instead.
- The card also weighs development effort and later changes. These tests do not measure that.

## Known limits

- Literature inputs are partly assumed. Interface complexity is a default value for all 52 blocks.
- The wiring part of the configuration memory, its largest part, is not tested. It needs a test on the board.
- In island detection, the block RAMs and DSP registers of the HLS version are not flipped, so its real exposure is higher than shown.
- Everything is simulation. Nothing has run on the board or under a beam.
- Four blocks are too few for a statistical claim.
- Three of the four were already tested in an earlier version of this repo, on flip-flops only, so those are repeats and not blind tests.
- Apart from the ADAPT HLS functions, both versions of each block were written for this project, with AI assistance. See [THIRD_PARTY.md](THIRD_PARTY.md) for what comes from others.

## Next steps

1. Flip wiring bits on a real Basys3.
2. Read interface complexity and severity from each paper instead of assuming them.
