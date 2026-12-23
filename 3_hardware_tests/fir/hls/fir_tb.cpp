#include <cstdio>
#include "fir.h"

int main() {
    FILE *fi = fopen("input.txt", "r"), *fg = fopen("golden.txt", "r");
    if (!fi || !fg) { printf("missing input.txt / golden.txt\n"); return 2; }
    int x, g, n = 0, err = 0;
    hls::stream<data_t> in; hls::stream<out_t> out;
    while (fscanf(fi, "%d", &x) == 1 && fscanf(fg, "%d", &g) == 1) {
        in.write(x);
        fir(in, out);
        int y = out.read().to_int();
        if (y != g && err++ < 10) printf("sample %d: got %d expected %d\n", n, y, g);
        n++;
    }
    printf("%s: %d samples, %d errors\n", err ? "FAIL" : "PASS", n, err);
    return err ? 1 : 0;
}
