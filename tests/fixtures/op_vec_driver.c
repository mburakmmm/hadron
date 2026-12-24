/* Oracle for tests/fixtures/op_vec.hir (P6.T1): 128-bit integer, strict FP and mask reductions, and single lanes, every lane type. */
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

void red128_i8(const void *, void *);
void red128_add_i8(const void *, void *);
void red128_mul_i8(const void *, void *);
void red128_and_i8(const void *, void *);
void red128_or_i8(const void *, void *);
void red128_xor_i8(const void *, void *);
void red128_mins_i8(const void *, void *);
void red128_minu_i8(const void *, void *);
void red128_maxs_i8(const void *, void *);
void red128_maxu_i8(const void *, void *);
void red128_i16(const void *, void *);
void red128_add_i16(const void *, void *);
void red128_mul_i16(const void *, void *);
void red128_and_i16(const void *, void *);
void red128_or_i16(const void *, void *);
void red128_xor_i16(const void *, void *);
void red128_mins_i16(const void *, void *);
void red128_minu_i16(const void *, void *);
void red128_maxs_i16(const void *, void *);
void red128_maxu_i16(const void *, void *);
void red128_i32(const void *, void *);
void red128_add_i32(const void *, void *);
void red128_mul_i32(const void *, void *);
void red128_and_i32(const void *, void *);
void red128_or_i32(const void *, void *);
void red128_xor_i32(const void *, void *);
void red128_mins_i32(const void *, void *);
void red128_minu_i32(const void *, void *);
void red128_maxs_i32(const void *, void *);
void red128_maxu_i32(const void *, void *);
void red128_i64(const void *, void *);
void red128_add_i64(const void *, void *);
void red128_mul_i64(const void *, void *);
void red128_and_i64(const void *, void *);
void red128_or_i64(const void *, void *);
void red128_xor_i64(const void *, void *);
void red128_mins_i64(const void *, void *);
void red128_minu_i64(const void *, void *);
void red128_maxs_i64(const void *, void *);
void red128_maxu_i64(const void *, void *);
void red128_fadd_f32(const void *, void *);
void red128_fmul_f32(const void *, void *);
void red128_fmin_f32(const void *, void *);
void red128_fmax_f32(const void *, void *);
void red128_fadd_f64(const void *, void *);
void red128_fmul_f64(const void *, void *);
void red128_fmin_f64(const void *, void *);
void red128_fmax_f64(const void *, void *);
int32_t red_any_i8(const void *, const void *);
int32_t red_all_i8(const void *, const void *);
int32_t red_any_i16(const void *, const void *);
int32_t red_all_i16(const void *, const void *);
int32_t red_any_i32(const void *, const void *);
int32_t red_all_i32(const void *, const void *);
int32_t red_any_i64(const void *, const void *);
int32_t red_all_i64(const void *, const void *);
void lanes_i8(const void *, const void *, void *);
void lanes_i16(const void *, const void *, void *);
void lanes_i32(const void *, const void *, void *);
void lanes_i64(const void *, const void *, void *);
void lanes_f32(const void *, const void *, void *);
void lanes_f64(const void *, const void *, void *);

