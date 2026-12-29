# Literature check

The card scores 52 published space FPGA blocks, using requirements only. Its answer is compared with the flow the authors really used.

| Set | Matches | κ |
| --- | --- | --- |
| All blocks | 45 / 52 | 0.61 |
| Scored blocks (gates removed) | 25 / 32 | 0.53 |
| – calibration set | 9 / 13 | 0.40 |
| – test set | 16 / 19 | 0.56 |

κ is agreement beyond chance (0 = chance, 1 = perfect). Settings: SSO orbit, 100 MHz unless stated.

## The seven misses

| Block | Team | Card | Why |
| --- | --- | --- | --- |
| Star-tracker FGF centroiding | HLS | HDL | Needs floating point, which the tie-break ignores |
| CCSDS-123.0-B-2 compressor | HLS | HDL | The paper set out to study HLS, so HLS was a given |
| CCSDS-123.0-B-2 + encryption | HLS | HDL | Same: HLS was the subject of the paper |
| Orbit propagator | HLS | HDL | Lab prototype scored as if it were flight-critical |
| iVisNav least-squares core | HLS | HDL | Lab prototype scored as if it were flight-critical |
| OPS-SAT anomaly detection | HDL | HLS | Team ported to VHDL without stating why: a real counterexample |
| CHIME cloud detection (SVM) | HDL | HLS | The spec was assumed to be still changing |

For CHIME, a [later paper by the team](https://accedacris.ulpgc.es/server/api/core/bitstreams/63466c3a-7a07-4ba4-957e-7e048514a0c7/content) expects the SVM parameters to stay stable. With that input the card says HDL and the total would be 46 / 52. The headline stays at **45 / 52**, because correcting only a miss after seeing the answer would be cherry-picking.

## Six more blocks

Six blocks with stated requirements were scored later: two cloud-detection networks, two network-routing networks, a ship detector and a video-encryption generator. The card matches 5 of them, which gives **50 / 58** (κ 0.67). The miss is the video-encryption generator (built in HLS, card says HDL). All six were built in HLS, so they test only one side of the card. The headline stays at 45 / 52.

## Read this before trusting the numbers

- Agreement means the card thinks like space teams do. It does not prove the choice was the best one.
- Interface complexity is a default value for every block, and several papers were read only as abstracts.
- The inputs here are coarser than in the hardware tests. That is why ESPERTA scores HLS here but HDL there, where a harsh orbit is assumed.

## Files

- `blocks_52.csv`: every block with its levels, score, card answer and published flow. `assumed_levels` lists the inputs the paper did not state.
- `blocks_58.csv`: the same with the six later blocks, marked `added`.
- `papers_52.csv`: the 52 papers reviewed for the tesina (not the same list as the blocks). `Read` says how much of each was read.
- `plot_literature_check.py`: rebuilds the chart and the table above from the workbook.
