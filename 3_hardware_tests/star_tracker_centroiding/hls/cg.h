#ifndef CG_H
#define CG_H
#include <ap_int.h>
#include <hls_stream.h>
void cg(hls::stream<ap_uint<16> > &pix, hls::stream<ap_uint<14> > &cent);
#endif
