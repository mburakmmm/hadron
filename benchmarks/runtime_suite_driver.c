/* M05P/P1.3 runtime suite driver. Links runtime_suite.o (Hadron, h_*) with runtime_suite_ref.o
 * (C reference, r_*). For every case: reset the output buffer, run the Hadron kernel and the
 * reference once and compare the return value and the output bytes exactly (any mismatch is
 * reported and the run fails with exit status 2); then time each side separately, calibrating its
 * repetition count to about TARGET_NS. Output, one line per case:
 *     case <name> <group> <hadron_reps> <hadron_ns> <ref_reps> <ref_ns>                         */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef uint64_t (*kern_fn)(const void *, void *, intptr_t);

#define DECL(name) uint64_t h_##name(const void *, void *, intptr_t); uint64_t r_##name(const void *, void *, intptr_t);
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
#define TARGET_NS 20000000LL

static uint64_t U64[2 * N];
static double F64[2 * N];
static float F32[2 * N];
static uint8_t ZBYTES[8 * N];
static uint8_t TEXT[8 * N];
static uint64_t SORTED[N];
static uint64_t PERM[N];
static uint8_t BUF_H[BBYTES], BUF_R[BBYTES];

enum { B_ZERO, B_SORTED, B_PERM };

typedef struct {
    const char *name, *group;
    kern_fn h, r;
    const void *a;
    int bkind;
    intptr_t n;
    size_t check_bytes;
} Case;

static uint64_t sm_state = 0x4844524e50313033ULL;
static uint64_t splitmix(void) {
    uint64_t z = (sm_state += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    return z ^ (z >> 31);
}

static long long now_ns(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (long long)t.tv_sec * 1000000000LL + t.tv_nsec;
}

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

#define C(nm, grp, inp, bk, nn, cb) { #nm, grp, h_##nm, r_##nm, inp, bk, nn, cb }

/* Calibrates by doubling a batch until it takes at least TARGET_NS / 16 (robust to coarse clocks:
 * macOS CLOCK_MONOTONIC ticks in microseconds), scales it to about TARGET_NS, then times it. */
static long long time_side(kern_fn f, const void *a, void *b, intptr_t n, long long *reps_out) {
    volatile uint64_t sink = f(a, b, n); /* warm-up */
    long long reps = 1, t = 0;
    for (;;) {
        long long t0 = now_ns();
        for (long long r = 0; r < reps; r++) sink += f(a, b, n);
        t = now_ns() - t0;
        if (t >= TARGET_NS / 16 || reps >= (1LL << 24)) break;
        reps *= 2;
    }
    if (t < 1) t = 1;
    long long scaled = (long long)((double)reps * (double)TARGET_NS / (double)t);
    if (scaled < 1) scaled = 1;
    if (scaled > (1LL << 26)) scaled = 1LL << 26;
    long long t0 = now_ns();
    for (long long r = 0; r < scaled; r++) sink += f(a, b, n);
    t = now_ns() - t0;
    (void)sink;
    *reps_out = scaled;
    return t;
}

/* Cases named on the command line are skipped (reported as `skip`): an external reference
 * backend that cannot express a kernel links an aborting placeholder for it instead. */
static int skipped(const char *name, int argc, char **argv) {
    for (int i = 1; i < argc; i++)
        if (strcmp(argv[i], name) == 0) return 1;
    return 0;
}

int main(int argc, char **argv) {
    init_inputs();
    const Case cases[] = {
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
    const int ncases = (int)(sizeof cases / sizeof cases[0]);

    int bad = 0;
    for (int c = 0; c < ncases; c++) {
        const Case *k = &cases[c];
        if (skipped(k->name, argc, argv)) continue;
        reset_b(BUF_H, k->bkind);
        reset_b(BUF_R, k->bkind);
        uint64_t hv = k->h(k->a, BUF_H, k->n);
        uint64_t rv = k->r(k->a, BUF_R, k->n);
        if (hv != rv || memcmp(BUF_H, BUF_R, k->check_bytes) != 0) {
            fprintf(stderr, "MISMATCH %s: hadron=%016llx ref=%016llx buffer=%s\n", k->name,
                    (unsigned long long)hv, (unsigned long long)rv,
                    memcmp(BUF_H, BUF_R, k->check_bytes) == 0 ? "equal" : "differs");
            bad = 1;
        }
    }
    if (bad) return 2;

    for (int c = 0; c < ncases; c++) {
        const Case *k = &cases[c];
        if (skipped(k->name, argc, argv)) {
            printf("skip %s %s\n", k->name, k->group);
            continue;
        }
        long long hr, rr;
        reset_b(BUF_H, k->bkind);
        reset_b(BUF_R, k->bkind);
        long long ht = time_side(k->h, k->a, BUF_H, k->n, &hr);
        long long rt = time_side(k->r, k->a, BUF_R, k->n, &rr);
        printf("case %s %s %lld %lld %lld %lld\n", k->name, k->group, hr, ht, rr, rt);
    }
    return 0;
}
