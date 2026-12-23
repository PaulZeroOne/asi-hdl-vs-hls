#include "fir.h"

static const coef_t C[N] = {0, 183, 259, -541, -1665, 0, 6025, 12124,
                            12124, 6025, 0, -1665, -541, 259, 183, 0};

void fir(hls::stream<data_t> &x_in, hls::stream<out_t> &y_out) {
#pragma HLS INTERFACE mode=axis port=x_in
#pragma HLS INTERFACE mode=axis port=y_out
#pragma HLS INTERFACE mode=ap_ctrl_none port=return
#pragma HLS PIPELINE II=1

    static data_t sr[N];
#pragma HLS ARRAY_PARTITION variable=sr type=complete
#pragma HLS RESET variable=sr

    data_t x = x_in.read();
SHIFT:
    for (int i = N - 1; i > 0; i--) sr[i] = sr[i - 1];
    sr[0] = x;

    acc_t acc = 0;
MAC:
    for (int i = 0; i < N; i++) acc += (acc_t)(sr[i] * C[i]);

    y_out.write((out_t)(acc >> 15));
}
