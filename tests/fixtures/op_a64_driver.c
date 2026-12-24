/* Oracle for tests/fixtures/op_a64.hir (P6.T1): conversions between the 16-bit FP formats (every input) and the same-space pointer cast. */
#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static long checks, fails;
static uint64_t rs = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs; }
static void expect(const char *name, uint64_t a, uint64_t b, uint64_t got, uint64_t want) {
    checks++;
    if (got != want && fails++ < 20) printf("%s a=%llx b=%llx got=%llx want=%llx\n", name, (unsigned long long)a, (unsigned long long)b, (unsigned long long)got, (unsigned long long)want);
}
static uint32_t b32(float x) { uint32_t v; memcpy(&v, &x, 4); return x != x ? 0x7fc00000u : v; }
static uint64_t b64(double x) { uint64_t v; memcpy(&v, &x, 8); return x != x ? 0x7ff8000000000000ull : v; }
static float f32_of(uint32_t v) { float x; memcpy(&x, &v, 4); return x; }
static double f64_of(uint64_t v) { double x; memcpy(&x, &v, 8); return x; }

void f2b(const uint16_t *, uint16_t *);
void b2f(const uint16_t *, uint16_t *);
void *same_space(void *);

/* Exact value of a finite encoding with `eb` exponent and `mb` fraction bits. */
static double val(uint32_t v, int eb, int mb) {
    int e = (int)(v >> mb) & ((1 << eb) - 1), bias = (1 << (eb - 1)) - 1; double m = v & ((1u << mb) - 1);
    double r = e ? ldexp(m + (1 << mb), e - bias - mb) : ldexp(m, 1 - bias - mb);
    return (v >> 15) ? -r : r;
}
/* Nearest-even conversion computed on the exact value. */
static uint32_t conv(uint32_t v, int eb, int mb, int de, int dm) {
    uint32_t sign = v & 0x8000, inf = ((1u << eb) - 1) << mb, dinf = ((1u << de) - 1) << dm, mag = v & 0x7fff;
    if (mag > inf) return dinf | (1u << (dm - 1));
    if (mag == inf) return sign | dinf;
    if (mag == 0) return sign;
    int bias = (1 << (de - 1)) - 1, e; double x = fabs(val(v, eb, mb));
    frexp(x, &e); e -= 1;
    if (e < 1 - bias) e = 1 - bias;
    double q = nearbyint(ldexp(x, dm - e));
    uint32_t r = (uint32_t)q + ((uint32_t)(e + bias - 1) << dm);
    return sign | (q < (1 << dm) ? (uint32_t)q : r >= dinf || e > bias ? dinf : r);
}
int main(void) {
    for (uint32_t i = 0; i < 65536; i++) {
        uint16_t a = (uint16_t)i, r;
        f2b(&a, &r); expect("fpconvert.bf16", a, 0, r, conv(a, 5, 10, 8, 7));
        b2f(&a, &r); expect("fpconvert.f16", a, 0, r, conv(a, 8, 7, 5, 10));
    }
    int x; expect("addrspacecast", 0, 0, (uint64_t)(uintptr_t)same_space(&x), (uint64_t)(uintptr_t)&x);
    printf("op_a64: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
