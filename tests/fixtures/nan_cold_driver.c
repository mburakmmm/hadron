/* P6.R2 oracle for tests/fixtures/nan_cold.hir: shared NaN tests with an out-of-line fix-up, NaN
 * bits passed through sign operations and selects, vector min/max, and stores moved behind
 * interleaved vector copies. Expected bits come from the HIR rules (HIR 5.2), not from Hadron.
 * With NAN_COLD_WIDE (nan_cold_wide_driver.c) it checks the 256-bit functions of nan_cold_wide.hir.
 * Build: cc -std=c11 -O0 -ffp-contract=off nan_cold_driver.c nan_cold.o. Exit 0 = all passed. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

void v8_f32_1(const float *, float *);
void v8_f32_2(const float *, float *);
void v8_f32_3(const float *, float *);
void v4_f64_1(const double *, double *);
void v4_f64_2(const double *, double *);
void v4_f64_3(const double *, double *);
void s_f32_1(const float *, float *);
void s_f32_2(const float *, float *);
void s_f32_3(const float *, float *);
void s_f32_10(const float *, float *);
void s_f64_1(const double *, double *);
void s_f64_2(const double *, double *);
void s_f64_3(const double *, double *);
void s_f64_10(const double *, double *);
void v4_f32_1(const float *, float *);
void v4_f32_2(const float *, float *);
void v4_f32_3(const float *, float *);
void v2_f64_1(const double *, double *);
void v2_f64_2(const double *, double *);
void v2_f64_3(const double *, double *);
void m_fmin_f32(const float *, float *);
void m_fmax_f32(const float *, float *);
void m_fmin_f64(const double *, double *);
void m_fmax_f64(const double *, double *);
void swap_loop(float, float, float, intptr_t, float *);
void transparent(float, float, float, _Bool, float *);
void neg_edge(float, float, intptr_t, float *);
void mixed(float, float, double, double, const float *, void *);
void other_block(float, float, _Bool, float *);
void same_0_0_0(float *, float, intptr_t);
void same_0_1_3(float *, float, intptr_t);
void same_4_0_0(float *, float, intptr_t);
void same_5_0_1(float *, float, intptr_t);
void same_8_0_0(float *, float, intptr_t);
void same_11_0_0(float *, float, intptr_t);
void same_15_0_0(float *, float, intptr_t);
void same_16_0_0(float *, float, intptr_t);
void same_20_0_2(float *, float, intptr_t);
void same_0_4_4(float *, float, intptr_t);
void same_0_16_0(float *, float, intptr_t);
void after_0(float *, float *, float, intptr_t);
void after_1(float *, float *, float, intptr_t);
void after_4(float *, float *, float, intptr_t);
void after_9(float *, float *, float, intptr_t);
void after_16(float *, float *, float, intptr_t);

static uint32_t fb(float f) { uint32_t b; memcpy(&b, &f, 4); return b; }
static float bf(uint32_t b) { float f; memcpy(&f, &b, 4); return f; }
static uint64_t db(double f) { uint64_t b; memcpy(&b, &f, 8); return b; }
static double bd(uint64_t b) { double f; memcpy(&f, &b, 8); return f; }
#define SGN 0x80000000u
/* canonical result of an arithmetic operation */
static float cf(float f) { return f != f ? bf(0x7fc00000u) : f; }
static double cd(double f) { return f != f ? bd(0x7ff8000000000000ull) : f; }

static long checks, fails;
static void eq(uint64_t got, uint64_t want, const char *what, int a, int b) {
    checks++;
    if (got != want && fails++ < 20) printf("FAIL %s [%d,%d]: got %016llx want %016llx\n", what, a, b, (unsigned long long)got, (unsigned long long)want);
}

/* quiet, negative, payload and signaling NaNs, infinities, zeros, numbers */
static const uint32_t S32[] = { 0x7fc00000u, 0xffc00000u, 0x7fc12345u, 0xff800001u, 0x7fa00000u, 0x7f800000u, 0xff800000u, 0u, SGN, 0x3f800000u, 0xc0490fdbu, 1u };
static const uint64_t S64[] = { 0x7ff8000000000000ull, 0xfff8000000000000ull, 0x7ff8000012345678ull, 0xfff0000000000001ull, 0x7ff4000000000000ull, 0x7ff0000000000000ull, 0xfff0000000000000ull, 0u, 0x8000000000000000ull, 0x3ff0000000000000ull, 0xc00921fb54442d18ull, 1u };
#define NS 12

