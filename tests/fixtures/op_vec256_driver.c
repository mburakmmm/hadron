/* Oracle for tests/fixtures/op_vec256.hir (P6.T1): 256-bit reductions (ymm with AVX2, halves without). */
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

void red256_i8(const void *, void *);
void red256_add_i8(const void *, void *);
void red256_mul_i8(const void *, void *);
void red256_and_i8(const void *, void *);
void red256_or_i8(const void *, void *);
void red256_xor_i8(const void *, void *);
void red256_mins_i8(const void *, void *);
void red256_minu_i8(const void *, void *);
void red256_maxs_i8(const void *, void *);
void red256_maxu_i8(const void *, void *);
void red256_i16(const void *, void *);
void red256_add_i16(const void *, void *);
void red256_mul_i16(const void *, void *);
void red256_and_i16(const void *, void *);
void red256_or_i16(const void *, void *);
void red256_xor_i16(const void *, void *);
void red256_mins_i16(const void *, void *);
void red256_minu_i16(const void *, void *);
void red256_maxs_i16(const void *, void *);
void red256_maxu_i16(const void *, void *);
void red256_i32(const void *, void *);
void red256_add_i32(const void *, void *);
void red256_mul_i32(const void *, void *);
void red256_and_i32(const void *, void *);
void red256_or_i32(const void *, void *);
void red256_xor_i32(const void *, void *);
void red256_mins_i32(const void *, void *);
void red256_minu_i32(const void *, void *);
void red256_maxs_i32(const void *, void *);
void red256_maxu_i32(const void *, void *);
void red256_i64(const void *, void *);
void red256_add_i64(const void *, void *);
void red256_mul_i64(const void *, void *);
void red256_and_i64(const void *, void *);
void red256_or_i64(const void *, void *);
void red256_xor_i64(const void *, void *);
void red256_mins_i64(const void *, void *);
void red256_minu_i64(const void *, void *);
void red256_maxs_i64(const void *, void *);
void red256_maxu_i64(const void *, void *);
void red256_fadd_f32(const void *, void *);
void red256_fmul_f32(const void *, void *);
void red256_fmin_f32(const void *, void *);
void red256_fmax_f32(const void *, void *);
void red256_fadd_f64(const void *, void *);
void red256_fmul_f64(const void *, void *);
void red256_fmin_f64(const void *, void *);
void red256_fmax_f64(const void *, void *);

