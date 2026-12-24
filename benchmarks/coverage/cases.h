/* M05P/P6.0d coverage suite: kernel declarations, inputs and case table, included by
 * runtime_suite_driver.c. */
DECL(ovfsum) DECL(trapmath) DECL(satmix) DECL(quant) DECL(mixedfp)
DECL(vmix) DECL(vdot) DECL(vhash) DECL(acount) DECL(casupd) DECL(copyrec) DECL(slide)
DECL(press) DECL(aliasp) DECL(json) DECL(vm) DECL(lz) DECL(nn)

#define N 4096
#define BBYTES (1u << 20)
#define DOC (64 * 1024)

/* One object, so that no compiler chooses the distances between inputs and outputs. */
static struct {
    uint64_t u64[2 * N];
    double f64[2 * N];
    float f32[2 * N];
    uint8_t json[DOC];
    uint8_t text[DOC];
    uint64_t prog[64];
    uint8_t buf_h[BBYTES];
    uint8_t buf_r[BBYTES];
} hb_mem __attribute__((aligned(64)));
#define BUF_H hb_mem.buf_h
#define BUF_R hb_mem.buf_r
#define HB_SUITE_BUFFERS 1

enum { B_ZERO };
static void reset_b(uint8_t *b, int kind) { (void)kind; memset(b, 0, BBYTES); }

static const char *const words[] = { "id", "name", "value", "items", "point", "status", "width", "active",
    "the ", "of ", "register ", "compiler ", "block ", "value ", "and ", "loop ", "memory ", "with ", "result ", "is " };

/* Appends one random JSON value that ends before `end` when `budget` allows it. */
static char *json_value(char *p, char *end, int depth) {
    const uint64_t r = splitmix();
    const int kind = depth == 0 ? 1 : (int)(r % (depth < 6 ? 8 : 5)), many = depth == 0 ? 1 << 20 : 1 + (int)(r >> 8 & 7);
    if (kind == 1 || kind >= 5) {
        const int object = kind & 1;
        *p++ = object ? '{' : '[';
        for (int i = 0; i < many && end - p > 512; i++) {
            if (i) *p++ = ',';
            if (object) p += sprintf(p, "\"%s%d\": ", words[splitmix() % 8], i);
            p = json_value(p, end, depth + 1);
        }
        *p++ = object ? '}' : ']';
    } else if (kind == 0) p += sprintf(p, "%u", (unsigned)(r >> 32) >> (r >> 16 & 31));
    else if (kind == 2) p += sprintf(p, "%s", r & 256 ? "true" : r & 512 ? "false" : "null");
    else {
        *p++ = '"';
        for (int i = 0; i < (int)(r >> 12 & 3) + 1; i++) p += sprintf(p, "%s%s", words[8 + splitmix() % 12], splitmix() % 9 ? "" : "\\\"");
        *p++ = '"';
    }
    return p;
}

#define OP(op, d, s, t, imm) ((uint64_t)(op) | (uint64_t)(d) << 8 | (uint64_t)(s) << 16 | (uint64_t)(t) << 24 | (uint64_t)(uint32_t)(imm) << 32)

static void init_inputs(void) {
    for (int i = 0; i < 2 * N; i++) hb_mem.u64[i] = splitmix();
    for (int i = 0; i < 2 * N; i++) {
        hb_mem.f64[i] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * 4.0 - 2.0; /* [-2, 2) */
        hb_mem.f32[i] = (float)((double)(splitmix() >> 40) * 0x1p-24 * 8.0 - 4.0); /* [-4, 4) */
        if (i % 97 == 0) hb_mem.f64[i] *= 1e9; /* some conversions saturate */
    }
    char *p = json_value((char *)hb_mem.json, (char *)hb_mem.json + DOC, 0);
    memset(p, ' ', (size_t)((char *)hb_mem.json + DOC - p));
    for (size_t i = 0; i < DOC;) {
        const char *w = words[8 + splitmix() % 12];
        while (*w && i < DOC) hb_mem.text[i++] = (uint8_t)*w++;
        if (splitmix() % 5 == 0 && i < DOC) hb_mem.text[i++] = (uint8_t)('0' + splitmix() % 10);
    }
    /* Primes below N by sieve: r1 = i, r2 = N, r3 = count, r4 = 1, r5 = flag, r6 = multiple. */
    const uint64_t prog[] = {
        OP(1, 1, 0, 0, 2), OP(1, 2, 0, 0, N), OP(1, 4, 0, 0, 1),
        /* 3: */ OP(6, 5, 1, 0, 0), OP(8, 0, 5, 0, 11), OP(2, 3, 3, 4, 0), OP(2, 6, 1, 1, 0), OP(10, 0, 0, 0, 10),
        /* 8: */ OP(7, 0, 6, 4, 0), OP(2, 6, 6, 1, 0),
        /* 10: */ OP(9, 0, 6, 2, 8),
        /* 11: */ OP(2, 1, 1, 4, 0), OP(9, 0, 1, 2, 3), OP(0, 3, 0, 0, 0),
    };
    memcpy(hb_mem.prog, prog, sizeof prog);
}

static int suite_cases(const Case **out) {
    static const Case cases[] = {
        C(ovfsum, "checked", hb_mem.u64, B_ZERO, N, 0),
        C(trapmath, "checked", hb_mem.u64, B_ZERO, N, 0),
        C(satmix, "checked", hb_mem.u64, B_ZERO, N, N * 4),
        C(quant, "convert", hb_mem.f64, B_ZERO, N, N * 4),
        C(mixedfp, "convert", hb_mem.f32, B_ZERO, N, N * 4),
        C(vmix, "simd", hb_mem.u64, B_ZERO, N, N * 4),
        C(vdot, "simd", hb_mem.f32, B_ZERO, N, 0),
        C(vhash, "simd", hb_mem.u64, B_ZERO, N, 0),
        C(acount, "atomic", hb_mem.u64, B_ZERO, N, 256 * 8),
        C(casupd, "atomic", hb_mem.u64, B_ZERO, N, 65 * 8),
        C(copyrec, "memop", hb_mem.u64, B_ZERO, N, N * 64),
        C(slide, "memop", hb_mem.u64, B_ZERO, N, 2048),
        C(press, "pressure", hb_mem.u64, B_ZERO, N, 0),
        C(aliasp, "pressure", hb_mem.u64, B_ZERO, N, (N + 16) * 8),
        C(json, "app", hb_mem.json, B_ZERO, DOC, 64),
        C(vm, "app", hb_mem.prog, B_ZERO, N, (N + 16) * 8),
        C(lz, "app", hb_mem.text, B_ZERO, DOC, 16384 + DOC),
        C(nn, "app", hb_mem.u64, B_ZERO, N, 128),
    };
    *out = cases;
    return (int)(sizeof cases / sizeof cases[0]);
}
