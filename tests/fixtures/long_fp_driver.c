/* Oracle for tests/fixtures/long_fp.hir: every NaN result is the canonical one (HIR.md 5.2), other results
 * are C's, and on AArch64 the caller finds FPCR as it was. Exit status 0 = passed. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int64_t lf_axpy32(const float *, float *, intptr_t, float);
int64_t lf_axpy64(const double *, double *, intptr_t, double);
int64_t lf_pick64(const double *, double *, intptr_t, double);
double lf_down(double *, intptr_t, double);
double lf_taps_c(const double *, double *, intptr_t, int64_t *);
void lf_known(const double *, double *, double);

static unsigned checks, failures;
static uint64_t b64(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
static uint32_t b32(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static double f64(uint64_t u) { double d; memcpy(&d, &u, 8); return d; }
static float f32(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
static uint64_t c64(double d) { return d != d ? 0x7ff8000000000000u : b64(d); }
static uint32_t c32(float f) { return f != f ? 0x7fc00000u : b32(f); }
static void same(const char *what, int n, int k, uint64_t got, uint64_t want) {
    checks++;
    if (got != want && failures++ < 8) printf("long_fp mismatch: %s n=%d k=%d got 0x%llx expected 0x%llx\n", what, n, k, (unsigned long long)got, (unsigned long long)want);
}
#if defined(__aarch64__) && !defined(_MSC_VER)
static uint64_t mode(void) { uint64_t f; __asm__ volatile("mrs %0, fpcr" : "=r"(f)); return f; }
static void set_mode(uint64_t f) { __asm__ volatile("msr fpcr, %0" : : "r"(f)); }
#else
static uint64_t mode(void) { return 0; }
static void set_mode(uint64_t f) { (void)f; }
#endif
/* Calls with the mode of the caller set to `m` and checks that it is still there. */
#define CALL(what, call) do { set_mode(m); call; uint64_t now = mode(); set_mode(start); same(what " mode", n, -1, now, m); } while (0)

enum { N = 4200 };
static double a[N], b[N], d[N];
static float p[N], q[N];

int main(void) {
    static const uint64_t odd[] = {0x7ff8000000000001u, 0xfff8000000001234u, 0x7ff0000000000001u, 0xfff4000000000000u, 0x7ff0000000000000u, 0xfff0000000000000u, 0x8000000000000000u, 1u};
    static const uint32_t odd32[] = {0x7fc00001u, 0xffc01234u, 0x7f800001u, 0xffa00000u, 0x7f800000u, 0xff800000u, 0x80000000u, 1u};
    static const int sizes[] = {0, 1, 5, 511, 512, 513, 1023, 1024, 1025, 2047, 2048, 2049, 4100};
    uint64_t start = mode();
    for (int round = 0; round < 6; round++) {
        uint64_t m = start;
#if defined(__aarch64__) && !defined(_MSC_VER)
        if (round & 1) m |= (uint64_t)1 << 25;
#endif
        for (int k = 0; k < N; k++) {
            int o = (k * 7 + round * 5) % (11 + round * 9);
            a[k] = o < 8 && round ? f64(odd[o]) : (k % 23) * 0.75 + 1;
            p[k] = o < 8 && round ? f32(odd32[o]) : (float)(k % 23) * 0.75f + 1;
        }
        double x = round == 3 ? f64(odd[1]) : round == 4 ? INFINITY : 0.5;
        float y = round == 3 ? f32(odd32[1]) : round == 4 ? INFINITY : 0.5f;
        for (unsigned z = 0; z < sizeof sizes / sizeof *sizes; z++) {
            int n = sizes[z];
            int64_t r;
            memset(q, 0, sizeof q);
            CALL("axpy32", r = lf_axpy32(p, q, n, y));
            same("axpy32", n, -2, (uint64_t)r, (uint64_t)n);
            for (int k = 0; k < N; k++) { volatile float t = p[k] * y; same("axpy32", n, k, b32(q[k]), k < n ? c32(t + p[k]) : 0); }
            memset(b, 0, sizeof b);
            CALL("axpy64", r = lf_axpy64(a, b, n, x));
            for (int k = 0; k < N; k++) { volatile double t = a[k] * x; same("axpy64", n, k, b64(b[k]), k < n ? c64(t + a[k]) : 0); }
            memset(b, 0, sizeof b);
            CALL("pick64", r = lf_pick64(a, b, n, x));
            for (int k = 0; k < N; k++) {
                double v = a[k], lo = v != v ? x : x != x ? v : v < x ? v : x, hi = lo != lo ? x : x != x ? lo : lo > x ? lo : x;
                same("pick64", n, k, b64(b[k]), k < n ? c64(hi) : 0);
            }
            memcpy(d, a, sizeof d);
            double s;
            CALL("down", s = lf_down(d, n, x));
            double u = 0;
            for (int k = N - 1; k >= 0; k--) {
                if (k >= n) { same("down", n, k, b64(d[k]), b64(a[k])); continue; }
                volatile double t = u * x;
                u = t + a[k];
                same("down", n, k, b64(d[k]), c64(u));
            }
            same("down", n, -2, b64(s), c64(u));
            memset(b, 0, sizeof b);
            int64_t c = 0;
            CALL("taps", s = lf_taps_c(a, b, n, &c));
            same("taps", n, -3, (uint64_t)c, (uint64_t)n + 7);
            double w[4] = {0.5, 0.5, 0.5, 0.5}, last = 0;
            for (int k = 0; k < N; k++) {
                if (k >= n) { same("taps", n, k, b64(b[k]), 0); continue; }
                last = a[k];
                for (int j = 0; j < 4; j++) { volatile double t = last * w[j]; last = w[j] = t + w[j]; }
                same("taps", n, k, b64(b[k]), c64(last));
            }
            same("taps", n, -2, b64(s), c64(last));
        }
        int n = 4096;
        memset(b, 0, sizeof b);
        CALL("known", lf_known(a, b, x));
        for (int k = 0; k < N; k++) same("known", n, k, b64(b[k]), k < n ? c64(a[k] / x) : 0);
    }
    printf("long_fp: %u checks, %u failures\n", checks, failures);
    return failures != 0;
}
