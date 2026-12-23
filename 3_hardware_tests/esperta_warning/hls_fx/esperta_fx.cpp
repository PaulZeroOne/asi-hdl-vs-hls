// ESPERTA SEP warning block, fixed-point Vitis HLS version.
// Same function, number formats and throughput target as hdl/esperta.v, so the comparison
// isolates HLS vs hand-written RTL (no floating-point IP, no fp32-vs-fixed difference):
//   P > th  <=>  eta - logit(th) > 0,  inputs fp32 -> Q12.20, weights Q8.24, sums Q20.44.
#include <ap_int.h>
#include <hls_stream.h>
#include "esperta_coef_fx.h"

// fp32 bit pattern -> signed Q12.20, truncated toward zero, saturated
static ap_int<32> f2q(ap_uint<32> f) {
#pragma HLS INLINE
    ap_uint<8>  e = f.range(30, 23);
    ap_uint<56> m = 0;
    m.range(22, 0) = f.range(22, 0);
    m[23] = 1;
    int sh = (int)e - 130;                       // exponent - bias - 23 + 20
    ap_uint<56> mag;
    if (e == 0 || sh <= -24) mag = 0;
    else if (sh >= 8)        mag = 0x7fffffff;
    else if (sh >= 0)        mag = m << sh;
    else                     mag = m >> (-sh);
    if (mag > 0x7fffffff) mag = 0x7fffffff;
    ap_int<32> q = mag.range(31, 0);
    return f[31] ? ap_int<32>(-q) : q;
}

void esperta(hls::stream<ap_uint<128> > &flare_in, hls::stream<ap_uint<8> > &warn_out) {
#pragma HLS INTERFACE mode=axis port=flare_in
#pragma HLS INTERFACE mode=axis port=warn_out
#pragma HLS INTERFACE mode=ap_ctrl_none port=return
#pragma HLS PIPELINE II=21
    // II=21 is the hand-written version's rate, so HLS may share its multipliers too
    const ap_int<32> D = 1 << 20;                // 1 degree in Q12.20
    ap_uint<128> b = flare_in.read();
    ap_int<32> lon = f2q(b.range(31, 0));
    ap_int<32> x[3];
    x[0] = f2q(b.range(63, 32));
    x[1] = f2q(b.range(95, 64));
    ap_int<64> x01 = (ap_int<64>)x[0] * x[1];
    x[2] = (ap_int<32>)(x01 >> 20);
    bool band[3];
    band[0] = lon >= -120 * D && lon <= -41 * D;
    band[1] = lon >= -40 * D && lon <= 19 * D;
    band[2] = lon >= 20 * D && lon <= 120 * D;

    ap_uint<8> mask = 0;
MODELS:
    for (int k = 0; k < 6; k++) {
        ap_int<64> acc = C[k];
    TERMS:
        for (int j = 0; j < 3; j++) acc += (ap_int<64>)x[j] * ap_int<32>(B[k][j]);
        mask[k] = band[k % 3] && (acc > 0);
    }
    warn_out.write(mask);
}
