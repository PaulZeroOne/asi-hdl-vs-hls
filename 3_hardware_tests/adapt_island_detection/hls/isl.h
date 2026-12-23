// ADAPT island detection + centroiding stage, taken from the published HLS kernel
// (version 5) of Sudvarg et al., CF'24, MIT licence (github.com/McKelvey-Engineering-CSE/adapt_fpga).
// Wrapper change only: the stage is the top function, with AXI-Stream ports.
#ifndef ISL_H
#define ISL_H
#include <stdint.h>
#include <hls_stream.h>
#include <hls_vector.h>

typedef hls::vector<int32_t, 16> vec_int32_16;
#define NUM_CHANNELS 16
#define NUM_INTEGRALS 4
#define NUM_ALPHAS 5
#define INTEGRAL_NUM 3

struct Centroid {
    uint16_t position;
    uint16_t signal;
    int16_t count;
};

void isl(hls::stream<vec_int32_16> &merged_integrals,
         hls::stream<vec_int32_16> &integ_out,
         hls::stream<Centroid> &cent_out);
#endif
