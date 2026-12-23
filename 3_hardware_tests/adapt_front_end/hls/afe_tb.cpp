#include <cstdio>
#include <cstring>
#include <cstdlib>
#include "afe.h"

// read one hex line of n x bits-wide elements (element 0 = least significant)
static bool readhex(FILE *f, int n, int bits, long long *out) {
    char line[256];
    if (!fgets(line, sizeof line, f)) return false;
    int len = strlen(line);
    while (len && (line[len - 1] == '\n' || line[len - 1] == '\r')) line[--len] = 0;
    int digits = bits / 4;
    for (int k = 0; k < n; k++) {
        char buf[16]; int pos = len - (k + 1) * digits;
        memcpy(buf, line + pos, digits); buf[digits] = 0;
        long long v = strtoll(buf, 0, 16);
        if (bits < 64 && (v >> (bits - 1)) & 1) v -= (1LL << bits);   // sign-extend
        out[k] = v;
    }
    return true;
}

int main() {
    static vec_uint16_16 peds[2 * NUM_SAMPLES];
    int16_t bounds[8]; int32_t thr[4]; long long v[16];
    FILE *f = fopen("peds.txt", "r");
    for (int r = 0; r < 2 * NUM_SAMPLES; r++) { readhex(f, 16, 16, v); for (int c = 0; c < 16; c++) peds[r][c] = (uint16_t)v[c]; }
    fclose(f);
    f = fopen("bounds.txt", "r"); for (int i = 0; i < 8; i++) { readhex(f, 1, 16, v); bounds[i] = (int16_t)v[0]; } fclose(f);
    f = fopen("thr.txt", "r");    for (int i = 0; i < 4; i++) { readhex(f, 1, 32, v); thr[i] = (int32_t)v[0]; } fclose(f);

    FILE *fp = fopen("packets.txt", "r"), *fg = fopen("golden.txt", "r");
    hls::stream<vec_uint16_16> in; hls::stream<vec_int32_16> out;
    int ev = 0, err = 0;
    while (true) {
        vec_uint16_16 beat;
        if (!readhex(fp, 16, 16, v)) break;
        for (int c = 0; c < 16; c++) beat[c] = (uint16_t)v[c];
        in << beat;
        for (int s = 0; s < NUM_SAMPLES; s++) {
            readhex(fp, 16, 16, v); for (int c = 0; c < 16; c++) beat[c] = (uint16_t)v[c]; in << beat;
        }
        afe(in, peds, bounds, thr, out);
        for (int i = 0; i < 4; i++) {
            vec_int32_16 r = out.read(); readhex(fg, 16, 32, v);
            for (int c = 0; c < 16; c++)
                if (r[c] != (int32_t)v[c] && err++ < 10)
                    printf("event %d integral %d ch %d: got %d expected %d\n", ev, i, c, (int)r[c], (int)v[c]);
        }
        ev++;
    }
    printf("%s: %d events, %d errors\n", err ? "FAIL" : "PASS", ev, err);
    return err ? 1 : 0;
}
