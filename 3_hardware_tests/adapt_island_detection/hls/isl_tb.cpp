#include <cstdio>
#include <cstdlib>
#include <cstring>
#include "isl.h"

static bool readhex(FILE *f, int n, int bits, long long *out) {
    char line[256];
    if (!fgets(line, sizeof line, f)) return false;
    int len = strlen(line);
    while (len && (line[len - 1] == '\n' || line[len - 1] == '\r')) line[--len] = 0;
    int digits = bits / 4;
    for (int k = 0; k < n; k++) {
        char buf[16]; memcpy(buf, line + len - (k + 1) * digits, digits); buf[digits] = 0;
        long long v = strtoll(buf, 0, 16);
        if ((v >> (bits - 1)) & 1) v -= (1LL << bits);
        out[k] = v;
    }
    return true;
}

int main() {
    FILE *fi = fopen("integrals.txt", "r"), *gi = fopen("golden_integrals.txt", "r"), *gc = fopen("golden_centroid.txt", "r");
    if (!fi || !gi || !gc) { printf("missing vector files\n"); return 2; }
    hls::stream<vec_int32_16> in, out; hls::stream<Centroid> cent;
    long long v[16]; int ev = 0, err = 0;
    while (true) {
        bool ok = true;
        for (int b = 0; b < 20; b++) {
            if (!readhex(fi, 16, 32, v)) { ok = false; break; }
            vec_int32_16 x; for (int c = 0; c < 16; c++) x[c] = (int32_t)v[c]; in << x;
        }
        if (!ok) break;
        isl(in, out, cent);
        for (int b = 0; b < 20; b++) {
            vec_int32_16 y = out.read(); readhex(gi, 16, 32, v);
            for (int c = 0; c < 16; c++) if (y[c] != (int32_t)v[c]) err++;
        }
        Centroid r = cent.read(); readhex(gc, 3, 16, v);
        if (r.position != (uint16_t)v[0] || r.signal != (uint16_t)v[1] || r.count != (int16_t)v[2]) {
            if (err < 10) printf("event %d: got pos %u sig %u n %d, expected %u %u %d\n", ev, r.position, r.signal, r.count,
                                 (unsigned)(uint16_t)v[0], (unsigned)(uint16_t)v[1], (int)(int16_t)v[2]);
            err++;
        }
        ev++;
    }
    printf("%s: %d events, %d errors\n", err ? "FAIL" : "PASS", ev, err);
    return err ? 1 : 0;
}
