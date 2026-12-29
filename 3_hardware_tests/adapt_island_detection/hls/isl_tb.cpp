// C test of the published kernel stage against the same vectors as the HDL version.
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include "isl.h"

// one line of hex -> n words, least significant word at the end of the line
static bool readhex(FILE *f, int n, int digits, unsigned *out) {
    char line[256];
    if (!fgets(line, sizeof line, f)) return false;
    int len = strcspn(line, "\r\n");
    if (len < n * digits) return false;
    for (int k = 0; k < n; k++) {
        char w[9] = {0};
        memcpy(w, line + len - (k + 1) * digits, digits);
        out[k] = (unsigned)strtoul(w, 0, 16);
    }
    return true;
}

int main() {
    FILE *fb = fopen("beats.txt", "r"), *fc = fopen("centroids.txt", "r");
    if (!fb || !fc) { printf("missing vector files\n"); return 2; }
    hls::stream<vec_int32_16> in, out;
    hls::stream<Centroid> cent;
    unsigned b[20][16], c[3];
    int events = 0, errors = 0;
    while (readhex(fc, 3, 4, c)) {
        for (int i = 0; i < 20; i++) {
            if (!readhex(fb, 16, 8, b[i])) return 2;
            vec_int32_16 x;
            for (int k = 0; k < 16; k++) x[k] = (int32_t)b[i][k];
            in << x;
        }
        isl(in, out, cent);
        for (int i = 0; i < 20; i++) {
            vec_int32_16 y = out.read();
            for (int k = 0; k < 16; k++) errors += (y[k] != (int32_t)b[i][k]);
        }
        Centroid r = cent.read();
        errors += (r.position != c[0]) + (r.signal != c[1]) + ((uint16_t)r.count != c[2]);
        events++;
    }
    printf("%s: %d events, %d errors\n", errors || !events ? "FAIL" : "PASS", events, errors);
    return errors || !events;
}
