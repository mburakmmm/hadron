/* M05P/P1.3 dev runtime suite: kernel declarations, inputs and case table, included by
 * runtime_suite_driver.c (P6.0b split: each suite supplies its own cases file). */
DECL(hash_mix) DECL(bitcount) DECL(bitrev) DECL(xorshift) DECL(gcd) DECL(divmix)
DECL(collatz) DECL(bsearch) DECL(switch) DECL(parity) DECL(runs)
DECL(fib) DECL(tak) DECL(args8) DECL(indirect) DECL(evenodd)
DECL(gather) DECL(chase) DECL(histogram) DECL(aos) DECL(stackbuf) DECL(strided)
DECL(prefix) DECL(matmul_i32) DECL(stencil) DECL(triangle) DECL(zsplit)
DECL(dot_f64) DECL(saxpy) DECL(horner) DECL(dist) DECL(vec4) DECL(mandel)
DECL(matmul_f32) DECL(springs) DECL(tokens) DECL(isort)
DECL(minmax_i32) DECL(range_f32) DECL(shiftmix) DECL(clampsel) DECL(condsum)

#define N 4096
#define BBYTES (1u << 20)

/* Inputs and the kernel output buffers in one object with fixed relative offsets, so the data
 * layout does not depend on how the C compiler orders separate statics. Input-to-output distances
 * change kernel timing (address aliasing between the load and store streams): a compiler-chosen
 * order once put BUF_H exactly 2 MiB below U64 and slowed `stencil` 8x with identical code. These
 * offsets are the ones measured since P1.3 (U64 +0, ZBYTES +0x10000, F64 +0x18000, F32 +0x28000,
 * TEXT +0x30000, BUF_H +0x38000, BUF_R +0x138000, SORTED +0x238000, PERM +0x240000). */
static struct {
    uint64_t u64[2 * N];
    uint8_t zbytes[8 * N];
    double f64[2 * N];
    float f32[2 * N];
    uint8_t text[8 * N];
    uint8_t buf_h[BBYTES];
    uint8_t buf_r[BBYTES];
    uint64_t sorted[N];
    uint64_t perm[N];
} hb_mem __attribute__((aligned(64)));
#define U64 hb_mem.u64
#define ZBYTES hb_mem.zbytes
#define F64 hb_mem.f64
#define F32 hb_mem.f32
#define TEXT hb_mem.text
#define BUF_H hb_mem.buf_h
#define BUF_R hb_mem.buf_r
#define SORTED hb_mem.sorted
#define PERM hb_mem.perm
#define HB_SUITE_BUFFERS 1 /* the driver must not declare BUF_H/BUF_R */

enum { B_ZERO, B_SORTED, B_PERM };

static void reset_b(uint8_t *b, int kind) {
    memset(b, 0, BBYTES);
    if (kind == B_SORTED) memcpy(b, SORTED, sizeof SORTED);
    if (kind == B_PERM) memcpy(b, PERM, sizeof PERM);
}

