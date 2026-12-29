# How the card is judged on this block

Written before the new versions were injected. The first version of this block was already tested on
flip-flops only and favoured HDL (23 against 48), so this is a repeat with better coverage, not a blind test.

**Card v2.4 says HDL** for a harsh orbit (T 37, S 0.67, error-tolerance cap): ET 2, LS 5, DR 5, AV 1, TS 5, IC 5.
The paper names no orbit. Harsh is our choice, because the block has to work around the particle storm it warns about.
In low Earth orbit ET becomes 3, the cap goes away and the card says HLS (S 0.75).

1. **Requirement.** Each version must meet 100 MHz after place and route. The paper gives no deadline; the
   forecast itself is issued minutes after the flare, so both versions are far fast enough.
2. **Reliability.** Compare the exposure = number of bits x share of flips that cause a failure:
   - stored data: flip-flops + registers inside the DSP blocks, added together;
   - LUT configuration bits.
   The lower exposure is better, if the 95 % ranges do not overlap.
3. **Verdict.** Card supported if its choice is better on both. Contradicted if worse on both. Otherwise mixed.

Adding flip-flops and DSP registers assumes both have about the same upset rate per bit.
The card also weighs development effort and later changes, which this test does not measure.
