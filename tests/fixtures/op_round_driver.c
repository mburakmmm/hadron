/* Oracle for tests/fixtures/op_round.hir (P6.T1): floor, ceil, trunc and round-to-even; NaN results are canonical. */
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
/* Zeros, subnormals, halves, integers, limits, infinities, quiet and signalling NaNs. */
static const uint32_t E32[] = { 0, 0x80000000, 1, 0x80000001, 0x007fffff, 0x3f000000, 0xbf000000, 0x3effffff, 0x3f800000, 0xbf800000, 0x3fc00000, 0xbfc00000, 0x40200000, 0xc0200000, 0x4b000001, 0x4affffff, 0xcaffffff, 0x4f000000, 0x7f7fffff, 0xff7fffff, 0x7f800000, 0xff800000, 0x7fc00000, 0xffc00001, 0x7f800001, 0xffbfffff };
static const uint64_t E64[] = { 0, 1ull << 63, 1, (1ull << 63) | 1, 0x000fffffffffffffull, 0x3fe0000000000000ull, 0xbfe0000000000000ull, 0x3fdfffffffffffffull, 0x3ff0000000000000ull, 0xbff0000000000000ull, 0x3ff8000000000000ull, 0xbff8000000000000ull, 0x4004000000000000ull, 0xc004000000000000ull, 0x4330000000000001ull, 0x432fffffffffffffull, 0xc32fffffffffffffull, 0x43e0000000000000ull, 0x7fefffffffffffffull, 0xffefffffffffffffull, 0x7ff0000000000000ull, 0xfff0000000000000ull, 0x7ff8000000000000ull, 0xfff8000000000001ull, 0x7ff0000000000001ull, 0xfff7ffffffffffffull };
#define LEN(a) (int)(sizeof(a) / sizeof(a)[0])

float ffloor_f32(float);
float fceil_f32(float);
float ftrunc_f32(float);
float froundeven_f32(float);
double ffloor_f64(double);
double fceil_f64(double);
double ftrunc_f64(double);
double froundeven_f64(double);

int main(void) {
    for (int i = 0; i < LEN(E32) + 20000; i++) {
        uint32_t a = i < LEN(E32) ? E32[i] : (i & 1) ? (uint32_t)rnd() : (uint32_t)b32((float)((int64_t)rnd() >> 44) / 4);
        float x = f32_of(a);
        { float g = ffloor_f32(x); uint32_t v; memcpy(&v, &g, sizeof v); expect("ffloor.f32", a, 0, v, b32(floorf(x))); }
        { float g = fceil_f32(x); uint32_t v; memcpy(&v, &g, sizeof v); expect("fceil.f32", a, 0, v, b32(ceilf(x))); }
        { float g = ftrunc_f32(x); uint32_t v; memcpy(&v, &g, sizeof v); expect("ftrunc.f32", a, 0, v, b32(truncf(x))); }
        { float g = froundeven_f32(x); uint32_t v; memcpy(&v, &g, sizeof v); expect("froundeven.f32", a, 0, v, b32(nearbyintf(x))); }
    }
    for (int i = 0; i < LEN(E64) + 20000; i++) {
        uint64_t a = i < LEN(E64) ? E64[i] : (i & 1) ? (uint64_t)rnd() : (uint64_t)b64((double)((int64_t)rnd() >> 44) / 4);
        double x = f64_of(a);
        { double g = ffloor_f64(x); uint64_t v; memcpy(&v, &g, sizeof v); expect("ffloor.f64", a, 0, v, b64(floor(x))); }
        { double g = fceil_f64(x); uint64_t v; memcpy(&v, &g, sizeof v); expect("fceil.f64", a, 0, v, b64(ceil(x))); }
        { double g = ftrunc_f64(x); uint64_t v; memcpy(&v, &g, sizeof v); expect("ftrunc.f64", a, 0, v, b64(trunc(x))); }
        { double g = froundeven_f64(x); uint64_t v; memcpy(&v, &g, sizeof v); expect("froundeven.f64", a, 0, v, b64(nearbyint(x))); }
    }
    printf("op_round: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
