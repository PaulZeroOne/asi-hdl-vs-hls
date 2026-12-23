# CloudSatNet last stage

The final layers of a published neural network that decides whether a satellite image is too cloudy to keep: three small convolutions, one pooling and two dense layers. The whole network is too slow to simulate thousands of times.

Network: Pitonak et al., Remote Sensing 14:3180 (2022), [doi 10.3390/rs14133180](https://doi.org/10.3390/rs14133180). The trained weights are public. Both hardware versions were written for this project.

**Requirements:** 10 frames per second at 512×512×3, 100 ms deadline. Severity, orbit and in-orbit retraining are assumptions, because the paper names no mission.

**Card:** HLS (T 50, S 0.97), scored for the whole network before building. The authors also used HLS. In a harsh orbit with major severity the card says HDL.

| ET | LS | DR | AV | TS | IC |
| --- | --- | --- | --- | --- | --- |
| 5 | 5 | 5 | 5 | 5 | 5 |

**Status:** not synthesised or fault-tested yet. In simulation the HDL and the HLS C++ match the reference exactly on 64 image tiles, and the reference picks the same class as the published network on all 64. These tiles have no ground truth, so do not quote an accuracy from them.

**To run:** fetch the weights first. They are not in this repo because their source gives no licence.

```bash
cd vectors
pip install numpy onnx
python get_model.py       # download, checksum
python gen_vectors.py     # writes the weights into hdl/ and hls/
```

Then follow the [common steps](../README.md#run-a-block-yourself). Start with `run_fi.bat hdl 100` to see how long it takes.

A flip that changes the numbers but not the cloudy/clear answer is counted separately from a wrong answer.

**Signals to probe:** feat_in_TVALID, feat_in_TREADY, dec_out_TVALID, dec_out_TREADY, dec_out_TDATA, cloudy, dut.state, dut.l, dut.p, dut.o (HDL only).
