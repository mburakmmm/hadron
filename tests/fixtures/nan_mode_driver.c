/* NaN results in nested loops for tests/fixtures/nan_mode.hir (HIR.md 5.2): arithmetic returns the
 * canonical quiet NaN, loads and stores keep every bit, and on AArch64 the caller finds FPCR as it was.
 * Build: cc -std=c11 -O1 -ffp-contract=off nan_mode_driver.c nan_mode.o. Exit status 0 = passed. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int64_t nm_rows64(const double *, double *, double *, intptr_t, double, double);
float nm_rows32(const float *, float *, intptr_t, float);
double nm_state(const double *, double *, intptr_t, double);
void nm_pick(const double *, double *, intptr_t);

static unsigned checks, failures;
static uint64_t b64(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
static uint32_t b32(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static double f64(uint64_t u) { double d; memcpy(&d, &u, 8); return d; }
static float f32(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
static uint64_t c64(double d) { return d != d ? 0x7ff8000000000000u : b64(d); }
static uint32_t c32(float f) { return f != f ? 0x7fc00000u : b32(f); }
static void same(const char *what, int n, int k, uint64_t got, uint64_t want) {
    checks++;
    if (got == want) return;
    if (failures++ < 8) printf("nan_mode mismatch: %s n=%d k=%d got 0x%llx expected 0x%llx\n", what, n, k, (unsigned long long)got, (unsigned long long)want);
}

#if defined(__aarch64__) && !defined(_MSC_VER)
static uint64_t mode(void) { uint64_t f; __asm__ volatile("mrs %0, fpcr" : "=r"(f)); return f; }
static void set_mode(uint64_t f) { __asm__ volatile("msr fpcr, %0" : : "r"(f)); }
#else
static uint64_t mode(void) { return 0; }
static void set_mode(uint64_t f) { (void)f; }
#endif

enum { N = 19 };
static double a[N * N], b[N * N], c[N * N];
static float p[N * N], q[N * N];

int main(void) {
    static const uint64_t odd[] = {0x7ff8000000000001u, 0xfff8000000001234u, 0x7ff0000000000001u, 0xfff4000000000000u, 0x7ff0000000000000u, 0xfff0000000000000u, 0x8000000000000000u, 1u};
    static const uint32_t odd32[] = {0x7fc00001u, 0xffc01234u, 0x7f800001u, 0xffa00000u, 0x7f800000u, 0xff800000u, 0x80000000u, 1u};
    uint64_t start = mode();
    for (int round = 0; round < 24; round++) {
        for (int k = 0; k < N * N; k++) {
            int o = (k * 7 + round * 5) % (3 + round);
            a[k] = o < 8 && round % 4 ? f64(odd[o]) : (k % 23) * 0.75 + 1;
            p[k] = o < 8 && round % 4 ? f32(odd32[o]) : (float)(k % 23) * 0.75f + 1;
        }
        for (int n = 0; n <= N; n++) {
            uint64_t set = round & 1 ? (uint64_t)1 << 25 : 0; /* the mode of the caller stays, whichever it is */
            double x = round % 3 ? 2.5 : INFINITY, y = round % 5 ? 0.5 : INFINITY;
            int stop = round % 6 == 5 && n > 2 ? n / 2 : -1;
            double keep = 0;
            if (stop >= 0) keep = a[stop * n], a[stop * n] = -1;
            memset(b, 0, sizeof b), memset(c, 0, sizeof c), memset(q, 0, sizeof q);
            set_mode(start | set);
            int64_t r = nm_rows64(a, b, c, n, x, y);
            uint64_t after = mode();
            set_mode(start);
#if defined(__aarch64__) && !defined(_MSC_VER)
            same("mode rows64", n, round, after, start | set);
#endif
            int rows = n;
            for (int i = n - 1; i >= 0; i--) if (a[i * n] == -1) rows = i;
            same("rows64", n, -1, (uint64_t)r, rows == n ? (uint64_t)-1 : (uint64_t)rows);
            for (int k = 0; k < N * N; k++) {
                volatile double m = a[k] * x;
                same("rows64", n, k, b64(b[k]), k < rows * n ? c64(m - y) : 0);
                same("bits", n, k, b64(c[k]), k < rows * n ? b64(a[k]) : 0);
            }
            if (stop >= 0) a[stop * n] = keep;

            set_mode(start | set);
            float t = nm_rows32(p, q, n, 0.5f);
            after = mode();
            set_mode(start);
#if defined(__aarch64__) && !defined(_MSC_VER)
            same("mode rows32", n, round, after, start | set);
#endif
            float sum = 0;
            for (int k = 0; k < n * n; k++) {
                volatile float m = p[k] / 0.5f;
                float w = m != m || p[k] != p[k] ? f32(0x7fc00000u) : m > p[k] ? m : p[k] > m ? p[k] : signbit(m) ? p[k] : m;
                same("rows32", n, k, b32(q[k]), b32(w));
                sum += w;
            }
            same("sum32", n, round, b32(t), c32(sum));

            memset(b, 0, sizeof b);
            set_mode(start | set);
            double s = nm_state(a, b, n, 0.5);
            after = mode();
            set_mode(start);
#if defined(__aarch64__) && !defined(_MSC_VER)
            same("mode state", n, round, after, start | set);
#endif
            double u = 0;
            for (int k = 0; k < n * n; k++) {
                volatile double m = u * 0.5;
                u = m + a[k];
                same("state", n, k, b64(b[k]), c64(sqrt(u)));
            }
            same("state", n, -1, b64(s), c64(u));

            memset(b, 0, sizeof b);
            set_mode(start | set);
            nm_pick(a, b, n);
            after = mode();
            set_mode(start);
#if defined(__aarch64__) && !defined(_MSC_VER)
            same("mode pick", n, round, after, start | set);
#endif
            for (int k = 0; k < n * n; k++) {
                double v = a[k], w = a[n * n - 1 - k];
                double lo = v != v ? w : w != w ? v : v < w ? v : w < v ? w : signbit(v) ? v : w;
                same("pick", n, k, b64(b[k]), c64(lo));
            }
        }
    }
    if (failures) return printf("nan_mode: %u of %u checks failed\n", failures, checks), 1;
    printf("nan_mode: ok, %u checks\n", checks);
    return 0;
}
