// ESPERTA solar-storm warning in Vitis HLS. Antunes et al. 2026 (arXiv 2603.14091) did not publish their code,
// so this is written from the published equations and from what the paper states: six models with 24 parameters,
// inputs and result in registers with start/done control, and a plain translation without performance directives.
// Difference: the paper computes in fp32. Here the inputs are fp32 but the sums are fixed point, as in the HDL
// version, because the floating-point cores are encrypted and cannot be fault-injected.
#include "esperta.h"
#include "esperta_coef.h"

// fp32 -> fixed point with 18 fraction bits, truncated toward zero, limited to +-64
static ap_int<25> to_fixed(ap_uint<32> f) {
    ap_uint<8> e = f.range(30, 23);
    ap_uint<24> m = f.range(22, 0);
    m[23] = 1;
    ap_uint<24> mag;
    if (e > 132) mag = 0xffffff;
    else if (e < 109) mag = 0;
    else mag = m >> (int)(132 - e);
    ap_int<25> v = mag;
    if (f[31]) v = -v;
    return v;
}

void esperta(ap_uint<32> longitude, ap_uint<32> sxr, ap_uint<32> radio, ap_uint<6> *warn) {
#pragma HLS INTERFACE mode=ap_ctrl_hs port=return
#pragma HLS INTERFACE mode=ap_none port=longitude
#pragma HLS INTERFACE mode=ap_none port=sxr
#pragma HLS INTERFACE mode=ap_none port=radio
#pragma HLS INTERFACE mode=ap_vld port=warn
    // positive floats sort like integers, so the longitude bands need no conversion
    const bool east = longitude[31];
    const ap_uint<31> deg = longitude.range(30, 0);
    bool band[3];
    band[0] = east && deg >= 0x42240000 && deg <= 0x42f00000;            // -120 .. -41
    band[1] = east ? deg <= 0x42200000 : deg <= 0x41980000;              //  -40 ..  19
    band[2] = !east && deg >= 0x41a00000 && deg <= 0x42f00000;           //   20 .. 120

    ap_int<25> x[3];
    x[0] = to_fixed(sxr);
    x[1] = to_fixed(radio);
    ap_int<50> x01 = x[0] * x[1];
    x[2] = x01 >> 18;

    ap_uint<6> mask = 0;
MODELS:
    for (int k = 0; k < 6; k++) {
        ap_int<48> eta = C[k];
    TERMS:
        for (int j = 0; j < 3; j++) eta += x[j] * B[k][j];
        mask[k] = band[k % 3] && eta > 0;
    }
    *warn = mask;
}
