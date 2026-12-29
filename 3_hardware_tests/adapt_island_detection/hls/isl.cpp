#include "isl.h"

// ---------------- unchanged from 5-preprocess.cpp (adapt_fpga, branch computing-frontiers-2024)
void island_detection(hls::stream<vec_int32_16> & merged_integrals,
                         hls::stream<vec_int32_16> & island_output,
                         hls::stream<int16_t> & stream_num_islands) {
    bool in_island_tmp;
    int16_t num_islands_tmp;
    vec_int32_16 integral;
    island_integrals: for (uint8_t i = 0; i < NUM_INTEGRALS; ++i) {
        island_alphas: for (uint8_t a = 0; a < NUM_ALPHAS; ++a) {
            integral = merged_integrals.read();

            if (i == INTEGRAL_NUM) {

                island_channels: for (uint8_t c = 0; c < NUM_CHANNELS; ++c) {
                    bool in_island = (a == 0 && c == 0) ? 0 : in_island_tmp;
                    int16_t num_islands = (a == 0 && c == 0) ? 0 : num_islands_tmp;
                    if(integral[c] && !in_island) {
                        in_island = true;
                        ++num_islands;
                    }
                    else if (!integral[c] && in_island) {
                        in_island = false;
                    }
                    in_island_tmp = in_island;
                    num_islands_tmp = num_islands;
                }
            }

            island_output << integral;
        }
        if (i == INTEGRAL_NUM)
            stream_num_islands << num_islands_tmp;
    }

}

void centroiding(hls::stream<vec_int32_16> & island_output,
                 hls::stream<int16_t> & stream_num_islands,
                 hls::stream<vec_int32_16> & centroiding_output,
                 hls::stream<Centroid> & stream_centroid) {
    uint16_t position_tmp;
    uint16_t signal_tmp;
    vec_int32_16 integral;
    Centroid centroid;
    centroiding_integrals: for (uint8_t i = 0; i < NUM_INTEGRALS; ++i) {
        centroiding_alphas: for (uint8_t a = 0; a < NUM_ALPHAS; ++a) {
            integral = island_output.read();

            if (i == INTEGRAL_NUM) {

                centroiding_channels: for (uint8_t c = 0; c < NUM_CHANNELS; ++c) {
                    uint16_t position = (a == 0 && c == 0) ? 0 : position_tmp;
                    uint16_t signal = (a == 0 && c == 0) ? 0 : signal_tmp;
                    const uint16_t pos = a * NUM_CHANNELS + c;
                    position += pos * integral[c];
                    signal += integral[c];
                    position_tmp = position;
                    signal_tmp = signal;
                }
            }

            centroiding_output << integral;
        }
        if (i == INTEGRAL_NUM) {
            centroid.count = stream_num_islands.read();
            centroid.position = (centroid.count > 0) ? position_tmp / signal_tmp : 0;
            centroid.signal = (centroid.count > 0) ? signal_tmp : 0;
            stream_centroid << centroid;
        }
    }
}
// ---------------- end of unchanged code

void isl(hls::stream<vec_int32_16> &merged_integrals,
         hls::stream<vec_int32_16> &integ_out,
         hls::stream<Centroid> &cent_out) {
    // In the paper this stage sits between internal FIFOs. Without register_mode=off Vitis adds
    // register slices at every port, which would then dominate the fault results.
#pragma HLS INTERFACE mode=axis register_mode=off port=merged_integrals
#pragma HLS INTERFACE mode=axis register_mode=off port=integ_out
#pragma HLS INTERFACE mode=axis register_mode=off port=cent_out
#pragma HLS INTERFACE mode=ap_ctrl_none port=return
    hls::stream<vec_int32_16> island_output;
    hls::stream<int16_t> stream_num_islands;
    // same depths as dataflow() in the original
#pragma HLS STREAM variable=island_output depth=20
#pragma HLS STREAM variable=stream_num_islands depth=1
#pragma HLS DATAFLOW
    island_detection(merged_integrals, island_output, stream_num_islands);
    centroiding(island_output, stream_num_islands, integ_out, cent_out);
}
