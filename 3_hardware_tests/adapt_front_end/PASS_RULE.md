# How the card is judged on this block

Written before any fault result was looked at.

**Card v2.4 says HLS** (T 39, S 0.73): ET 5, LS 5, DR 3, AV 2, TS 3, IC 3.

It first said HDL (T 33). That used 3 us as a latency deadline, but in the paper 3 us is the trigger
holdoff, the shortest time between two triggers. The paper sets no latency limit, so LS goes from 2 to 5.

1. **Requirement.** Each version must meet 100 MHz after place and route and accept one event every
   302 cycles (the interval of the published pipeline). If only one passes, it is the right choice.
2. **Reliability.** If both pass, compare the exposure = number of bits x share of flips that cause a failure:
   - stored data: flip-flops + RAM contents, added together, because the two versions keep the same event
     data in different places;
   - LUT configuration bits.
   The lower exposure is better, if the 95 % ranges do not overlap.
3. **Verdict.** Card supported if its choice is better on both. Contradicted if worse on both. Otherwise mixed.

Adding flip-flops and RAM assumes both have about the same upset rate per bit.
The card also weighs development effort and later changes, which this test does not measure.
