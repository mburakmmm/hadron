/* Oracle for tests/fixtures/index_fold.hir. Exit 0 = pass. */
#include <math.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static long checks, fails;
static void eq(const char *f, int n, uint64_t got, uint64_t want) { checks++; if (got != want && fails++ < 20) printf("%s n=%d: %llx, expected %llx\n", f, n, (unsigned long long)got, (unsigned long long)want); }
static uint64_t rs = 1;
static uint64_t rnd(void) { rs = rs * 6364136223846793005ULL + 1442695040888963407ULL; return rs >> 16; }
static uint32_t ix[64];
static union { uint64_t q[1024]; uint8_t b[8192]; } m, w, z;

int64_t if_i8_i32_1_p8(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i32_1_m3(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i32_1_p1023(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i32_1_p5000(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i32_4_p8(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i32_4_m3(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i32_4_p1023(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i32_4_p5000(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i64_1_p8(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i64_1_m3(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i64_1_p1023(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i64_1_p5000(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i64_4_p8(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i64_4_m3(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i64_4_p1023(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i8_i64_4_p5000(const uint32_t *, const uint8_t *, uint8_t *, intptr_t);
int64_t if_i16_i32_1_p8(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i32_1_m3(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i32_1_p1023(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i32_1_p5000(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i32_4_p8(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i32_4_m3(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i32_4_p1023(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i32_4_p5000(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i64_1_p8(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i64_1_m3(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i64_1_p1023(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i64_1_p5000(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i64_4_p8(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i64_4_m3(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i64_4_p1023(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i16_i64_4_p5000(const uint32_t *, const uint16_t *, uint16_t *, intptr_t);
int64_t if_i32_i32_1_p8(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i32_1_m3(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i32_1_p1023(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i32_1_p5000(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i32_4_p8(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i32_4_m3(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i32_4_p1023(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i32_4_p5000(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i64_1_p8(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i64_1_m3(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i64_1_p1023(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i64_1_p5000(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i64_4_p8(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i64_4_m3(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i64_4_p1023(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i32_i64_4_p5000(const uint32_t *, const uint32_t *, uint32_t *, intptr_t);
int64_t if_i64_i32_1_p8(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i32_1_m3(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i32_1_p1023(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i32_1_p5000(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i32_4_p8(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i32_4_m3(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i32_4_p1023(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i32_4_p5000(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i64_1_p8(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i64_1_m3(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i64_1_p1023(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i64_1_p5000(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i64_4_p8(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i64_4_m3(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i64_4_p1023(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_i64_i64_4_p5000(const uint32_t *, const uint64_t *, uint64_t *, intptr_t);
int64_t if_f32_i32_1_p8(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i32_1_m3(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i32_1_p1023(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i32_1_p5000(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i32_4_p8(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i32_4_m3(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i32_4_p1023(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i32_4_p5000(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i64_1_p8(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i64_1_m3(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i64_1_p1023(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i64_1_p5000(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i64_4_p8(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i64_4_m3(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i64_4_p1023(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f32_i64_4_p5000(const uint32_t *, const float *, float *, intptr_t);
int64_t if_f64_i32_1_p8(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i32_1_m3(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i32_1_p1023(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i32_1_p5000(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i32_4_p8(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i32_4_m3(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i32_4_p1023(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i32_4_p5000(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i64_1_p8(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i64_1_m3(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i64_1_p1023(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i64_1_p5000(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i64_4_p8(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i64_4_m3(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i64_4_p1023(const uint32_t *, const double *, double *, intptr_t);
int64_t if_f64_i64_4_p5000(const uint32_t *, const double *, double *, intptr_t);
float twice_f32(float, float);
float twice1_f32(float);
double twice_f64(double, double);
double twice1_f64(double);
int64_t state_switch(const uint8_t *, intptr_t);
int64_t state_chain(const uint8_t *, intptr_t);

#define T(f, ct, mul, c) for (int n = 0; n <= 64; n += 1 + n / 4) { \
    for (int i = 0; i < 64; i++) ix[i] = (uint32_t)rnd() & 63; \
    for (int i = 0; i < 1024; i++) m.q[i] = rnd() * 0x100010001ULL & 0x3fff3fff3fff3fffULL; \
    memset(&w, 0, sizeof w); memset(&z, 0, sizeof z); \
    ptrdiff_t off = 16 - (c); /* the first element used is 16 */ \
    const ct *a = (const ct *)((uintptr_t)&m + (uintptr_t)(off * (ptrdiff_t)sizeof(ct))); ct *b = (ct *)((uintptr_t)&w + (uintptr_t)(off * (ptrdiff_t)sizeof(ct))); \
    uint64_t s = 0; for (int i = 0; i < n; i++) { int e = (int)ix[i] * (mul) + 16; uint64_t v = 0; memcpy(&v, m.b + (size_t)e * sizeof(ct), sizeof(ct)); memcpy(z.b + (size_t)(e + 1) * sizeof(ct), &v, sizeof(ct)); s = s * 31 + v; } \
    eq(#f, n, (uint64_t)f(ix, a, b, n), s); eq(#f " memory", n, (uint64_t)memcmp(&w, &z, sizeof w), 0); }

int main(void) {
    T(if_i8_i32_1_p8, uint8_t, 1, 8)
    T(if_i8_i32_1_m3, uint8_t, 1, -3)
    T(if_i8_i32_1_p1023, uint8_t, 1, 1023)
    T(if_i8_i32_1_p5000, uint8_t, 1, 5000)
    T(if_i8_i32_4_p8, uint8_t, 4, 8)
    T(if_i8_i32_4_m3, uint8_t, 4, -3)
    T(if_i8_i32_4_p1023, uint8_t, 4, 1023)
    T(if_i8_i32_4_p5000, uint8_t, 4, 5000)
    T(if_i8_i64_1_p8, uint8_t, 1, 8)
    T(if_i8_i64_1_m3, uint8_t, 1, -3)
    T(if_i8_i64_1_p1023, uint8_t, 1, 1023)
    T(if_i8_i64_1_p5000, uint8_t, 1, 5000)
    T(if_i8_i64_4_p8, uint8_t, 4, 8)
    T(if_i8_i64_4_m3, uint8_t, 4, -3)
    T(if_i8_i64_4_p1023, uint8_t, 4, 1023)
    T(if_i8_i64_4_p5000, uint8_t, 4, 5000)
    T(if_i16_i32_1_p8, uint16_t, 1, 8)
    T(if_i16_i32_1_m3, uint16_t, 1, -3)
    T(if_i16_i32_1_p1023, uint16_t, 1, 1023)
    T(if_i16_i32_1_p5000, uint16_t, 1, 5000)
    T(if_i16_i32_4_p8, uint16_t, 4, 8)
    T(if_i16_i32_4_m3, uint16_t, 4, -3)
    T(if_i16_i32_4_p1023, uint16_t, 4, 1023)
    T(if_i16_i32_4_p5000, uint16_t, 4, 5000)
    T(if_i16_i64_1_p8, uint16_t, 1, 8)
    T(if_i16_i64_1_m3, uint16_t, 1, -3)
    T(if_i16_i64_1_p1023, uint16_t, 1, 1023)
    T(if_i16_i64_1_p5000, uint16_t, 1, 5000)
    T(if_i16_i64_4_p8, uint16_t, 4, 8)
    T(if_i16_i64_4_m3, uint16_t, 4, -3)
    T(if_i16_i64_4_p1023, uint16_t, 4, 1023)
    T(if_i16_i64_4_p5000, uint16_t, 4, 5000)
    T(if_i32_i32_1_p8, uint32_t, 1, 8)
    T(if_i32_i32_1_m3, uint32_t, 1, -3)
    T(if_i32_i32_1_p1023, uint32_t, 1, 1023)
    T(if_i32_i32_1_p5000, uint32_t, 1, 5000)
    T(if_i32_i32_4_p8, uint32_t, 4, 8)
    T(if_i32_i32_4_m3, uint32_t, 4, -3)
    T(if_i32_i32_4_p1023, uint32_t, 4, 1023)
    T(if_i32_i32_4_p5000, uint32_t, 4, 5000)
    T(if_i32_i64_1_p8, uint32_t, 1, 8)
    T(if_i32_i64_1_m3, uint32_t, 1, -3)
    T(if_i32_i64_1_p1023, uint32_t, 1, 1023)
    T(if_i32_i64_1_p5000, uint32_t, 1, 5000)
    T(if_i32_i64_4_p8, uint32_t, 4, 8)
    T(if_i32_i64_4_m3, uint32_t, 4, -3)
    T(if_i32_i64_4_p1023, uint32_t, 4, 1023)
    T(if_i32_i64_4_p5000, uint32_t, 4, 5000)
    T(if_i64_i32_1_p8, uint64_t, 1, 8)
    T(if_i64_i32_1_m3, uint64_t, 1, -3)
    T(if_i64_i32_1_p1023, uint64_t, 1, 1023)
    T(if_i64_i32_1_p5000, uint64_t, 1, 5000)
    T(if_i64_i32_4_p8, uint64_t, 4, 8)
    T(if_i64_i32_4_m3, uint64_t, 4, -3)
    T(if_i64_i32_4_p1023, uint64_t, 4, 1023)
    T(if_i64_i32_4_p5000, uint64_t, 4, 5000)
    T(if_i64_i64_1_p8, uint64_t, 1, 8)
    T(if_i64_i64_1_m3, uint64_t, 1, -3)
    T(if_i64_i64_1_p1023, uint64_t, 1, 1023)
    T(if_i64_i64_1_p5000, uint64_t, 1, 5000)
    T(if_i64_i64_4_p8, uint64_t, 4, 8)
    T(if_i64_i64_4_m3, uint64_t, 4, -3)
    T(if_i64_i64_4_p1023, uint64_t, 4, 1023)
    T(if_i64_i64_4_p5000, uint64_t, 4, 5000)
    T(if_f32_i32_1_p8, float, 1, 8)
    T(if_f32_i32_1_m3, float, 1, -3)
    T(if_f32_i32_1_p1023, float, 1, 1023)
    T(if_f32_i32_1_p5000, float, 1, 5000)
    T(if_f32_i32_4_p8, float, 4, 8)
    T(if_f32_i32_4_m3, float, 4, -3)
    T(if_f32_i32_4_p1023, float, 4, 1023)
    T(if_f32_i32_4_p5000, float, 4, 5000)
    T(if_f32_i64_1_p8, float, 1, 8)
    T(if_f32_i64_1_m3, float, 1, -3)
    T(if_f32_i64_1_p1023, float, 1, 1023)
    T(if_f32_i64_1_p5000, float, 1, 5000)
    T(if_f32_i64_4_p8, float, 4, 8)
    T(if_f32_i64_4_m3, float, 4, -3)
    T(if_f32_i64_4_p1023, float, 4, 1023)
    T(if_f32_i64_4_p5000, float, 4, 5000)
    T(if_f64_i32_1_p8, double, 1, 8)
    T(if_f64_i32_1_m3, double, 1, -3)
    T(if_f64_i32_1_p1023, double, 1, 1023)
    T(if_f64_i32_1_p5000, double, 1, 5000)
    T(if_f64_i32_4_p8, double, 4, 8)
    T(if_f64_i32_4_m3, double, 4, -3)
    T(if_f64_i32_4_p1023, double, 4, 1023)
    T(if_f64_i32_4_p5000, double, 4, 5000)
    T(if_f64_i64_1_p8, double, 1, 8)
    T(if_f64_i64_1_m3, double, 1, -3)
    T(if_f64_i64_1_p1023, double, 1, 1023)
    T(if_f64_i64_1_p5000, double, 1, 5000)
    T(if_f64_i64_4_p8, double, 4, 8)
    T(if_f64_i64_4_m3, double, 4, -3)
    T(if_f64_i64_4_p1023, double, 4, 1023)
    T(if_f64_i64_4_p5000, double, 4, 5000)
    { static const float v[] = {0, -0.0f, 1.5, -3, 1e-44f, 3e38f, INFINITY, -INFINITY, NAN};
      for (int i = 0; i < 9; i++) for (int j = 0; j < 9; j++) { volatile float a = v[i] * 2, b = 2 * v[j]; float c = a - b, r = twice_f32(v[i], v[j]), d = a, e = twice1_f32(v[i]); uint32_t g, h; if (c != c) h = 0x7fc00000u; else memcpy(&h, &c, sizeof h); memcpy(&g, &r, sizeof g); eq("twice_f32", i * 9 + j, g, h); if (d != d) h = 0x7fc00000u; else memcpy(&h, &d, sizeof h); memcpy(&g, &e, sizeof g); eq("twice1_f32", i, g, h); } }
    { static const double v[] = {0, -0.0, 1.5, -3, 1e-320, 1.7e308, INFINITY, -INFINITY, NAN};
      for (int i = 0; i < 9; i++) for (int j = 0; j < 9; j++) { volatile double a = v[i] * 2, b = 2 * v[j]; double c = a - b, r = twice_f64(v[i], v[j]), d = a, e = twice1_f64(v[i]); uint64_t g, h; if (c != c) h = 0x7ff8000000000000u; else memcpy(&h, &c, sizeof h); memcpy(&g, &r, sizeof g); eq("twice_f64", i * 9 + j, g, h); if (d != d) h = 0x7ff8000000000000u; else memcpy(&h, &d, sizeof h); memcpy(&g, &e, sizeof g); eq("twice1_f64", i, g, h); } }
    for (int n = 0; n < 200; n++) { uint8_t a[200]; for (int i = 0; i < 200; i++) a[i] = (uint8_t)rnd(); uint64_t o = 0; uint32_t st = 0;
      for (int i = 0; i < n; i++) { unsigned k = st / 3; if ((a[i] & 3) == k % 4) st = (k + 1) % 6 * 3; o = o * 5 + st; } eq("state_switch", n, (uint64_t)state_switch(a, n), o); }
    for (int n = 0; n < 200; n++) { uint8_t a[200]; for (int i = 0; i < 200; i++) a[i] = (uint8_t)rnd(); uint64_t o = 0; uint32_t st = 0;
      for (int i = 0; i < n; i++) { unsigned k = st / 3; if ((a[i] & 3) == k % 4) st = (k + 1) % 3 * 3; o = o * 5 + st; } eq("state_chain", n, (uint64_t)state_chain(a, n), o); }
    printf("index_fold: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