int main(void) {
    for (int r = 0; r < 600; r++) {
        uint8_t x[16], g[9], one[9], w[9]; unsigned char raw[16 + 1], *q = raw + (r & 1);
        const uint8_t e[] = { 0, 1, 2, (uint8_t)-1, (uint8_t)-2, (uint8_t)1 << 7, (uint8_t)(((uint8_t)1 << 7) - 1), 3 };
        for (int i = 0; i < 16; i++) x[i] = r < 16 ? (uint8_t)(i == r ? 1 : 0) : r < 2 * 16 ? (uint8_t)(i == r - 16 ? -2 : -1) : r < 300 ? e[rnd() & 7] : (uint8_t)rnd() | (uint8_t)(r & 1);
        memcpy(q, x, 16); red128_i8(q, g);
        red128_add_i8(q, &one[0]);
        red128_mul_i8(q, &one[1]);
        red128_and_i8(q, &one[2]);
        red128_or_i8(q, &one[3]);
        red128_xor_i8(q, &one[4]);
        red128_mins_i8(q, &one[5]);
        red128_minu_i8(q, &one[6]);
        red128_maxs_i8(q, &one[7]);
        red128_maxu_i8(q, &one[8]);
        for (int k = 0; k < 9; k++) w[k] = x[0];
        for (int i = 1; i < 16; i++) {
            w[0] = (uint8_t)(w[0] + x[i]); w[1] = (uint8_t)((uint64_t)w[1] * x[i]); w[2] &= x[i]; w[3] |= x[i]; w[4] ^= x[i];
            if ((int8_t)x[i] < (int8_t)w[5]) w[5] = x[i];
            if (x[i] < w[6]) w[6] = x[i];
            if ((int8_t)x[i] > (int8_t)w[7]) w[7] = x[i];
            if (x[i] > w[8]) w[8] = x[i];
        }
        static const char *const nm[] = { "reduce.add.vec<16, i8>", "reduce.mul.vec<16, i8>", "reduce.and.vec<16, i8>", "reduce.or.vec<16, i8>", "reduce.xor.vec<16, i8>", "reduce.min.s.vec<16, i8>", "reduce.min.u.vec<16, i8>", "reduce.max.s.vec<16, i8>", "reduce.max.u.vec<16, i8>" };
        for (int k = 0; k < 9; k++) { expect(nm[k], (uint64_t)r, 0, g[k], w[k]); expect(nm[k], (uint64_t)r, 1, one[k], w[k]); }
    }
    for (int r = 0; r < 600; r++) {
        uint16_t x[8], g[9], one[9], w[9]; unsigned char raw[16 + 1], *q = raw + (r & 1);
        const uint16_t e[] = { 0, 1, 2, (uint16_t)-1, (uint16_t)-2, (uint16_t)1 << 15, (uint16_t)(((uint16_t)1 << 15) - 1), 3 };
        for (int i = 0; i < 8; i++) x[i] = r < 8 ? (uint16_t)(i == r ? 1 : 0) : r < 2 * 8 ? (uint16_t)(i == r - 8 ? -2 : -1) : r < 300 ? e[rnd() & 7] : (uint16_t)rnd() | (uint16_t)(r & 1);
        memcpy(q, x, 16); red128_i16(q, g);
        red128_add_i16(q, &one[0]);
        red128_mul_i16(q, &one[1]);
        red128_and_i16(q, &one[2]);
        red128_or_i16(q, &one[3]);
        red128_xor_i16(q, &one[4]);
        red128_mins_i16(q, &one[5]);
        red128_minu_i16(q, &one[6]);
        red128_maxs_i16(q, &one[7]);
        red128_maxu_i16(q, &one[8]);
        for (int k = 0; k < 9; k++) w[k] = x[0];
        for (int i = 1; i < 8; i++) {
            w[0] = (uint16_t)(w[0] + x[i]); w[1] = (uint16_t)((uint64_t)w[1] * x[i]); w[2] &= x[i]; w[3] |= x[i]; w[4] ^= x[i];
            if ((int16_t)x[i] < (int16_t)w[5]) w[5] = x[i];
            if (x[i] < w[6]) w[6] = x[i];
            if ((int16_t)x[i] > (int16_t)w[7]) w[7] = x[i];
            if (x[i] > w[8]) w[8] = x[i];
        }
        static const char *const nm[] = { "reduce.add.vec<8, i16>", "reduce.mul.vec<8, i16>", "reduce.and.vec<8, i16>", "reduce.or.vec<8, i16>", "reduce.xor.vec<8, i16>", "reduce.min.s.vec<8, i16>", "reduce.min.u.vec<8, i16>", "reduce.max.s.vec<8, i16>", "reduce.max.u.vec<8, i16>" };
        for (int k = 0; k < 9; k++) { expect(nm[k], (uint64_t)r, 0, g[k], w[k]); expect(nm[k], (uint64_t)r, 1, one[k], w[k]); }
    }
    for (int r = 0; r < 600; r++) {
        uint32_t x[4], g[9], one[9], w[9]; unsigned char raw[16 + 1], *q = raw + (r & 1);
        const uint32_t e[] = { 0, 1, 2, (uint32_t)-1, (uint32_t)-2, (uint32_t)1 << 31, (uint32_t)(((uint32_t)1 << 31) - 1), 3 };
        for (int i = 0; i < 4; i++) x[i] = r < 4 ? (uint32_t)(i == r ? 1 : 0) : r < 2 * 4 ? (uint32_t)(i == r - 4 ? -2 : -1) : r < 300 ? e[rnd() & 7] : (uint32_t)rnd() | (uint32_t)(r & 1);
        memcpy(q, x, 16); red128_i32(q, g);
        red128_add_i32(q, &one[0]);
        red128_mul_i32(q, &one[1]);
        red128_and_i32(q, &one[2]);
        red128_or_i32(q, &one[3]);
        red128_xor_i32(q, &one[4]);
        red128_mins_i32(q, &one[5]);
        red128_minu_i32(q, &one[6]);
        red128_maxs_i32(q, &one[7]);
        red128_maxu_i32(q, &one[8]);
        for (int k = 0; k < 9; k++) w[k] = x[0];
        for (int i = 1; i < 4; i++) {
            w[0] = (uint32_t)(w[0] + x[i]); w[1] = (uint32_t)((uint64_t)w[1] * x[i]); w[2] &= x[i]; w[3] |= x[i]; w[4] ^= x[i];
            if ((int32_t)x[i] < (int32_t)w[5]) w[5] = x[i];
            if (x[i] < w[6]) w[6] = x[i];
            if ((int32_t)x[i] > (int32_t)w[7]) w[7] = x[i];
            if (x[i] > w[8]) w[8] = x[i];
        }
        static const char *const nm[] = { "reduce.add.vec<4, i32>", "reduce.mul.vec<4, i32>", "reduce.and.vec<4, i32>", "reduce.or.vec<4, i32>", "reduce.xor.vec<4, i32>", "reduce.min.s.vec<4, i32>", "reduce.min.u.vec<4, i32>", "reduce.max.s.vec<4, i32>", "reduce.max.u.vec<4, i32>" };
        for (int k = 0; k < 9; k++) { expect(nm[k], (uint64_t)r, 0, g[k], w[k]); expect(nm[k], (uint64_t)r, 1, one[k], w[k]); }
    }
    for (int r = 0; r < 600; r++) {
        uint64_t x[2], g[9], one[9], w[9]; unsigned char raw[16 + 1], *q = raw + (r & 1);
        const uint64_t e[] = { 0, 1, 2, (uint64_t)-1, (uint64_t)-2, (uint64_t)1 << 63, (uint64_t)(((uint64_t)1 << 63) - 1), 3 };
        for (int i = 0; i < 2; i++) x[i] = r < 2 ? (uint64_t)(i == r ? 1 : 0) : r < 2 * 2 ? (uint64_t)(i == r - 2 ? -2 : -1) : r < 300 ? e[rnd() & 7] : (uint64_t)rnd() | (uint64_t)(r & 1);
        memcpy(q, x, 16); red128_i64(q, g);
        red128_add_i64(q, &one[0]);
        red128_mul_i64(q, &one[1]);
        red128_and_i64(q, &one[2]);
        red128_or_i64(q, &one[3]);
        red128_xor_i64(q, &one[4]);
        red128_mins_i64(q, &one[5]);
        red128_minu_i64(q, &one[6]);
        red128_maxs_i64(q, &one[7]);
        red128_maxu_i64(q, &one[8]);
        for (int k = 0; k < 9; k++) w[k] = x[0];
        for (int i = 1; i < 2; i++) {
            w[0] = (uint64_t)(w[0] + x[i]); w[1] = (uint64_t)((uint64_t)w[1] * x[i]); w[2] &= x[i]; w[3] |= x[i]; w[4] ^= x[i];
            if ((int64_t)x[i] < (int64_t)w[5]) w[5] = x[i];
            if (x[i] < w[6]) w[6] = x[i];
            if ((int64_t)x[i] > (int64_t)w[7]) w[7] = x[i];
            if (x[i] > w[8]) w[8] = x[i];
        }
        static const char *const nm[] = { "reduce.add.vec<2, i64>", "reduce.mul.vec<2, i64>", "reduce.and.vec<2, i64>", "reduce.or.vec<2, i64>", "reduce.xor.vec<2, i64>", "reduce.min.s.vec<2, i64>", "reduce.min.u.vec<2, i64>", "reduce.max.s.vec<2, i64>", "reduce.max.u.vec<2, i64>" };
        for (int k = 0; k < 9; k++) { expect(nm[k], (uint64_t)r, 0, g[k], w[k]); expect(nm[k], (uint64_t)r, 1, one[k], w[k]); }
    }
    for (int r = 0; r < 1500; r++) {
        uint32_t x[4], g[4]; float s, p; int nan = 0;
        /* Mixed magnitudes make every other association visible; some rounds use the special values. */
        for (int i = 0; i < 4; i++) { x[i] = r % 3 == 0 ? E32[rnd() % LEN(E32)] : (uint32_t)b32((float)ldexp((double)((int64_t)rnd() >> 11), (int)(rnd() % 60) - 70)); if (f32_of(x[i]) != f32_of(x[i])) nan = 1; }
        uint32_t lo = x[0], hi = x[0]; s = p = f32_of(x[0]);
        for (int i = 1; i < 4; i++) {
            float v = f32_of(x[i]); s = s + v; p = p * v;
            if (v < f32_of(lo)) lo = x[i]; else if (v == f32_of(lo)) lo |= x[i];
            if (v > f32_of(hi)) hi = x[i]; else if (v == f32_of(hi)) hi &= x[i];
        }
        red128_fadd_f32(x, &g[0]);
        red128_fmul_f32(x, &g[1]);
        red128_fmin_f32(x, &g[2]);
        red128_fmax_f32(x, &g[3]);
        expect("reduce.fadd.vec<4, f32>", (uint64_t)r, 0, g[0], b32(s)); expect("reduce.fmul.vec<4, f32>", (uint64_t)r, 0, g[1], b32(p));
        expect("reduce.fmin.vec<4, f32>", (uint64_t)r, 0, g[2], nan ? b32(NAN) : lo); expect("reduce.fmax.vec<4, f32>", (uint64_t)r, 0, g[3], nan ? b32(NAN) : hi);
    }
    for (int r = 0; r < 1500; r++) {
        uint64_t x[2], g[4]; double s, p; int nan = 0;
        /* Mixed magnitudes make every other association visible; some rounds use the special values. */
        for (int i = 0; i < 2; i++) { x[i] = r % 3 == 0 ? E64[rnd() % LEN(E64)] : (uint64_t)b64((double)ldexp((double)((int64_t)rnd() >> 11), (int)(rnd() % 60) - 70)); if (f64_of(x[i]) != f64_of(x[i])) nan = 1; }
        uint64_t lo = x[0], hi = x[0]; s = p = f64_of(x[0]);
        for (int i = 1; i < 2; i++) {
            double v = f64_of(x[i]); s = s + v; p = p * v;
            if (v < f64_of(lo)) lo = x[i]; else if (v == f64_of(lo)) lo |= x[i];
            if (v > f64_of(hi)) hi = x[i]; else if (v == f64_of(hi)) hi &= x[i];
        }
        red128_fadd_f64(x, &g[0]);
        red128_fmul_f64(x, &g[1]);
        red128_fmin_f64(x, &g[2]);
        red128_fmax_f64(x, &g[3]);
        expect("reduce.fadd.vec<2, f64>", (uint64_t)r, 0, g[0], b64(s)); expect("reduce.fmul.vec<2, f64>", (uint64_t)r, 0, g[1], b64(p));
        expect("reduce.fmin.vec<2, f64>", (uint64_t)r, 0, g[2], nan ? b64(NAN) : lo); expect("reduce.fmax.vec<2, f64>", (uint64_t)r, 0, g[3], nan ? b64(NAN) : hi);
    }
    for (int r = 0; r < 400; r++) {
        int8_t x[16], y[16]; int any = 0, all = 1;
        for (int i = 0; i < 16; i++) { int t = r < 16 ? i == r : r < 2 * 16 ? i != r - 16 : r == 2 * 16 ? 0 : r == 2 * 16 + 1 ? 1 : (int)(rnd() & 1); y[i] = (int8_t)rnd(); x[i] = (int8_t)rnd(); if ((x[i] < y[i]) != t) { int8_t s = x[i]; x[i] = y[i]; y[i] = s; } if ((x[i] < y[i]) != t) { x[i] = 0; y[i] = 1; } any |= x[i] < y[i]; all &= x[i] < y[i]; }
        expect("reduce.any.vec<16, i8>", (uint64_t)r, 0, (uint32_t)red_any_i8(x, y), any ? 7 : 0); expect("reduce.all.vec<16, i8>", (uint64_t)r, 0, (uint32_t)red_all_i8(x, y), all ? 7 : 0);
    }
    for (int r = 0; r < 400; r++) {
        int16_t x[8], y[8]; int any = 0, all = 1;
        for (int i = 0; i < 8; i++) { int t = r < 8 ? i == r : r < 2 * 8 ? i != r - 8 : r == 2 * 8 ? 0 : r == 2 * 8 + 1 ? 1 : (int)(rnd() & 1); y[i] = (int16_t)rnd(); x[i] = (int16_t)rnd(); if ((x[i] < y[i]) != t) { int16_t s = x[i]; x[i] = y[i]; y[i] = s; } if ((x[i] < y[i]) != t) { x[i] = 0; y[i] = 1; } any |= x[i] < y[i]; all &= x[i] < y[i]; }
        expect("reduce.any.vec<8, i16>", (uint64_t)r, 0, (uint32_t)red_any_i16(x, y), any ? 7 : 0); expect("reduce.all.vec<8, i16>", (uint64_t)r, 0, (uint32_t)red_all_i16(x, y), all ? 7 : 0);
    }
    for (int r = 0; r < 400; r++) {
        int32_t x[4], y[4]; int any = 0, all = 1;
        for (int i = 0; i < 4; i++) { int t = r < 4 ? i == r : r < 2 * 4 ? i != r - 4 : r == 2 * 4 ? 0 : r == 2 * 4 + 1 ? 1 : (int)(rnd() & 1); y[i] = (int32_t)rnd(); x[i] = (int32_t)rnd(); if ((x[i] < y[i]) != t) { int32_t s = x[i]; x[i] = y[i]; y[i] = s; } if ((x[i] < y[i]) != t) { x[i] = 0; y[i] = 1; } any |= x[i] < y[i]; all &= x[i] < y[i]; }
        expect("reduce.any.vec<4, i32>", (uint64_t)r, 0, (uint32_t)red_any_i32(x, y), any ? 7 : 0); expect("reduce.all.vec<4, i32>", (uint64_t)r, 0, (uint32_t)red_all_i32(x, y), all ? 7 : 0);
    }
    for (int r = 0; r < 400; r++) {
        int64_t x[2], y[2]; int any = 0, all = 1;
        for (int i = 0; i < 2; i++) { int t = r < 2 ? i == r : r < 2 * 2 ? i != r - 2 : r == 2 * 2 ? 0 : r == 2 * 2 + 1 ? 1 : (int)(rnd() & 1); y[i] = (int64_t)rnd(); x[i] = (int64_t)rnd(); if ((x[i] < y[i]) != t) { int64_t s = x[i]; x[i] = y[i]; y[i] = s; } if ((x[i] < y[i]) != t) { x[i] = 0; y[i] = 1; } any |= x[i] < y[i]; all &= x[i] < y[i]; }
        expect("reduce.any.vec<2, i64>", (uint64_t)r, 0, (uint32_t)red_any_i64(x, y), any ? 7 : 0); expect("reduce.all.vec<2, i64>", (uint64_t)r, 0, (uint32_t)red_all_i64(x, y), all ? 7 : 0);
    }
    for (int r = 0; r < 20; r++) {
        uint8_t x[16], s = (uint8_t)rnd(), g[272];
        for (int i = 0; i < 16; i++) x[i] = (uint8_t)rnd();
        lanes_i8(x, &s, g);
        for (int i = 0; i < 16; i++) { expect("extractlane.vec<16, i8>", (uint64_t)i, 0, g[i], x[i]); for (int k = 0; k < 16; k++) expect("insertlane.vec<16, i8>", (uint64_t)i, (uint64_t)k, g[16 * (i + 1) + k], k == i ? s : x[k]); }
    }
    for (int r = 0; r < 20; r++) {
        uint16_t x[8], s = (uint16_t)rnd(), g[72];
        for (int i = 0; i < 8; i++) x[i] = (uint16_t)rnd();
        lanes_i16(x, &s, g);
        for (int i = 0; i < 8; i++) { expect("extractlane.vec<8, i16>", (uint64_t)i, 0, g[i], x[i]); for (int k = 0; k < 8; k++) expect("insertlane.vec<8, i16>", (uint64_t)i, (uint64_t)k, g[8 * (i + 1) + k], k == i ? s : x[k]); }
    }
    for (int r = 0; r < 20; r++) {
        uint32_t x[4], s = (uint32_t)rnd(), g[20];
        for (int i = 0; i < 4; i++) x[i] = (uint32_t)rnd();
        lanes_i32(x, &s, g);
        for (int i = 0; i < 4; i++) { expect("extractlane.vec<4, i32>", (uint64_t)i, 0, g[i], x[i]); for (int k = 0; k < 4; k++) expect("insertlane.vec<4, i32>", (uint64_t)i, (uint64_t)k, g[4 * (i + 1) + k], k == i ? s : x[k]); }
    }
    for (int r = 0; r < 20; r++) {
        uint64_t x[2], s = (uint64_t)rnd(), g[6];
        for (int i = 0; i < 2; i++) x[i] = (uint64_t)rnd();
        lanes_i64(x, &s, g);
        for (int i = 0; i < 2; i++) { expect("extractlane.vec<2, i64>", (uint64_t)i, 0, g[i], x[i]); for (int k = 0; k < 2; k++) expect("insertlane.vec<2, i64>", (uint64_t)i, (uint64_t)k, g[2 * (i + 1) + k], k == i ? s : x[k]); }
    }
    for (int r = 0; r < 20; r++) {
        uint32_t x[4], s = (uint32_t)rnd(), g[20];
        for (int i = 0; i < 4; i++) x[i] = (uint32_t)rnd();
        lanes_f32(x, &s, g);
        for (int i = 0; i < 4; i++) { expect("extractlane.vec<4, f32>", (uint64_t)i, 0, g[i], x[i]); for (int k = 0; k < 4; k++) expect("insertlane.vec<4, f32>", (uint64_t)i, (uint64_t)k, g[4 * (i + 1) + k], k == i ? s : x[k]); }
    }
    for (int r = 0; r < 20; r++) {
        uint64_t x[2], s = (uint64_t)rnd(), g[6];
        for (int i = 0; i < 2; i++) x[i] = (uint64_t)rnd();
        lanes_f64(x, &s, g);
        for (int i = 0; i < 2; i++) { expect("extractlane.vec<2, f64>", (uint64_t)i, 0, g[i], x[i]); for (int k = 0; k < 2; k++) expect("insertlane.vec<2, f64>", (uint64_t)i, (uint64_t)k, g[2 * (i + 1) + k], k == i ? s : x[k]); }
    }
    printf("op_vec: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
