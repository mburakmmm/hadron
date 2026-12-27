/* Ordinary programs, open for tuning (P6.R16c): kernel declarations, inputs and case table,
 * included by runtime_suite_driver.c. The inputs are those of field/cases.h. */
DECL(gauss) DECL(spheres) DECL(centers) DECL(adaptive) DECL(heat) DECL(sha1)
DECL(crcslice) DECL(xtea) DECL(rabin) DECL(base64) DECL(words) DECL(varint)
DECL(nesting) DECL(numfmt) DECL(regvm) DECL(comments) DECL(elevator) DECL(heap)
DECL(islands) DECL(bintree) DECL(table) DECL(listsort) DECL(flood) DECL(recent)
DECL(lcs) DECL(knapsack) DECL(floyd) DECL(align) DECL(sieve) DECL(twoorders)
DECL(quick) DECL(recurse) DECL(fractions) DECL(adpcm) DECL(runlen) DECL(dither)
DECL(gfmul) DECL(equalize) DECL(decimal) DECL(mulwide) DECL(powmod)

#define N 4096
#define BBYTES (1u << 20)
#define TEXT (64 * 1024)
#define PIC 128

/* One object, so that no compiler chooses the distances between inputs and outputs. */
static struct {
    uint64_t u64[N];
    double f64[N];
    uint8_t text[TEXT], names[TEXT], grey[PIC * PIC], rgb[PIC * PIC * 3];
    char ips[TEXT], csv[TEXT], ini[TEXT], nums[TEXT];
    uint8_t buf_h[BBYTES];
    uint8_t buf_r[BBYTES];
} hb_mem __attribute__((aligned(64)));
#define BUF_H hb_mem.buf_h
#define BUF_R hb_mem.buf_r
#define HB_SUITE_BUFFERS 1

enum { B_ZERO };
static void reset_b(uint8_t *b, int kind) { (void)kind; memset(b, 0, BBYTES); }

static char *name_(char *p, uint64_t r) { for (int k = 2 + (int)(r % 5); k >= 0; k--, r >>= 5) *p++ = "etaoinshrdlucmfw"[r >> 5 & r >> 8 & 15]; return p; }

static void init_inputs(void) {
    char *p;
    for (int i = 0; i < N; i++) hb_mem.u64[i] = splitmix();
    for (int i = 0; i < N; i++) hb_mem.f64[i] = (double)(splitmix() >> 44) * 0x1p-20 * 80.0;
    for (p = (char *)hb_mem.names; p < (char *)hb_mem.names + TEXT - 16; *p++ = ' ') p = name_(p, splitmix());
    for (p = (char *)hb_mem.text; p < (char *)hb_mem.text + TEXT - 32;) {
        const uint64_t r = splitmix();
        p = name_(p, r);
        p += sprintf(p, "%s", r >> 60 == 0 ? " & " : r >> 60 == 1 ? "=10%, " : r >> 60 == 2 ? ".\n" : " ");
    }
    for (p = hb_mem.ips; p < hb_mem.ips + TEXT - 40;) {
        const uint64_t r = splitmix();
        p += sprintf(p, "%u.%u.%u.%u%s\n", (unsigned)(r & 255), (unsigned)(r >> 8 & 255), (unsigned)(r >> 16 & (r >> 60 == 0 ? 511 : 255)), (unsigned)(r >> 32 & 255), r >> 58 == 7 ? ".9" : r >> 58 == 9 ? "x" : "");
    }
    for (p = hb_mem.csv; p < hb_mem.csv + TEXT - 96;) {
        const uint64_t r = splitmix();
        for (int k = 0; k < 4; k++) {
            const int quoted = (r >> k & 9) == 9;
            if (quoted) *p++ = '"';
            p = name_(p, splitmix());
            if (quoted) { p += sprintf(p, r >> 9 & 1 ? ", \"\"" : "\n"); p = name_(p, splitmix()); *p++ = '"'; }
            *p++ = k == 3 ? '\n' : ',';
        }
    }
    for (p = hb_mem.ini; p < hb_mem.ini + TEXT - 96; *p++ = '\n') {
        const uint64_t r = splitmix();
        if (r >> 60 == 0) { *p++ = '['; p = name_(p, splitmix()); *p++ = ']'; continue; }
        if (r >> 60 == 1) { *p++ = '#'; p = name_(p, splitmix()); continue; }
        if (r >> 60 == 2) continue;
        p = name_(p, splitmix());
        p += sprintf(p, r >> 59 & 1 ? " = " : "=");
        for (int k = (int)(r >> 50 & 3); k >= 0; k--) { p = name_(p, splitmix()); *p++ = ' '; }
    }
    for (p = hb_mem.nums; p < hb_mem.nums + TEXT - 48;) {
        const uint64_t r = splitmix();
        p += sprintf(p, "%s%u", r & 1 ? "-" : "", (unsigned)(r >> 8 & 0xfff));
        if (r & 6) p += sprintf(p, ".%0*u", (int)(1 + (r >> 20 & 3)), (unsigned)(r >> 24) % 10);
        if ((r >> 3 & 3) == 0) p += sprintf(p, "e%s%u", r >> 5 & 1 ? "-" : "", (unsigned)(r >> 40 & 15));
        *p++ = ' ';
    }
    for (int y = 0; y < PIC; y++)
        for (int x = 0; x < PIC; x++) {
            const uint64_t r = splitmix();
            hb_mem.grey[y * PIC + x] = (uint8_t)(60 + ((x / 9 + y / 13) & 3) * 40 + x / 4 + (int)(r & 15));
            for (int c = 0; c < 3; c++) hb_mem.rgb[(y * PIC + x) * 3 + c] = (uint8_t)(30 + x + y / (c + 1) / 2 + (int)(r >> (8 + 8 * c) & 31));
        }
}

