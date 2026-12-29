// Checks all 100 events against the reference. Used by C simulation and by co-simulation.
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include "afe.h"

// one hex line of n elements; element 0 is at the end of the line
static bool readhex(FILE *f, int n, int digits, unsigned long *out) {
    char line[256];
    if (!f || !fgets(line, sizeof line, f)) return false;
    int len = strcspn(line, "\r\n");
    for (int k = 0; k < n; k++) {
        char buf[16] = {0};
        memcpy(buf, line + len - (k + 1) * digits, digits);
        out[k] = strtoul(buf, 0, 16);
    }
    return true;
}

int main() {
    static vec_uint16_16 peds[2 * NUM_SAMPLES];
    int16_t bounds[2 * NUM_INTEGRALS];
    int32_t thr[NUM_INTEGRALS];
    unsigned long v[16];
    FILE *f = fopen("peds.txt", "r");
    for (int r = 0; r < 2 * NUM_SAMPLES; r++) { readhex(f, 16, 4, v); for (int c = 0; c < 16; c++) peds[r][c] = v[c]; }
    fclose(f);
    f = fopen("bounds.txt", "r"); for (int i = 0; i < 8; i++) { readhex(f, 1, 4, v); bounds[i] = (int16_t)v[0]; } fclose(f);
    f = fopen("thr.txt", "r"); for (int i = 0; i < 4; i++) { readhex(f, 1, 8, v); thr[i] = (int32_t)v[0]; } fclose(f);
    FILE *fe = fopen("events.txt", "r"), *fs = fopen("samples.txt", "r"), *fg = fopen("golden.txt", "r");
    hls::stream<vec_uint16_16> in;
    hls::stream<vec_int32_16> out;
    int ev = 0, err = 0;
    while (readhex(fe, 1, 8, v)) {
        const uint8_t bank = v[0] >> 24, ssn = (v[0] >> 16) & 0xff;
        const int16_t base = v[0] & 0xffff;
        for (int s = 0; s < NUM_SAMPLES; s++) {
            vec_uint16_16 x;
            readhex(fs, 16, 4, v);
            for (int c = 0; c < 16; c++) x[c] = v[c];
            in << x;
        }
        afe(in, bank, ssn, base, peds, bounds, thr, out);
        for (int i = 0; i < NUM_INTEGRALS; i++) {
            vec_int32_16 r = out.read();
            readhex(fg, 16, 8, v);
            for (int c = 0; c < 16; c++) if (r[c] != (int32_t)v[c]) err++;
        }
        ev++;
    }
    printf("%s: %d events, %d errors\n", err || ev != 100 ? "FAIL" : "PASS", ev, err);
    return err || ev != 100;
}
