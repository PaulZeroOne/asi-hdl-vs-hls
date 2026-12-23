// Centre-of-gravity centroiding, one cluster per call (Vitis HLS).
// Word lengths as in Panousopoulos et al. 2024: S 17 bit, Sx/Sy 20 bit,
// quotient with 4 fractional bits, 14-bit (10.4) output coordinates.
#include "cg.h"

void cg(hls::stream<word_t> &pix_in, hls::stream<out_t> &cent_out) {
#pragma HLS INTERFACE mode=axis port=pix_in
#pragma HLS INTERFACE mode=axis port=cent_out
#pragma HLS INTERFACE mode=ap_ctrl_none port=return

    ap_uint<3>  n = pix_in.read().range(2, 0);
    ap_uint<10> x = pix_in.read().range(9, 0);
    ap_uint<10> y = pix_in.read().range(9, 0);

    ap_uint<17> s = 0;
    ap_uint<20> sx = 0, sy = 0;
    ap_uint<3>  dx = 0, dy = 0;
    ap_uint<6>  cnt = n * n;

ACC:
    for (ap_uint<6> i = 0; i < cnt; i++) {
#pragma HLS PIPELINE II=1
#pragma HLS LOOP_TRIPCOUNT min=9 max=25
        ap_uint<12> p = pix_in.read().range(11, 0);
        s  += p;
        sx += p * dx;
        sy += p * dy;
        if (dx == n - 1) { dx = 0; dy++; } else { dx++; }
    }

    ap_uint<7> qx = 0, qy = 0;
    if (s != 0) {
        qx = (ap_uint<24>(sx) << 4) / s;
        qy = (ap_uint<24>(sy) << 4) / s;
    }
    ap_uint<14> xc = (ap_uint<14>(x) << 4) + qx;
    ap_uint<14> yc = (ap_uint<14>(y) << 4) + qy;

    out_t o = 0;
    o.range(13, 0)  = xc;
    o.range(29, 16) = yc;
    cent_out.write(o);
}