static int suite_cases(const Case **out) {
    static const Case cases[] = {
        C(gauss, "fp", hb_mem.f64, B_ZERO, 48, 48*49*8),
        C(spheres, "fp", hb_mem.f64, B_ZERO, 1024, 8192),
        C(centers, "fp", hb_mem.f64, B_ZERO, 2048, 320),
        C(adaptive, "fp", hb_mem.f64, B_ZERO, 256, 4096),
        C(heat, "fp", hb_mem.f64, B_ZERO, 64, 64*64*8),
        C(sha1, "hash", hb_mem.u64, B_ZERO, 64, 20),
        C(crcslice, "hash", hb_mem.text, B_ZERO, 32768, 4096),
        C(xtea, "hash", hb_mem.u64, B_ZERO, 1024, 8192),
        C(rabin, "hash", hb_mem.names, B_ZERO, 8192, 8192),
        C(base64, "parse", hb_mem.names, B_ZERO, 12288, 32768),
        C(words, "parse", hb_mem.text, B_ZERO, 32768, 32),
        C(varint, "parse", hb_mem.u64, B_ZERO, 4096, 32768),
        C(nesting, "parse", hb_mem.u64, B_ZERO, 32768, 32768),
        C(numfmt, "parse", hb_mem.u64, B_ZERO, 2048, 32768),
        C(regvm, "dispatch", hb_mem.u64, B_ZERO, 20000, 1024),
        C(comments, "dispatch", hb_mem.names, B_ZERO, 32768, 32768),
        C(elevator, "dispatch", hb_mem.u64, B_ZERO, 8192, 2048),
        C(heap, "struct", hb_mem.u64, B_ZERO, 2048, 16384),
        C(islands, "struct", hb_mem.u64, B_ZERO, 4096, 32768),
        C(bintree, "struct", hb_mem.u64, B_ZERO, 2048, 49152),
        C(table, "struct", hb_mem.u64, B_ZERO, 6000, 65536),
        C(listsort, "struct", hb_mem.u64, B_ZERO, 2048, 32768),
        C(flood, "struct", hb_mem.u64, B_ZERO, 64, 32768),
        C(recent, "struct", hb_mem.u64, B_ZERO, 8192, 1024),
        C(lcs, "table", hb_mem.names, B_ZERO, 256, 512),
        C(knapsack, "table", hb_mem.u64, B_ZERO, 100, 4096),
        C(floyd, "table", hb_mem.u64, B_ZERO, 64, 16384),
        C(align, "table", hb_mem.names, B_ZERO, 256, 2048),
        C(sieve, "table", hb_mem.u64, B_ZERO, 32768, 32768),
        C(twoorders, "call", hb_mem.u64, B_ZERO, 1024, 16384),
        C(quick, "call", hb_mem.u64, B_ZERO, 4096, 32768),
        C(recurse, "call", hb_mem.u64, B_ZERO, 8, 8192),
        C(fractions, "call", hb_mem.u64, B_ZERO, 2048, 2048),
        C(adpcm, "narrow", hb_mem.u64, B_ZERO, 8192, 4096),
        C(runlen, "narrow", hb_mem.text, B_ZERO, 16384, 65536),
        C(dither, "narrow", hb_mem.grey, B_ZERO, 128, 2048),
        C(gfmul, "narrow", hb_mem.u64, B_ZERO, 16384, 16384),
        C(equalize, "narrow", hb_mem.grey, B_ZERO, 16384, 16384),
        C(decimal, "multiword", hb_mem.u64, B_ZERO, 64, 64),
        C(mulwide, "multiword", hb_mem.u64, B_ZERO, 1000, 4096),
        C(powmod, "multiword", hb_mem.u64, B_ZERO, 16, 16),
    };
    *out = cases;
    return (int)(sizeof cases / sizeof cases[0]);
}
