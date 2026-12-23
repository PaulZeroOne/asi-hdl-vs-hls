# The ASI card (v2.4)

[ASI_card_v2.4_calculator.xlsx](ASI_card_v2.4_calculator.xlsx) does all the scoring. Fill the yellow cells in **Project** and **Blocks**, then read **Results**. **Walkthrough** shows one block step by step.

## Step 1: gates

Any "yes" means HDL, with no scoring:

- The block is an interface, clock or configuration function.
- It is safety-critical or commands actuators.
- Its latency must be exact to the clock cycle.
- Harsh orbit, critical severity and nothing checks its output.

If a frozen standard already has a qualified IP core, reuse that core.

## Step 2: six metrics, 1 (favours HDL) to 5 (favours HLS)

| Metric | Question | Card weight |
| --- | --- | --- |
| ET, error tolerance | How bad is a wrong output, in this orbit? | 3 |
| LS, latency slack | How many clock cycles until the deadline? | 2 |
| DR, dataflow regularity | Is it a regular stream or control logic? | 2 |
| AV, algorithm volatility | Will the algorithm change later? | 1 |
| TS, throughput slack | How many samples per clock per lane? | 1 |
| IC, interface complexity | How many protocols and clock domains? | 1 |

Latency slack is about **when one result is due**. Throughput slack is about **how fast data keeps arriving**.

## Step 3: decision

`T = 3·ET + 2·LS + 2·DR + AV + TS + IC`, from 10 to 50.

- **Hard limit:** HDL if ET ≤ 2, LS ≤ 2, DR = 1 or TS = 1, whatever the total.
- **T ≤ 27:** HDL. **T ≥ 33:** HLS.
- **In between:** HLS if AV ≥ 4, otherwise HDL.

The spreadsheet's official answer uses a finer score **S** from 0 to 1 (unrounded weights, continuous LS and TS). Its uncertain band is 0.425 to 0.575. A tight schedule, team experience or free device space can shift both thresholds slightly.

References and the reasoning behind each weight are in the workbook.