int main(void) {
    for (int r = 0; r < 600; r++) {
        uint8_t x[32], g[9], one[9], w[9]; unsigned char raw[32 + 1], *q = raw + (r & 1);
        const uint8_t e[] = { 0, 1, 2, (uint8_t)-1, (uint8_t)-2, (uint8_t)1 << 7, (uint8_t)(((uint8_t)1 << 7) - 1), 3 };
        for (int i = 0; i < 32; i++) x[i] = r < 32 ? (uint8_t)(i == r ? 1 : 0) : r < 2 * 32 ? (uint8_t)(i == r - 32 ? -2 : -1) : r < 300 ? e[rnd() & 7] : (uint8_t)rnd() | (uint8_t)(r & 1);
        memcpy(q, x, 32); red256_i8(q, g);
        red256_add_i8(q, &one[0]);
        red256_mul_i8(q, &one[1]);
        red256_and_i8(q, &one[2]);
        red256_or_i8(q, &one[3]);
        red256_xor_i8(q, &one[4]);
        red256_mins_i8(q, &one[5]);
        red256_minu_i8(q, &one[6]);
        red256_maxs_i8(q, &one[7]);
        red256_maxu_i8(q, &one[8]);
        for (int k = 0; k < 9; k++) w[k] = x[0];
        for (int i = 1; i < 32; i++) {
            w[0] = (uint8_t)(w[0] + x[i]); w[1] = (uint8_t)((uint64_t)w[1] * x[i]); w[2] &= x[i]; w[3] |= x[i]; w[4] ^= x[i];
            if ((int8_t)x[i] < (int8_t)w[5]) w[5] = x[i];
            if (x[i] < w[6]) w[6] = x[i];
            if ((int8_t)x[i] > (int8_t)w[7]) w[7] = x[i];
            if (x[i] > w[8]) w[8] = x[i];
        }
        static const char *const nm[] = { "reduce.add.vec<32, i8>", "reduce.mul.vec<32, i8>", "reduce.and.vec<32, i8>", "reduce.or.vec<32, i8>", "reduce.xor.vec<32, i8>", "reduce.min.s.vec<32, i8>", "reduce.min.u.vec<32, i8>", "reduce.max.s.vec<32, i8>", "reduce.max.u.vec<32, i8>" };
        for (int k = 0; k < 9; k++) { expect(nm[k], (uint64_t)r, 0, g[k], w[k]); expect(nm[k], (uint64_t)r, 1, one[k], w[k]); }
    }
    for (int r = 0; r < 600; r++) {
        uint16_t x[16], g[9], one[9], w[9]; unsigned char raw[32 + 1], *q = raw + (r & 1);
        const uint16_t e[] = { 0, 1, 2, (uint16_t)-1, (uint16_t)-2, (uint16_t)1 << 15, (uint16_t)(((uint16_t)1 << 15) - 1), 3 };
        for (int i = 0; i < 16; i++) x[i] = r < 16 ? (uint16_t)(i == r ? 1 : 0) : r < 2 * 16 ? (uint16_t)(i == r - 16 ? -2 : -1) : r < 300 ? e[rnd() & 7] : (uint16_t)rnd() | (uint16_t)(r & 1);
        memcpy(q, x, 32); red256_i16(q, g);
        red256_add_i16(q, &one[0]);
        red256_mul_i16(q, &one[1]);
        red256_and_i16(q, &one[2]);
        red256_or_i16(q, &one[3]);
        red256_xor_i16(q, &one[4]);
        red256_mins_i16(q, &one[5]);
        red256_minu_i16(q, &one[6]);
        red256_maxs_i16(q, &one[7]);
        red256_maxu_i16(q, &one[8]);
        for (int k = 0; k < 9; k++) w[k] = x[0];
        for (int i = 1; i < 16; i++) {
            w[0] = (uint16_t)(w[0] + x[i]); w[1] = (uint16_t)((uint64_t)w[1] * x[i]); w[2] &= x[i]; w[3] |= x[i]; w[4] ^= x[i];
            if ((int16_t)x[i] < (int16_t)w[5]) w[5] = x[i];
            if (x[i] < w[6]) w[6] = x[i];
            if ((int16_t)x[i] > (int16_t)w[7]) w[7] = x[i];
            if (x[i] > w[8]) w[8] = x[i];
        }
        static const char *const nm[] = { "reduce.add.vec<16, i16>", "reduce.mul.vec<16, i16>", "reduce.and.vec<16, i16>", "reduce.or.vec<16, i16>", "reduce.xor.vec<16, i16>", "reduce.min.s.vec<16, i16>", "reduce.min.u.vec<16, i16>", "reduce.max.s.vec<16, i16>", "reduce.max.u.vec<16, i16>" };
        for (int k = 0; k < 9; k++) { expect(nm[k], (uint64_t)r, 0, g[k], w[k]); expect(nm[k], (uint64_t)r, 1, one[k], w[k]); }
    }
    for (int r = 0; r < 600; r++) {
        uint32_t x[8], g[9], one[9], w[9]; unsigned char raw[32 + 1], *q = raw + (r & 1);
        const uint32_t e[] = { 0, 1, 2, (uint32_t)-1, (uint32_t)-2, (uint32_t)1 << 31, (uint32_t)(((uint32_t)1 << 31) - 1), 3 };
        for (int i = 0; i < 8; i++) x[i] = r < 8 ? (uint32_t)(i == r ? 1 : 0) : r < 2 * 8 ? (uint32_t)(i == r - 8 ? -2 : -1) : r < 300 ? e[rnd() & 7] : (uint32_t)rnd() | (uint32_t)(r & 1);
        memcpy(q, x, 32); red256_i32(q, g);
        red256_add_i32(q, &one[0]);
        red256_mul_i32(q, &one[1]);
        red256_and_i32(q, &one[2]);
        red256_or_i32(q, &one[3]);
        red256_xor_i32(q, &one[4]);
        red256_mins_i32(q, &one[5]);
        red256_minu_i32(q, &one[6]);
        red256_maxs_i32(q, &one[7]);
        red256_maxu_i32(q, &one[8]);
        for (int k = 0; k < 9; k++) w[k] = x[0];
        for (int i = 1; i < 8; i++) {
            w[0] = (uint32_t)(w[0] + x[i]); w[1] = (uint32_t)((uint64_t)w[1] * x[i]); w[2] &= x[i]; w[3] |= x[i]; w[4] ^= x[i];
            if ((int32_t)x[i] < (int32_t)w[5]) w[5] = x[i];
            if (x[i] < w[6]) w[6] = x[i];
            if ((int32_t)x[i] > (int32_t)w[7]) w[7] = x[i];
            if (x[i] > w[8]) w[8] = x[i];
        }
        static const char *const nm[] = { "reduce.add.vec<8, i32>", "reduce.mul.vec<8, i32>", "reduce.and.vec<8, i32>", "reduce.or.vec<8, i32>", "reduce.xor.vec<8, i32>", "reduce.min.s.vec<8, i32>", "reduce.min.u.vec<8, i32>", "reduce.max.s.vec<8, i32>", "reduce.max.u.vec<8, i32>" };
        for (int k = 0; k < 9; k++) { expect(nm[k], (uint64_t)r, 0, g[k], w[k]); expect(nm[k], (uint64_t)r, 1, one[k], w[k]); }
    }
    for (int r = 0; r < 600; r++) {
        uint64_t x[4], g[9], one[9], w[9]; unsigned char raw[32 + 1], *q = raw + (r & 1);
        const uint64_t e[] = { 0, 1, 2, (uint64_t)-1, (uint64_t)-2, (uint64_t)1 << 63, (uint64_t)(((uint64_t)1 << 63) - 1), 3 };
        for (int i = 0; i < 4; i++) x[i] = r < 4 ? (uint64_t)(i == r ? 1 : 0) : r < 2 * 4 ? (uint64_t)(i == r - 4 ? -2 : -1) : r < 300 ? e[rnd() & 7] : (uint64_t)rnd() | (uint64_t)(r & 1);
        memcpy(q, x, 32); red256_i64(q, g);
        red256_add_i64(q, &one[0]);
        red256_mul_i64(q, &one[1]);
        red256_and_i64(q, &one[2]);
        red256_or_i64(q, &one[3]);
        red256_xor_i64(q, &one[4]);
        red256_mins_i64(q, &one[5]);
        red256_minu_i64(q, &one[6]);
        red256_maxs_i64(q, &one[7]);
        red256_maxu_i64(q, &one[8]);
        for (int k = 0; k < 9; k++) w[k] = x[0];
        for (int i = 1; i < 4; i++) {
            w[0] = (uint64_t)(w[0] + x[i]); w[1] = (uint64_t)((uint64_t)w[1] * x[i]); w[2] &= x[i]; w[3] |= x[i]; w[4] ^= x[i];
            if ((int64_t)x[i] < (int64_t)w[5]) w[5] = x[i];
            if (x[i] < w[6]) w[6] = x[i];
            if ((int64_t)x[i] > (int64_t)w[7]) w[7] = x[i];
            if (x[i] > w[8]) w[8] = x[i];
        }
        static const char *const nm[] = { "reduce.add.vec<4, i64>", "reduce.mul.vec<4, i64>", "reduce.and.vec<4, i64>", "reduce.or.vec<4, i64>", "reduce.xor.vec<4, i64>", "reduce.min.s.vec<4, i64>", "reduce.min.u.vec<4, i64>", "reduce.max.s.vec<4, i64>", "reduce.max.u.vec<4, i64>" };
        for (int k = 0; k < 9; k++) { expect(nm[k], (uint64_t)r, 0, g[k], w[k]); expect(nm[k], (uint64_t)r, 1, one[k], w[k]); }
    }
    for (int r = 0; r < 1500; r++) {
        uint32_t x[8], g[4]; float s, p; int nan = 0;
        /* Mixed magnitudes make every other association visible; some rounds use the special values. */
        for (int i = 0; i < 8; i++) { x[i] = r % 3 == 0 ? E32[rnd() % LEN(E32)] : (uint32_t)b32((float)ldexp((double)((int64_t)rnd() >> 11), (int)(rnd() % 60) - 70)); if (f32_of(x[i]) != f32_of(x[i])) nan = 1; }
        uint32_t lo = x[0], hi = x[0]; s = p = f32_of(x[0]);
        for (int i = 1; i < 8; i++) {
            float v = f32_of(x[i]); s = s + v; p = p * v;
            if (v < f32_of(lo)) lo = x[i]; else if (v == f32_of(lo)) lo |= x[i];
            if (v > f32_of(hi)) hi = x[i]; else if (v == f32_of(hi)) hi &= x[i];
        }
        red256_fadd_f32(x, &g[0]);
        red256_fmul_f32(x, &g[1]);
        red256_fmin_f32(x, &g[2]);
        red256_fmax_f32(x, &g[3]);
        expect("reduce.fadd.vec<8, f32>", (uint64_t)r, 0, g[0], b32(s)); expect("reduce.fmul.vec<8, f32>", (uint64_t)r, 0, g[1], b32(p));
        expect("reduce.fmin.vec<8, f32>", (uint64_t)r, 0, g[2], nan ? b32(NAN) : lo); expect("reduce.fmax.vec<8, f32>", (uint64_t)r, 0, g[3], nan ? b32(NAN) : hi);
    }
    for (int r = 0; r < 1500; r++) {
        uint64_t x[4], g[4]; double s, p; int nan = 0;
        /* Mixed magnitudes make every other association visible; some rounds use the special values. */
        for (int i = 0; i < 4; i++) { x[i] = r % 3 == 0 ? E64[rnd() % LEN(E64)] : (uint64_t)b64((double)ldexp((double)((int64_t)rnd() >> 11), (int)(rnd() % 60) - 70)); if (f64_of(x[i]) != f64_of(x[i])) nan = 1; }
        uint64_t lo = x[0], hi = x[0]; s = p = f64_of(x[0]);
        for (int i = 1; i < 4; i++) {
            double v = f64_of(x[i]); s = s + v; p = p * v;
            if (v < f64_of(lo)) lo = x[i]; else if (v == f64_of(lo)) lo |= x[i];
            if (v > f64_of(hi)) hi = x[i]; else if (v == f64_of(hi)) hi &= x[i];
        }
        red256_fadd_f64(x, &g[0]);
        red256_fmul_f64(x, &g[1]);
        red256_fmin_f64(x, &g[2]);
        red256_fmax_f64(x, &g[3]);
        expect("reduce.fadd.vec<4, f64>", (uint64_t)r, 0, g[0], b64(s)); expect("reduce.fmul.vec<4, f64>", (uint64_t)r, 0, g[1], b64(p));
        expect("reduce.fmin.vec<4, f64>", (uint64_t)r, 0, g[2], nan ? b64(NAN) : lo); expect("reduce.fmax.vec<4, f64>", (uint64_t)r, 0, g[3], nan ? b64(NAN) : hi);
    }
    printf("op_vec256: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
