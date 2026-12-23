# ADAPT front end

First processing stage of the ADAPT gamma-ray instrument (balloon). For each event it subtracts pedestals from 16 channels × 256 samples, sums four time windows and removes small signals.

The HLS functions are the authors' own (Sudvarg et al., ACM CF '24, MIT); only the wrapper was changed, to one ALPHA chip with stream ports. The HDL version was written for this project.

**Requirements:** 200,000 events per second, 3 µs latency = 300 cycles at 100 MHz.

**Card:** HDL (T 33, S 0.59), because the 300-cycle deadline triggers the latency limit. Without that deadline it would say HLS. Scored before building.

| ET | LS | DR | AV | TS | IC |
| --- | --- | --- | --- | --- | --- |
| 5 | **2** | 3 | 2 | 3 | 3 |

**Result:** not confirmed. HLS also meets the deadline: 278 cycles (280 in co-simulation) against 274 for HDL. This version was already heavily optimised by its authors. HLS uses fewer LUTs (3489 vs 5754) but 33.5 block RAMs against none.

When events arrive back to back, the HLS latency grows to about 550 cycles because they queue. At the required rate there are 500 cycles between events, so they should not queue.

**Open:** the HLS fault run stops at its fault-free check, so only HDL has a fault result.

**Signals to probe:** pkt_in_TVALID, pkt_in_TREADY, integ_out_TVALID, integ_out_TREADY, integ_out_TDATA, peds_address0, peds_ce0, ap_ready, ap_done, ap_idle, got, err.