/* `out[i]` is the sum of consecutive groups: group g reads in[2*g*ln .. ] and in[(2*g+1)*ln .. ]. */
#define SUMS(NAME, CT, S, FROM, BITS, CANON, LN, N) do { \
    CT in[2 * (LN) * (N)], out[(LN) * (N)]; \
    for (int pos = -1; pos < 2 * (LN) * (N); pos++) for (int pos2 = -1; pos2 < 2 * (LN) * (N); pos2++) for (int s = 0; s < NS; s++) { \
        for (int i = 0; i < 2 * (LN) * (N); i++) in[i] = (CT)(i + 1); \
        if (pos >= 0) in[pos] = FROM(S[s]); \
        if (pos2 >= 0) in[pos2] = FROM(S[(s * 5 + 1) % NS]); \
        NAME(in, out); \
        for (int g = 0; g < (N); g++) for (int l = 0; l < (LN); l++) { \
            volatile CT r = in[2 * g * (LN) + l] + in[(2 * g + 1) * (LN) + l]; \
            eq(BITS(out[g * (LN) + l]), BITS(CANON(r)), #NAME, pos, g * (LN) + l); } } } while (0)

#define MINMAX(NAME, CT, S, FROM, BITS, LN, MAX) do { \
    CT in[2 * (LN)], out[LN]; \
    for (int l = 0; l < (LN); l++) for (int s = 0; s < NS; s++) for (int t = 0; t < NS; t++) { \
        for (int i = 0; i < 2 * (LN); i++) in[i] = (CT)((i * 7) % 5); \
        in[l] = FROM(S[s]); in[(LN) + l] = FROM(S[t]); \
        NAME(in, out); \
        for (int i = 0; i < (LN); i++) { CT a = in[i], b = in[(LN) + i], r; \
            if (a != a || b != b) r = FROM(S[0]); \
            else if (a == b) r = (BITS(a) != BITS(b)) == (MAX) ? (CT)0.0 + (a == 0 ? 0 : a) : (a == 0 && BITS(a) != BITS(b) ? (CT)-0.0 : a); \
            else r = ((a < b) != (MAX)) ? a : b; \
            if (a == b && BITS(a) == BITS(b)) r = a; \
            eq(BITS(out[i]), BITS(r), #NAME, s, t); } } } while (0)

static float val(int i, int salt) { return (i * 7 + salt) % 11 == 0 ? bf(S32[(i + salt) % NS]) : (float)((i * 13 + salt) % 17) - 8.0f; }

static void same(void (*f)(float *, float, intptr_t), int st, int ld, int l2) {
    for (int n = 0; n < 70; n++) for (int salt = 0; salt < 11; salt++) {
        float a[120], b[120];
        for (int i = 0; i < 120; i++) a[i] = b[i] = val(i, salt);
        f(a, 0.5f, n);
        for (int i = 0; i < n; i++) { volatile float m = b[i + ld] * 0.5f; volatile float r = cf(m) + b[i + l2]; b[i + st] = cf(r); }
        for (int i = 0; i < 120; i++) eq(fb(a[i]), fb(b[i]), "same", st * 100 + ld, n);
    }
}
static void after(void (*f)(float *, float *, float, intptr_t), int k) {
    /* z at several distances from y, so runtime alias checks go both ways */
    for (int off = 0; off < 120; off += 17) for (int n = 0; n < 60; n += 1) {
        float a[260], b[260];
        for (int i = 0; i < 260; i++) a[i] = b[i] = val(i, off % 11);
        f(a, a + off, 0.5f, n);
        for (int i = 0; i < n; i++) { float *y = b, *z = b + off; float u = z[i]; volatile float r = u * 0.5f; y[i + k] = cf(r); volatile float w = y[i] + u; z[i] = cf(w); }
        for (int i = 0; i < 260; i++) eq(fb(a[i]), fb(b[i]), "after", k * 1000 + off, n);
    }
}
static float cs(float m, float s) { return bf((fb(m) & ~SGN) | (fb(s) & SGN)); }
static float ng(float m) { return bf(fb(m) ^ SGN); }

int main(void) {
#ifdef NAN_COLD_WIDE
    SUMS(v8_f32_1, float, S32, bf, fb, cf, 8, 1);
    SUMS(v8_f32_2, float, S32, bf, fb, cf, 8, 2);
    SUMS(v8_f32_3, float, S32, bf, fb, cf, 8, 3);
    SUMS(v4_f64_1, double, S64, bd, db, cd, 4, 1);
    SUMS(v4_f64_2, double, S64, bd, db, cd, 4, 2);
    SUMS(v4_f64_3, double, S64, bd, db, cd, 4, 3);
#else
    SUMS(s_f32_1, float, S32, bf, fb, cf, 1, 1);
    SUMS(s_f32_2, float, S32, bf, fb, cf, 1, 2);
    SUMS(s_f32_3, float, S32, bf, fb, cf, 1, 3);
    SUMS(s_f32_10, float, S32, bf, fb, cf, 1, 10);
    SUMS(s_f64_1, double, S64, bd, db, cd, 1, 1);
    SUMS(s_f64_2, double, S64, bd, db, cd, 1, 2);
    SUMS(s_f64_3, double, S64, bd, db, cd, 1, 3);
    SUMS(s_f64_10, double, S64, bd, db, cd, 1, 10);
    SUMS(v4_f32_1, float, S32, bf, fb, cf, 4, 1);
    SUMS(v4_f32_2, float, S32, bf, fb, cf, 4, 2);
    SUMS(v4_f32_3, float, S32, bf, fb, cf, 4, 3);
    SUMS(v2_f64_1, double, S64, bd, db, cd, 2, 1);
    SUMS(v2_f64_2, double, S64, bd, db, cd, 2, 2);
    SUMS(v2_f64_3, double, S64, bd, db, cd, 2, 3);
    MINMAX(m_fmin_f32, float, S32, bf, fb, 4, 0);
    MINMAX(m_fmax_f32, float, S32, bf, fb, 4, 1);
    MINMAX(m_fmin_f64, double, S64, bd, db, 2, 0);
    MINMAX(m_fmax_f64, double, S64, bd, db, 2, 1);
    for (int i = 0; i < NS; i++) for (int j = 0; j < NS; j++) for (int k = 0; k < NS; k++) {
        union { float f[8]; double d[4]; } mo;
        float mv[4] = { 1.0f, bf(S32[k]), 2.0f, bf(S32[(k + 1) % NS]) };
        mixed(bf(S32[i]), 1.0f, bd(S64[j]), 1.0, mv, &mo);
        volatile float mx = bf(S32[i]) + 1.0f; volatile double my = bd(S64[j]) + 1.0;
        eq(fb(mo.f[0]), fb(cf(mx)), "mixed f32", i, j); eq(db(mo.d[1]), db(cd(my)), "mixed f64", i, j);
        for (int l = 0; l < 4; l++) { volatile float mz = mv[l] + mv[l]; eq(fb(mo.f[4 + l]), fb(cf(mz)), "mixed vec", l, k); }
        float a = bf(S32[i]), b = bf(S32[j]), c = bf(S32[k]), o[16];
        swap_loop(a, b, c, 5, o);
        float x = a, y = b;
        for (int n = 0; n < 5; n++) { volatile float p = x + c, q = y - c; eq(fb(o[2 * n]), fb(cf(p)), "swap x", i, n); eq(fb(o[2 * n + 1]), fb(cf(q)), "swap y", j, n); x = cf(q); y = cf(p); }
        for (int s = 0; s < 2; s++) {
            transparent(a, b, c, s, o);
            volatile float m = a * b, m1 = a - b, m2 = a / b, m3 = b * c, m4 = b + c, m5 = a + c, m6 = a - c, m7 = c - a;
            volatile float r0 = ng(cf(m)) + c, r6 = (s ? cf(m6) : b) * c, r7 = cs(cf(m7), b) + b;
            eq(fb(o[0]), fb(cf(r0)), "neg through", i, j);
            eq(fb(o[1]), fb(ng(cf(m1))), "neg stored", i, j);
            eq(fb(o[2]), fb(cf(m2)) | SGN, "neg abs neg", i, j);
            eq(fb(o[3]), fb(cs(1.0f, cf(m3))), "copysign sign", j, k);
            eq(fb(o[4]), fb(cs(cf(m4), a)), "copysign magnitude", j, k);
            eq(fb(o[5]), fb(s ? cf(m5) : b), "select stored", i, k);
            eq(fb(o[6]), fb(cf(r6)), "select through", i, k);
            eq(fb(o[7]), fb(cf(r7)), "copysign through", i, k);
            other_block(a, b, s, o);
            volatile float sum = a + b, dif = a - b;
            eq(fb(o[0]), fb(cf(s ? sum : dif)), "other block", i, j);
        }
        for (int n = 0; n < 4; n++) { neg_edge(a, b, n, o); float z = a; for (int q = 0; q < n; q++) { volatile float w = z * b; z = ng(cf(w)); } eq(fb(o[0]), fb(z), "neg edge", i, n); }
    }
    same(same_0_0_0, 0, 0, 0);
    same(same_0_1_3, 0, 1, 3);
    same(same_4_0_0, 4, 0, 0);
    same(same_5_0_1, 5, 0, 1);
    same(same_8_0_0, 8, 0, 0);
    same(same_11_0_0, 11, 0, 0);
    same(same_15_0_0, 15, 0, 0);
    same(same_16_0_0, 16, 0, 0);
    same(same_20_0_2, 20, 0, 2);
    same(same_0_4_4, 0, 4, 4);
    same(same_0_16_0, 0, 16, 0);
    after(after_0, 0);
    after(after_1, 1);
    after(after_4, 4);
    after(after_9, 9);
    after(after_16, 16);
#endif
    printf("nan_cold: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
