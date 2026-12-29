// Centre-of-gravity star centroiding in Vitis HLS, structured as Panousopoulos describes it (JRTIP 21:16, 2024,
// and his NTUA thesis, 2022): an input function and an output function in DATAFLOW with five 2-slot FIFOs between
// them, all loops pipelined, and one divider shared because both divisions sit in one loop.
// The authors did not publish their code; this is written from that description.
// Difference: the ports are FIFO ports instead of AXI4-Stream, so Vitis adds no extra port registers.
#include "cg.h"

static void input_stage(hls::stream<ap_uint<16> > &pix, hls::stream<ap_uint<20> > &num_x, hls::stream<ap_uint<20> > &num_y,
                        hls::stream<ap_uint<17> > &den, hls::stream<ap_uint<10> > &x0, hls::stream<ap_uint<10> > &y0) {
    const ap_uint<3> n = pix.read();
    x0.write(pix.read());
    y0.write(pix.read());
    const ap_uint<5> total = n * n;
    ap_uint<20> sx = 0, sy = 0;
    ap_uint<17> s = 0;
    ap_uint<3> dx = 0, dy = 0;
PIXELS:
    for (ap_uint<5> i = 0; i < total; i++) {
#pragma HLS PIPELINE II=1
#pragma HLS LOOP_TRIPCOUNT min=9 max=25
        const ap_uint<12> p = pix.read();
        sx += p * dx;
        sy += p * dy;
        s += p;
        if (dx == n - 1) { dx = 0; dy++; } else dx++;
    }
    num_x.write(sx);
    num_y.write(sy);
    den.write(s);
}

static void output_stage(hls::stream<ap_uint<20> > &num_x, hls::stream<ap_uint<20> > &num_y, hls::stream<ap_uint<17> > &den,
                         hls::stream<ap_uint<10> > &x0, hls::stream<ap_uint<10> > &y0, hls::stream<ap_uint<14> > &cent) {
    const ap_uint<17> s = den.read();
AXES:
    for (int a = 0; a < 2; a++) {
#pragma HLS PIPELINE
        const ap_uint<24> num = (a == 0 ? num_x.read() : num_y.read(), ap_uint<4>(0));
        const ap_uint<10> base = a == 0 ? x0.read() : y0.read();
        const ap_uint<24> q = num / s;
        cent.write(ap_uint<14>((base, ap_uint<4>(0))) + ap_uint<14>(q));
    }
}

void cg(hls::stream<ap_uint<16> > &pix, hls::stream<ap_uint<14> > &cent) {
#pragma HLS INTERFACE mode=ap_fifo port=pix
#pragma HLS INTERFACE mode=ap_fifo port=cent
#pragma HLS INTERFACE mode=ap_ctrl_hs port=return
    hls::stream<ap_uint<20> > num_x, num_y;
    hls::stream<ap_uint<17> > den;
    hls::stream<ap_uint<10> > x0, y0;
#pragma HLS STREAM variable=num_x depth=2
#pragma HLS STREAM variable=num_y depth=2
#pragma HLS STREAM variable=den depth=2
#pragma HLS STREAM variable=x0 depth=2
#pragma HLS STREAM variable=y0 depth=2
#pragma HLS DATAFLOW
    input_stage(pix, num_x, num_y, den, x0, y0);
    output_stage(num_x, num_y, den, x0, y0, cent);
}
