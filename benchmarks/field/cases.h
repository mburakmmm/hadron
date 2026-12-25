/* Field programs for tuning (P6.M1): kernel declarations, inputs and case table, included by
 * runtime_suite_driver.c. */
DECL(cholesky) DECL(tridiag) DECL(quatrot) DECL(siphash) DECL(murmur) DECL(chunker)
DECL(hexcode) DECL(urlcode) DECL(inifile) DECL(shapes) DECL(globs) DECL(turing)
DECL(trie) DECL(skiplist) DECL(fenwick) DECL(bigfib) DECL(montpow) DECL(field255)
DECL(queens) DECL(permutations) DECL(subsetsum) DECL(rgb565) DECL(sobel) DECL(median3)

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
        C(cholesky, "fp", hb_mem.f64, B_ZERO, 64, 64*64*8),
        C(tridiag, "fp", hb_mem.f64, B_ZERO, 4096, 4096*8*2),
        C(quatrot, "fp", hb_mem.f64, B_ZERO, 4096, 4096*3),
        C(siphash, "hash", hb_mem.u64, B_ZERO, 4096, 4096),
        C(murmur, "hash", hb_mem.u64, B_ZERO, 8192, 1024),
        C(chunker, "hash", hb_mem.u64, B_ZERO, 32768, 4096),
        C(hexcode, "parse", hb_mem.u64, B_ZERO, 16384, 65536),
        C(urlcode, "parse", hb_mem.text, B_ZERO, 32768, 131072),
        C(inifile, "parse", hb_mem.ini, B_ZERO, TEXT, TEXT),
        C(shapes, "dispatch", hb_mem.f64, B_ZERO, 4096, 2048),
        C(globs, "dispatch", hb_mem.names, B_ZERO, 16384, 16),
        C(turing, "dispatch", hb_mem.u64, B_ZERO, 60000, 16384),
        C(trie, "struct", hb_mem.names, B_ZERO, 8192, 65536),
        C(skiplist, "struct", hb_mem.u64, B_ZERO, 2048, 2048*64),
        C(fenwick, "struct", hb_mem.u64, B_ZERO, 4096, 4097*8),
        C(bigfib, "multiword", hb_mem.u64, B_ZERO, 2000, 4096),
        C(montpow, "multiword", hb_mem.u64, B_ZERO, 256, 2048),
        C(field255, "multiword", hb_mem.u64, B_ZERO, 4096, 32),
        C(queens, "call", hb_mem.u64, B_ZERO, 7, 16),
        C(permutations, "call", hb_mem.u64, B_ZERO, 7, 16),
        C(subsetsum, "call", hb_mem.u64, B_ZERO, 20, 16),
        C(rgb565, "narrow", hb_mem.rgb, B_ZERO, 16384, 16384*5),
        C(sobel, "narrow", hb_mem.grey, B_ZERO, 128, 128*128),
        C(median3, "narrow", hb_mem.grey, B_ZERO, 16384, 32768),
    };
    *out = cases;
    return (int)(sizeof cases / sizeof cases[0]);
}
