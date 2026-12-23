#include <cstdio>
#include "cg.h"

int main() {
    FILE *fs = fopen("stream.txt", "r"), *fg = fopen("golden.txt", "r");
    if (!fs || !fg) { printf("missing stream.txt / golden.txt\n"); return 2; }
    hls::stream<word_t> in; hls::stream<out_t> out;
    unsigned w, g; int k = 0, err = 0;
    while (fscanf(fs, "%u", &w) == 1) {           // header + pixels of one cluster
        unsigned n = w & 7, x, y, p;
        in.write(n);
        if (fscanf(fs, "%u", &x) != 1 || fscanf(fs, "%u", &y) != 1) break;
        in.write(x); in.write(y);
        for (unsigned i = 0; i < n * n; i++) { if (fscanf(fs, "%u", &p) != 1) break; in.write(p); }
        cg(in, out);
        unsigned got = out.read().to_uint();
        if (fscanf(fg, "%u", &g) != 1) break;
        if (got != g && err++ < 10) printf("cluster %d: got %08x expected %08x\n", k, got, g);
        k++;
    }
    printf("%s: %d clusters, %d errors\n", err ? "FAIL" : "PASS", k, err);
    return err ? 1 : 0;
}
