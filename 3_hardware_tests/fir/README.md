# FIR filter (warm-up)

A 16-tap low-pass filter: 16-bit input, 32-bit output, one sample per clock. It is a textbook block, used to get the test flow working, not to prove the card.

**Card:** HLS (S 0.80, the FIR example row in the workbook).

**Result:** HLS fits the card. It has fewer flip-flops (353 vs 377), a higher maximum clock and 12% less upset exposure (259 vs 294), for 50 more LUTs. Over 10,000 flips each, HDL never hung and HLS hung 7 times.

**Latency:** HDL 3 cycles, HLS 6 cycles.

**Signals to probe:** x_in_TVALID, x_in_TREADY, x_in_TDATA, y_out_TVALID, y_out_TREADY, y_out_TDATA, err, got.
