#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ap_int.h>
#include <hls_stream.h>
void esperta(hls::stream<ap_uint<128> > &flare_in, hls::stream<ap_uint<8> > &warn_out);

int main() {
    FILE *fi = fopen("flares.txt", "r"), *fg = fopen("golden.txt", "r");
    if (!fi || !fg) { printf("missing flares.txt / golden.txt\n"); return 2; }
    char line[64]; int n = 0, err = 0; unsigned g;
    hls::stream<ap_uint<128> > in; hls::stream<ap_uint<8> > out;
    while (fgets(line, sizeof line, fi) && fscanf(fg, "%x", &g) == 1) {
        ap_uint<128> b = 0;
        for (int w = 0; w < 4; w++) {                 // 32 hex digits, most significant first
            char part[9]; memcpy(part, line + 24 - 8 * w, 8); part[8] = 0;
            b.range(32 * w + 31, 32 * w) = (unsigned)strtoul(part, 0, 16);
        }
        in.write(b); esperta(in, out);
        unsigned m = out.read().to_uint();
        if (m != g && err++ < 10) printf("flare %d: got %02x expected %02x\n", n, m, g);
        n++;
    }
    printf("%s: %d flares, %d errors\n", err ? "FAIL" : "PASS", n, err);
    return err ? 1 : 0;
}
