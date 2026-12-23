#include <cstdio>
#include <cstdlib>
#include <ap_int.h>
#include <hls_stream.h>
void cloudtail(hls::stream<ap_uint<24> > &feat_in, hls::stream<ap_uint<64> > &dec_out);
int main() {
    FILE *fi = fopen("features.txt", "r"), *fg = fopen("golden.txt", "r");
    if (!fi || !fg) { printf("missing features.txt / golden.txt\n"); return 2; }
    hls::stream<ap_uint<24> > in; hls::stream<ap_uint<64> > out;
    unsigned v; unsigned long long g; int n = 0, err = 0, cloudy = 0;
    while (fscanf(fg, "%llx", &g) == 1) {
        for (int p = 0; p < 64; p++) { if (fscanf(fi, "%x", &v) != 1) return 2; in.write(v); }
        cloudtail(in, out);
        unsigned long long r = out.read().to_uint64();
        if (r != g && err++ < 10) printf("tile %d: got %016llx expected %016llx\n", n, r, g);
        cloudy += (int)(r >> 32) > (int)r;
        n++;
    }
    printf("%s: %d tiles (%d cloudy), %d errors\n", err ? "FAIL" : "PASS", n, cloudy, err);
    return err ? 1 : 0;
}
