// One ADAPT ALPHA front end, from the published HLS kernel (version 5) of Sudvarg et al., CF'24,
// MIT licence (github.com/McKelvey-Engineering-CSE/adapt_fpga).
#ifndef AFE_H
#define AFE_H
#include <stdint.h>
#include <hls_stream.h>
#include <hls_vector.h>

typedef hls::vector<uint16_t, 16> vec_uint16_16;
typedef hls::vector<int32_t, 16> vec_int32_16;
#define NUM_CHANNELS 16
#define NUM_SAMPLES 256
#define NUM_INTEGRALS 4

void afe(hls::stream<vec_uint16_16> &packet_samples,
         const uint8_t bank, const uint8_t starting_sample_number, const int16_t base_addr,
         const vec_uint16_16 peds[2 * NUM_SAMPLES],
         const int16_t bounds[2 * NUM_INTEGRALS],
         const int32_t zero_thresholds[NUM_INTEGRALS],
         hls::stream<vec_int32_16> &zeroed_integrals);
#endif
