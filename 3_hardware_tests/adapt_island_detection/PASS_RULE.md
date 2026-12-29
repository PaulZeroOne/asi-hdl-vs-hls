# How the card is judged on this block

Written before any failure rate was looked at.

**Card v2.4 says HLS** (T 41, S 0.765): ET 5, LS 5, DR 2, AV 2, TS 5, IC 5.

It first said HDL. That used 3 us as a latency deadline, but in the paper 3 us is the trigger holdoff,
the shortest time between two triggers. The paper sets no latency limit, so the deadline was removed.

1. **Requirement.** Each version must meet 100 MHz after place and route and accept one event every
   302 cycles (the interval of the published pipeline, faster than the 200,000 events/s it needs).
   If only one version passes, that version is the right choice.
2. **Reliability.** If both pass, compare the exposure separately for flip-flops and for LUT
   configuration bits: exposure = number of bits x share of flips that cause a failure.
   The version with the lower exposure is better, if the 95 % ranges do not overlap.
3. **Verdict.** Card supported if its choice is better on both. Contradicted if worse on both.
   Mixed if the two disagree.

The card also weighs development effort and later changes, which this test does not measure.
