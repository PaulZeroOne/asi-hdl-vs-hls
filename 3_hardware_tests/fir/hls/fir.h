#ifndef FIR_H
#define FIR_H
#include <ap_int.h>
#include <hls_stream.h>

#define N 16
typedef ap_int<16> data_t;
typedef ap_int<16> coef_t;
typedef ap_int<36> acc_t;
typedef ap_int<32> out_t;

void fir(hls::stream<data_t> &x_in, hls::stream<out_t> &y_out);
#endif