static void init_inputs(void) {
    for (int i = 0; i < 2 * N; i++) U64[i] = splitmix();
    for (int i = 0; i < 2 * N; i++) {
        F64[i] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * 4.0 - 2.0; /* [-2, 2) */
        F32[i] = (float)((double)(splitmix() >> 40) * 0x1p-24 * 8.0 - 4.0); /* [-4, 4) */
    }
    /* Zero-separated runs of length 1..64. */
    for (int i = 0; i < 8 * N;) {
        int run = (int)(splitmix() % 64) + 1;
        for (int k = 0; k < run && i < 8 * N; k++) ZBYTES[i++] = (uint8_t)(1 + splitmix() % 255);
        if (i < 8 * N) ZBYTES[i++] = 0;
    }
    /* Source-like text: identifiers, numbers, spaces, punctuation. */
    static const char alpha[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_";
    static const char punct[] = "(){};,.=+-*/<>";
    for (int i = 0; i < 8 * N;) {
        uint64_t r = splitmix();
        int kind = (int)(r % 4), len = (int)((r >> 8) % 8) + 1;
        for (int k = 0; k < len && i < 8 * N; k++) {
            uint64_t q = splitmix();
            TEXT[i++] = kind == 0 ? (uint8_t)alpha[q % (sizeof alpha - 1)]
                      : kind == 1 ? (uint8_t)('0' + q % 10)
                      : kind == 2 ? (uint8_t)punct[q % (sizeof punct - 1)]
                                  : (uint8_t)' ';
        }
    }
    for (int j = 0; j < N; j++) SORTED[j] = 3 * (uint64_t)j + 1;
    /* Single-cycle permutation (Sattolo). */
    for (int j = 0; j < N; j++) PERM[j] = (uint64_t)j;
    for (int j = N - 1; j > 0; j--) {
        int k = (int)(splitmix() % (uint64_t)j);
        uint64_t t = PERM[j]; PERM[j] = PERM[k]; PERM[k] = t;
    }
}

static int suite_cases(const Case **out) {
    static const Case cases[] = {
        C(hash_mix, "scalar", U64, B_ZERO, N, 0),
        C(bitcount, "scalar", U64, B_ZERO, N, 0),
        C(bitrev, "scalar", U64, B_ZERO, N, 0),
        C(xorshift, "scalar", U64, B_ZERO, N, 0),
        C(gcd, "scalar", U64, B_ZERO, N, 0),
        C(divmix, "scalar", U64, B_ZERO, N, 0),
        C(collatz, "branch", U64, B_ZERO, N, 0),
        C(bsearch, "branch", U64, B_SORTED, N, 0),
        C(switch, "branch", U64, B_ZERO, N, 0),
        C(parity, "branch", U64, B_ZERO, N, 0),
        C(runs, "branch", U64, B_ZERO, N, 0),
        C(fib, "call", U64, B_ZERO, N, 0),
        C(tak, "call", U64, B_ZERO, N, 0),
        C(args8, "call", U64, B_ZERO, N, 0),
        C(indirect, "call", U64, B_ZERO, N, 0),
        C(evenodd, "call", U64, B_ZERO, N, 0),
        C(gather, "memory", U64, B_ZERO, N, 0),
        C(chase, "memory", U64, B_PERM, N, 0),
        C(histogram, "memory", U64, B_ZERO, N, 256 * 4),
        C(aos, "memory", U64, B_ZERO, N, (size_t)N * 24),
        C(stackbuf, "memory", U64, B_ZERO, N, 0),
        C(strided, "memory", U64, B_ZERO, N, (size_t)N * 8),
        C(prefix, "loop", U64, B_ZERO, N, (size_t)N * 8),
        C(matmul_i32, "loop", U64, B_ZERO, N, 1024 * 4),
        C(stencil, "loop", U64, B_ZERO, N, (size_t)N * 8),
        C(triangle, "loop", U64, B_ZERO, N, 0),
        C(zsplit, "loop", ZBYTES, B_ZERO, N, 0),
        C(dot_f64, "fp_simd", F64, B_ZERO, N, 0),
        C(saxpy, "fp_simd", F32, B_ZERO, N, (size_t)N * 4),
        C(horner, "fp_simd", F64, B_ZERO, N, 0),
        C(dist, "fp_simd", F32, B_ZERO, N, 0),
        C(vec4, "fp_simd", F32, B_ZERO, N, (size_t)N * 4),
        C(mandel, "fp_simd", U64, B_ZERO, N, 0),
        C(matmul_f32, "app", F32, B_ZERO, N, 1024 * 4),
        C(springs, "app", F64, B_ZERO, N, 128 * 8),
        C(tokens, "app", TEXT, B_ZERO, N, 0),
        C(isort, "app", U64, B_ZERO, N, 256 * 4),
        C(minmax_i32, "loop", U64, B_ZERO, N, 0),
        C(range_f32, "fp_simd", F32, B_ZERO, N, 0),
        C(shiftmix, "loop", U64, B_ZERO, N, (size_t)N * 16),
        C(clampsel, "loop", U64, B_ZERO, N, (size_t)N * 16),
        C(condsum, "loop", U64, B_ZERO, N, (size_t)N * 16),
    };
    *out = cases;
    return (int)(sizeof cases / sizeof cases[0]);
}
