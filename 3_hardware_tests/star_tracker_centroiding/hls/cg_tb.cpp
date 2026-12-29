// Checks all 2000 stars against the reference. Used by C simulation and by co-simulation.
#include <cstdio>
#include "cg.h"

int main() {
    FILE *fs = fopen("stream.txt", "r"), *fn = fopen("sizes.txt", "r"), *fg = fopen("golden.txt", "r");
    if (!fs || !fn || !fg) { printf("FAIL: test files not found\n"); return 1; }
    hls::stream<ap_uint<16> > in;
    hls::stream<ap_uint<14> > out;
    unsigned first, words, w, want;
    int n = 0, err = 0;
    while (fscanf(fn, "%4x%4x", &first, &words) == 2) {
        for (unsigned i = 0; i < words; i++) { if (fscanf(fs, "%x", &w) != 1) err++; in.write(w); }
        cg(in, out);
        for (int a = 0; a < 2; a++) if (fscanf(fg, "%x", &want) != 1 || out.read() != want) err++;
        n++;
    }
    printf("%s: %d stars, %d errors\n", err || n != 2000 ? "FAIL" : "PASS", n, err);
    return err || n != 2000;
}
