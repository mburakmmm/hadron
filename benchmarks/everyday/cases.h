/* P6.T3 everyday programs: kernel declarations, inputs and case table, included by
 * runtime_suite_driver.c. */
DECL(wordfreq) DECL(ledger) DECL(format) DECL(sortrec) DECL(calendar) DECL(objects) DECL(calc)
DECL(search) DECL(life) DECL(solve) DECL(interest) DECL(factorial) DECL(photo) DECL(bitpack)
DECL(spelling) DECL(statistics) DECL(cards)

#define N 4096
#define BBYTES (1u << 20)
#define TEXT (64 * 1024)
#define PIC 128

/* One object, so that no compiler chooses the distances between inputs and outputs. */
static struct {
    uint64_t u64[N];
    double f64[N];
    uint8_t text[TEXT];
    char csv[TEXT];
    char expr[TEXT];
    uint8_t rgb[PIC * PIC * 3];
    uint8_t buf_h[BBYTES];
    uint8_t buf_r[BBYTES];
} hb_mem __attribute__((aligned(64)));
#define BUF_H hb_mem.buf_h
#define BUF_R hb_mem.buf_r
#define HB_SUITE_BUFFERS 1

enum { B_ZERO };
static void reset_b(uint8_t *b, int kind) { (void)kind; memset(b, 0, BBYTES); }

static const char *const words[] = { "the", "of", "and", "to", "value", "register", "memory", "compiler", "block",
    "loop", "result", "house", "river", "morning", "yesterday", "between", "seven", "people", "water", "small",
    "question", "answer", "table", "light", "winter", "music", "paper", "garden", "window", "letter", "story", "city" };

/* Appends one random arithmetic expression; divisors are never zero. */
static char *arith(char *p, int depth) {
    const uint64_t r = splitmix();
    if (depth == 0 || r % 4 == 0) return p + sprintf(p, r & 16 ? "%u.%02u" : "%u", (unsigned)(r >> 32) % 9999 + 1, (unsigned)(r >> 8) % 100);
    if (r % 4 == 1) { *p++ = '('; p = arith(p, depth - 1); *p++ = ')'; return p; }
    if (r % 16 == 2) *p++ = '-';
    p = arith(p, depth - 1);
    *p++ = "+-*/"[r >> 8 & 3];
    if ((r >> 8 & 3) == 3) return p + sprintf(p, "%u", (unsigned)(r >> 40) % 99 + 1);
    return arith(p, depth - 1);
}

static void init_inputs(void) {
    for (int i = 0; i < N; i++) hb_mem.u64[i] = splitmix();
    for (int i = 0; i < N; i++) {
        double s = 0; /* roughly bell-shaped measurements in [0, 80) */
        for (int k = 0; k < 4; k++) s += (double)(splitmix() >> 44) * 0x1p-20 * 20.0;
        hb_mem.f64[i] = s;
    }
    for (size_t i = 0; i < TEXT;) {
        const uint64_t r = splitmix();
        const char *w = words[(r & 31) & (r >> 5 & 31)]; /* a few words are far more frequent */
        for (int k = 0; w[k] && i < TEXT; k++) hb_mem.text[i++] = (uint8_t)(k == 0 && r % 11 == 0 ? w[k] - 32 : w[k]);
        for (const char *s = r % 13 == 0 ? ". " : r % 7 == 0 ? ", " : " "; *s && i < TEXT; s++) hb_mem.text[i++] = (uint8_t)*s;
    }
    for (char *p = hb_mem.csv; p < hb_mem.csv + TEXT - 128;) {
        const uint64_t r = splitmix();
        p += sprintf(p, "%u,%s %s,%s%u", (unsigned)(r & 0x3ff), words[r >> 10 & 31], words[r >> 15 & 31], r >> 20 & 1 ? "-" : "", (unsigned)(r >> 21 & 0xffff));
        if (r >> 37 & 3) p += sprintf(p, r >> 39 & 1 ? ".%u" : ".%02u", (unsigned)(r >> 40) % 10);
        p += sprintf(p, ",%u-%02u-%02u\n", 1970 + (unsigned)(r >> 48) % 70, 1 + (unsigned)(r >> 52) % 12, 1 + (unsigned)(r >> 56) % 28);
    }
    for (char *p = hb_mem.expr; p < hb_mem.expr + TEXT / 2;) { p = arith(p, 7); *p++ = '\n'; }
    for (int y = 0; y < PIC; y++)
        for (int x = 0; x < PIC; x++)
            for (int c = 0; c < 3; c++) hb_mem.rgb[(y * PIC + x) * 3 + c] = (uint8_t)(40 + (x * (c + 1) + y * 2) / 5 + (int)(splitmix() % 24));
}

static int suite_cases(const Case **out) {
    static const Case cases[] = {
        C(wordfreq, "text", hb_mem.text, B_ZERO, TEXT, 65536),
        C(ledger, "text", hb_mem.csv, B_ZERO, TEXT, 8192),
        C(format, "text", hb_mem.u64, B_ZERO, N, N * 48),
        C(calc, "text", hb_mem.expr, B_ZERO, TEXT, 65536),
        C(search, "text", hb_mem.text, B_ZERO, TEXT, 40),
        C(spelling, "text", hb_mem.text, B_ZERO, 4800, 100),
        C(sortrec, "data", hb_mem.u64, B_ZERO, N, N * 8),
        C(objects, "data", hb_mem.u64, B_ZERO, N, BBYTES),
        C(bitpack, "data", hb_mem.u64, B_ZERO, N, N * 9),
        C(cards, "data", hb_mem.u64, B_ZERO, 512, 144),
        C(calendar, "number", hb_mem.u64, B_ZERO, N, N * 4),
        C(interest, "number", hb_mem.u64, B_ZERO, 512, 4096),
        C(factorial, "number", hb_mem.u64, B_ZERO, 400, 2048),
        C(solve, "number", hb_mem.f64, B_ZERO, 48, 24576),
        C(statistics, "number", hb_mem.f64, B_ZERO, N, N * 8 + 512),
        C(life, "picture", hb_mem.rgb, B_ZERO, 96, 32768),
        C(photo, "picture", hb_mem.rgb, B_ZERO, PIC, 2 * PIC * PIC),
    };
    *out = cases;
    return (int)(sizeof cases / sizeof cases[0]);
}
