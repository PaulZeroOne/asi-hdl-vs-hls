// ESPERTA SEP warning block in Vitis HLS, fp32 as in Antunes et al. 2026.
// Six logistic models (3 longitude bands x S1/S2), weights from Alberti et al. 2017.
// One flare per call: in 128-bit beat {log10 R, log10 X, longitude} (fp32, west positive),
// out 8-bit warning mask (bits 0-2: S1 east/intermediate/west, bits 3-5: S2).
#include <ap_int.h>
#include <hls_stream.h>
#include <hls_math.h>
#include "esperta_coef.h"

static float as_float(ap_uint<32> u) {
    union { unsigned int i; float f; } c; c.i = u.to_uint(); return c.f;
}

void esperta(hls::stream<ap_uint<128> > &flare_in, hls::stream<ap_uint<8> > &warn_out) {
#pragma HLS INTERFACE mode=axis port=flare_in
#pragma HLS INTERFACE mode=axis port=warn_out
#pragma HLS INTERFACE mode=ap_ctrl_none port=return
#pragma HLS PIPELINE II=1
    ap_uint<128> b = flare_in.read();
    float lon = as_float(b.range(31, 0)), x2 = as_float(b.range(63, 32)), x3 = as_float(b.range(95, 64));
    float x23 = x2 * x3;
    bool band[3];
#pragma HLS ARRAY_PARTITION variable=band type=complete
    band[0] = lon >= -120.0f && lon <= -41.0f;
    band[1] = lon >= -40.0f && lon <= 19.0f;
    band[2] = lon >= 20.0f && lon <= 120.0f;
    ap_uint<8> mask = 0;
MODELS:
    for (int k = 0; k < 6; k++) {
#pragma HLS UNROLL
        float z = B[k][0] + B[k][1] * x2 + B[k][2] * x3 + B[k][3] * x23;
        float p = 1.0f / (1.0f + hls::expf(-z));
        mask[k] = band[k % 3] && (p > TH[k]);
    }
    warn_out.write(mask);
}
