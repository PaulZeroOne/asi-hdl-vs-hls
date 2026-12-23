// One ALPHA front end of ADAPT, taken from the published HLS kernel (version 5,
// "prefix-sum integrals") of Sudvarg et al., CF'24. MIT licence (see ADAPT_ORIGINAL_README.md).
// Wrapper changes only: one ALPHA instead of five, AXI-Stream in/out instead of m_axi,
// header (bank, starting sample, fine time) carried in the first stream beat.
#ifndef AFE_H
#define AFE_H
#include <stdint.h>
#include <hls_stream.h>
#include <hls_vector.h>

typedef hls::vector<uint16_t, 16> vec_uint16_16;
typedef hls::vector<int32_t, 16>  vec_int32_16;

#define NUM_CHANNELS 16
#define NUM_SAMPLES 256
#define NUM_INTEGRALS 4

void afe(hls::stream<vec_uint16_16> &pkt_in,
         const vec_uint16_16 peds[2 * NUM_SAMPLES],
         const int16_t bounds[2 * NUM_INTEGRALS],
         const int32_t zero_thresholds[NUM_INTEGRALS],
         hls::stream<vec_int32_16> &integ_out);
#endif
