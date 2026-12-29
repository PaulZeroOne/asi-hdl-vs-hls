// Checks all 3000 flares against the reference. Used by C simulation and by co-simulation.
#include <cstdio>
#include "esperta.h"

int main() {
    FILE *f = fopen("flares.txt", "r"), *g = fopen("golden.txt", "r");
    if (!f || !g) { printf("FAIL: test files not found\n"); return 1; }
    unsigned radio, sxr, lon, want;
    int n = 0, err = 0;
    while (fscanf(f, "%8x%8x%8x", &radio, &sxr, &lon) == 3 && fscanf(g, "%x", &want) == 1) {
        ap_uint<6> warn = 0;
        esperta(lon, sxr, radio, &warn);
        if (warn != want) err++;
        n++;
    }
    printf("%s: %d flares, %d errors\n", err || n != 3000 ? "FAIL" : "PASS", n, err);
    return err || n != 3000;
}
