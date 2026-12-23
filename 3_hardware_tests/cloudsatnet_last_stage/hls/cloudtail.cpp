// Last stage of CloudSatNet (published 4-bit EXSI model, QONNX model zoo) in Vitis HLS.
// conv 6->8, conv 8->6, conv 6->6 + max-pool 4, dense 24->512, dense 512->2.
// In: 64 beats of 6 x 4-bit activations (8x8, row-major). Out: {logit1, logit0} in Q8.24,
// cloudy if logit1 > logit0. Same arithmetic and parallelism (24 multiplies/cycle) as the RTL.
#include <ap_int.h>
#include <hls_stream.h>
#include "cloudtail_rom.h"

static ap_uint<4> quant(ap_int<14> a, int o) {
#pragma HLS INLINE
    ap_uint<4> q = 0;
    for (int k = 0; k < 15; k++) q += (a >= TH[o][k]);     // BatchNorm + ReLU + 4-bit quantiser
    return q;
}

void cloudtail(hls::stream<ap_uint<24> > &feat_in, hls::stream<ap_uint<64> > &dec_out) {
#pragma HLS INTERFACE mode=axis port=feat_in
#pragma HLS INTERFACE mode=axis port=dec_out
#pragma HLS INTERFACE mode=ap_ctrl_none port=return
#pragma HLS ARRAY_RESHAPE variable=CW type=complete dim=3
#pragma HLS ARRAY_RESHAPE variable=CW type=complete dim=4
#pragma HLS ARRAY_RESHAPE variable=TH type=complete dim=2
#pragma HLS ARRAY_RESHAPE variable=W1 type=complete dim=2
#pragma HLS ARRAY_RESHAPE variable=W2 type=complete dim=2
    ap_uint<32> fm[2][8][8];
#pragma HLS ARRAY_PARTITION variable=fm type=complete dim=1
#pragma HLS ARRAY_PARTITION variable=fm type=complete dim=2
    ap_int<14> pool[24];
#pragma HLS ARRAY_PARTITION variable=pool type=complete
    ap_uint<4> d[24];
#pragma HLS ARRAY_PARTITION variable=d type=complete

LOAD:
    for (int p = 0; p < 64; p++) {
#pragma HLS PIPELINE II=1
        fm[0][p / 8][p % 8] = feat_in.read();
    }

    const int NO[3] = {8, 6, 6}, BASE[3] = {0, 8, 14};
LAYER:
    for (int l = 0; l < 3; l++) {
        ap_uint<32> word = 0;
        ap_int<14> acc = 0;
    PIXEL:
        for (int p = 0; p < 64; p++) {
        OUTCH:
            for (int o = 0; o < NO[l]; o++) {
#pragma HLS LOOP_TRIPCOUNT min=6 max=8
            KCOL:
                for (int c = 0; c < 3; c++) {
#pragma HLS PIPELINE II=1
                    int y = p / 8, x = p % 8, xx = x + c - 1;
                    ap_int<14> s = 0;
                    for (int r = 0; r < 3; r++) {
                        int yy = y + r - 1;
                        bool in = yy >= 0 && yy < 8 && xx >= 0 && xx < 8;
                        ap_uint<32> w = in ? fm[l & 1][yy & 7][xx & 7] : ap_uint<32>(0);
                        for (int i = 0; i < 8; i++)
                            s += ap_uint<4>(w.range(4 * i + 3, 4 * i)) * CW[BASE[l] + o][c][r][i];
                    }
                    ap_int<14> a = (c == 0) ? s : ap_int<14>(acc + s);
                    acc = a;
                    if (c == 2) {
                        if (l < 2) {
                            word.range(4 * o + 3, 4 * o) = quant(a, BASE[l] + o);
                            if (o == NO[l] - 1) { fm[1 - (l & 1)][y][x] = word; word = 0; }
                        } else {
                            int q = o * 4 + (y / 4) * 2 + x / 4;
                            bool first = (y % 4 == 0) && (x % 4 == 0);
                            if (first || a > pool[q]) pool[q] = a;
                        }
                    }
                }
            }
        }
    }

POOLQ:
    for (int q = 0; q < 24; q++) {
#pragma HLS PIPELINE II=1
        d[q] = quant(pool[q], 14 + q / 4);
    }

    ap_int<27> a0 = 0, a1 = 0;
DENSE:
    for (int n = 0; n < 512; n++) {
#pragma HLS PIPELINE II=1
        ap_int<18> s = 0;
        for (int j = 0; j < 24; j++) s += d[j] * W1[n][j];
        ap_uint<17> r = (s < 0) ? ap_uint<17>(0) : ap_uint<17>(s);
        ap_uint<34> m = ap_uint<34>(r * M1[n]) + (1 << 18);
        ap_uint<15> v = m >> 19;
        ap_uint<8> h = (v > 255) ? ap_uint<8>(255) : ap_uint<8>(v);
        a0 += h * W2[n][0];
        a1 += h * W2[n][1];
    }
    ap_int<44> l0 = ap_int<44>(a0 * K2[0]) + B2[0], l1 = ap_int<44>(a1 * K2[1]) + B2[1];
    ap_uint<64> out;
    out.range(31, 0) = ap_int<32>(l0 >> 6);
    out.range(63, 32) = ap_int<32>(l1 >> 6);
    dec_out.write(out);
}
