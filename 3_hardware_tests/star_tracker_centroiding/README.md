# Star-tracker centroiding

Finds the centre of a star from a 5×5 or 3×3 patch of pixels. Defined in Panousopoulos et al., J. Real-Time Image Processing 21:16 (2024), who built it in both VHDL and HLS.

**Requirements:** 300 stars per frame, 20 frames per second, 50 ms deadline, 100 MHz.

**Card:** HLS (T 38, S 0.71), scored before building.

| ET | LS | DR | AV | TS | IC |
| --- | --- | --- | --- | --- | --- |
| 4 | 4 | 3 | 2 | 5 | 5 |

**Result:** partly supported. HLS needs at most 65 cycles per star and has more than 16,000 available, so speed is no problem. But it uses three times the flip-flops (516 vs 164), and HDL has 43% less upset exposure (67 vs 116).

**Signals to probe:** pix_in_TVALID, pix_in_TREADY, pix_in_TDATA, cent_out_TVALID, cent_out_TREADY, cent_out_TDATA, dut.state (HDL only), err, got.
