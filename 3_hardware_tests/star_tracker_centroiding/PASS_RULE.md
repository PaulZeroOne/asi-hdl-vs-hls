# How the card is judged on this block

Written before the new versions were injected. The first version of this block was already tested on
flip-flops only and favoured HDL (67 against 116), so this is a repeat with better coverage, not a blind test.

**Card v2.4 says HLS** (T 38, S 0.71): ET 4, LS 4, DR 3, AV 2, TS 5, IC 5.
The authors built both. They found HDL faster and smaller for this block and used HLS for a more complex one.

1. **Requirement.** Each version must meet 100 MHz after place and route and keep up with 300 stars per frame
   at 20 frames per second (one star every 16,667 clocks).
2. **Reliability.** Compare the exposure = number of bits x share of flips that cause a failure:
   - stored data: flip-flops + registers inside the DSP blocks, added together;
   - LUT configuration bits.
   The lower exposure is better, if the 95 % ranges do not overlap.
3. **Verdict.** Card supported if its choice is better on both. Contradicted if worse on both. Otherwise mixed.

Adding flip-flops and DSP registers assumes both have about the same upset rate per bit.
The card also weighs development effort and later changes, which this test does not measure.
