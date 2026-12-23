# ADAPT island detection

Next stage of the same instrument: finds groups of neighbouring channels that saw light ("islands") and computes the centre of the signal.

The HLS functions are the authors' own (Sudvarg et al., ACM CF '24, MIT); only the wrapper was changed. The HDL version was written for this project.

**Requirements:** 200,000 events per second, 3 µs latency for the whole front-end chain = 300 cycles at 100 MHz.

**Card:** HDL (T 35, S 0.63), because the 300-cycle deadline triggers the latency limit. Scored before building.

| ET | LS | DR | AV | TS | IC |
| --- | --- | --- | --- | --- | --- |
| 5 | **2** | 2 | 2 | 5 | 5 |

**Result:** open. HDL is far smaller (684 vs 3762 flip-flops), takes 34 cycles against 85 to 156, and has 64% less upset exposure (371 vs 1041).

But **the HDL version misses the 100 MHz target**: 17 multiply-adds are chained in one clock cycle, which limits it to about 28 MHz. HLS meets 100 MHz and also fits the 300 cycles. The HDL needs pipelining before this block counts for or against the card.

**Signals to probe:** merged_integrals_TVALID, merged_integrals_TREADY, integ_out_TVALID, integ_out_TREADY, cent_out_TVALID, cent_out_TREADY, cent_out_TDATA, dut.bcnt, dut.cnt, dut.dividing (HDL only).
