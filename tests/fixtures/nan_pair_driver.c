/* Oracle for tests/fixtures/nan_pair.hir. Exit status 0 = passed. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

void np_two(double *, double, double);
int32_t np_alias(float *, float *, float *, float, float);
void np_over(double *, double *, double, double);
int64_t np_apart(double *, double);
void np_loop(double *, intptr_t, double);
int64_t np_sum(const double *);
int32_t np_lanes(const float *, float *);
void np_insert(const float *, float *, float);

static unsigned checks, failures;
static void same(const char *what, uint64_t got, uint64_t want) {
    checks++;
    if (got != want && failures++ < 8) printf("nan_pair mismatch: %s got 0x%llx expected 0x%llx\n", what, (unsigned long long)got, (unsigned long long)want);
}
static uint64_t b64(double x) { uint64_t u; memcpy(&u, &x, 8); return u; }
static uint32_t b32(float x) { uint32_t u; memcpy(&u, &x, 4); return u; }
static double d(uint64_t u) { double x; memcpy(&x, &u, 8); return x; }
static float f(uint32_t u) { float x; memcpy(&x, &u, 4); return x; }
/* HIR 5.2: a NaN that arithmetic makes is the positive quiet one. */
static uint64_t c64(double x) { return x != x ? 0x7ff8000000000000u : b64(x); }
static uint32_t c32(float x) { return x != x ? 0x7fc00000u : b32(x); }

int main(void) {
    static const uint64_t s64[] = {0, 0x8000000000000000u, 0x3ff0000000000000u, 0xc004000000000000u, 0x7ff0000000000000u, 0xfff0000000000000u, 0x7ff8000000000000u, 0xfff8000000000123u, 0x7ffc00000000beefu, 0x7fefffffffffffffu, 1};
    static const uint32_t s32[] = {0, 0x80000000u, 0x3f800000u, 0xc0200000u, 0x7f800000u, 0xff800000u, 0x7fc00000u, 0xffc00123u, 0x7fe0beefu, 0x7f7fffffu, 1};
    enum { N = 11 };
    for (int i = 0; i < N; i++) for (int j = 0; j < N; j++) {
        volatile double x = d(s64[i]), y = d(s64[j]);
        volatile float u = f(s32[i]), v = f(s32[j]);
        double o[8], sum = x + y, prod = x * y;
        np_two(o, x, y);
        volatile double b = sum * y, c = x - b, q = c / x;
        same("two 0", b64(o[0]), c64(sum));
        same("two 1", b64(o[1]), c64(b));
        same("two 2", b64(o[2]), c64(c));
        same("two 3", b64(o[3]), c64(q));

        float a[4] = {5, 6, 7, 8};
        same("alias equal", (uint32_t)np_alias(a, a, a + 1, u, v), c32(u + v));
        same("alias equal 1", b32(a[1]), c32(u * v));
        a[1] = 6;
        same("alias other", (uint32_t)np_alias(a, a + 1, a + 1, u, v), b32(6));
        same("alias over", (uint32_t)np_alias(a, a, a, u, v), c32(u + v));
        same("alias over 0", b32(a[0]), c32(u * v));

        np_over(o, o, x, y);
        same("over equal", b64(o[0]), c64(prod));
        np_over(o, o + 1, x, y);
        same("over 0", b64(o[0]), c64(sum));
        same("over 1", b64(o[1]), c64(prod));

        o[1] = y;
        same("apart bits", (uint64_t)np_apart(o, x), c64(x + 1.0));
        same("apart 0", b64(o[0]), c64(x + 1.0));
        same("apart 1", b64(o[1]), c64(y * x));
        same("apart 2", b64(o[2]), b64(y));

        double l[8] = {x, y, 1, x, y, y, x, 2}, w[8];
        memcpy(w, l, sizeof w);
        np_loop(l, 8, 0.5);
        for (int k = 0; k < 8; k += 2) {
            volatile double t = w[k] * 0.5, r = t + w[k + 1], z = r - w[k];
            same("loop 0", b64(l[k]), c64(r));
            same("loop 1", b64(l[k + 1]), c64(z));
        }

        double p[2] = {x, y};
        volatile double xx = x * x, yy = y * y;
        same("sum", (uint64_t)np_sum(p), c64(xx - yy));
        float in[4] = {1, u, v, 3}, out[4];
        same("lane bits", (uint32_t)np_lanes(in, out), c32(u + u));
        same("lane store", b32(out[0]), c32(v + v));
        np_insert(in, out, u);
        same("insert 0", b32(out[0]), b32(2));
        same("insert 1", b32(out[1]), c32(u + u));
        same("insert 2", b32(out[2]), c32(v + v));
        same("insert 3", b32(out[3]), c32(u * u));
    }
    printf("nan_pair: %u checks, %u failures\n", checks, failures);
    return failures != 0;
}
