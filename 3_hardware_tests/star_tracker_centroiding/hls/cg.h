#ifndef CG_H
#define CG_H
#include <ap_int.h>
#include <hls_stream.h>

typedef ap_uint<16> word_t;   // 12-bit pixels and header fields on a 16-bit stream
typedef ap_uint<32> out_t;    // [13:0] xc, [29:16] yc, 10.4 fixed point

void cg(hls::stream<word_t> &pix_in, hls::stream<out_t> &cent_out);
#endif
