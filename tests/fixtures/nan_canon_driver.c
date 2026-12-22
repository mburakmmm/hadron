/* HIR §5.2 NaN canonicalization oracle for tests/fixtures/nan_canon.hir.
 *
 * Expected values are derived independently in C from the HIR rules: IEEE arithmetic for
 * non-NaN results, the canonical positive quiet NaN for every NaN produced by an FP operation,
 * and unchanged bits for bit-preserving transfers. Build with strict FP (no fast-math, no
 * contraction): cc -std=c11 -O0 -ffp-contract=off nan_canon_driver.c nan_canon.o
 * Exit status 0 = all checks passed; otherwise the failing check number (also printed). */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int32_t f32_div(int32_t, int32_t);
int32_t f32_add(int32_t, int32_t);
int32_t f32_sqrt(int32_t);
int32_t f32_min(int32_t, int32_t);
int32_t f32_minnum(int32_t, int32_t);
int32_t f32_floor(int32_t);
int64_t f64_mul(int64_t, int64_t);
int64_t f32_ext(int32_t);
int32_t f64_trunc(int64_t);
int32_t f32_chain(int32_t, int32_t);
int32_t f32_negsum(int32_t, int32_t);
int32_t f32_copy(int32_t, _Bool);
void f32_store(int32_t, int32_t, float *);
void v4_add(const float *, const float *, float *);
void v2_div(const double *, const double *, double *);
void v4_copy(const float *, float *);
int32_t v4_red(const float *);
/* M05P/P3.5: canonicalization placed at block entry / through block parameters. */
int64_t f64_acc(int64_t, int64_t, intptr_t);
int32_t f32_mixed(int32_t, _Bool);
int32_t f32_litloop(intptr_t);
int32_t f32_sqrtchain(int32_t);
void v4_acc(const float *, intptr_t, float *);
void f32_hdr(int32_t, intptr_t, float *);

#define CANON32 0x7fc00000u
#define CANON64 0x7ff8000000000000ull

static float f_of(uint32_t b) { float f; memcpy(&f, &b, 4); return f; }
static double d_of(uint64_t b) { double d; memcpy(&d, &b, 8); return d; }
static uint32_t c32(float f) { uint32_t b; if (isnan(f)) return CANON32; memcpy(&b, &f, 4); return b; }
static uint64_t c64(double d) { uint64_t b; if (isnan(d)) return CANON64; memcpy(&b, &d, 8); return b; }
static uint32_t bits32(float f) { uint32_t b; memcpy(&b, &f, 4); return b; }

static float hir_fmin(float a, float b) {
    if (isnan(a) || isnan(b)) return f_of(CANON32);
    if (a == 0.0f && b == 0.0f) return signbit(a) ? a : b;
    return a < b ? a : b;
}
static float hir_fminnum(float a, float b) {
    if (isnan(a) && isnan(b)) return f_of(CANON32);
    if (isnan(a)) return b;
    if (isnan(b)) return a;
    return hir_fmin(a, b);
}

static int failures = 0;
static int check_no = 0;
static void check(uint64_t got, uint64_t want, const char *what) {
    check_no++;
    if (got != want) {
        if (failures < 20) printf("FAIL #%d %s: got 0x%llx want 0x%llx\n", check_no, what, (unsigned long long)got, (unsigned long long)want);
        failures++;
    }
}

int main(void) {
    const uint32_t in32[] = {
        0x00000000u, 0x80000000u, 0x3f800000u, 0xbf800000u, 0x7f800000u, 0xff800000u,
        0x7fc00000u, 0xffc01234u, 0x7f800001u, 0xff812345u, 0x7fffffffu, 0x40490fdbu,
    };
    const uint64_t in64[] = {
        0x0000000000000000ull, 0x8000000000000000ull, 0x3ff0000000000000ull, 0x7ff0000000000000ull,
        0xfff0000000000000ull, 0x7ff8000000000000ull, 0xfff8000000001234ull, 0x7ff0000000000001ull,
        0x400921fb54442d18ull, 0x47efffffe0000000ull,
    };
    const int n32 = (int)(sizeof in32 / sizeof in32[0]);
    const int n64 = (int)(sizeof in64 / sizeof in64[0]);

    for (int i = 0; i < n32; i++) {
        const uint32_t a = in32[i];
        const float fa = f_of(a);
        check((uint32_t)f32_sqrt((int32_t)a), c32(sqrtf(fa)), "f32_sqrt");
        check((uint32_t)f32_floor((int32_t)a), c32(floorf(fa)), "f32_floor");
        check((uint64_t)f32_ext((int32_t)a), c64((double)fa), "f32_ext");
        /* Bit-preserving transfers must keep payload and sign. */
        check((uint32_t)f32_copy((int32_t)a, 1), a, "f32_copy");
        for (int j = 0; j < n32; j++) {
            const uint32_t b = in32[j];
            const float fb = f_of(b);
            check((uint32_t)f32_div((int32_t)a, (int32_t)b), c32(fa / fb), "f32_div");
            check((uint32_t)f32_add((int32_t)a, (int32_t)b), c32(fa + fb), "f32_add");
            check((uint32_t)f32_min((int32_t)a, (int32_t)b), bits32(hir_fmin(fa, fb)), "f32_min");
            check((uint32_t)f32_minnum((int32_t)a, (int32_t)b), bits32(hir_fminnum(fa, fb)), "f32_minnum");
            check((uint32_t)f32_chain((int32_t)a, (int32_t)b), c32(fa * fb + fb), "f32_chain");
            check((uint32_t)f32_negsum((int32_t)a, (int32_t)b), c32(fa + fb) ^ 0x80000000u, "f32_negsum");
            float out2[2] = { 0.0f, 0.0f };
            f32_store((int32_t)a, (int32_t)b, out2);
            check(bits32(out2[0]), c32(fa - fb), "f32_store[0]");
            check(bits32(out2[1]), c32(fa - fb), "f32_store[1]");
        }
        /* Vector lanes: rotate the input table through the lanes. */
        float va[4], vb[4], vo[4];
        for (int l = 0; l < 4; l++) {
            va[l] = f_of(in32[(i + l) % n32]);
            vb[l] = f_of(in32[(i * 5 + l * 3) % n32]);
        }
        v4_add(va, vb, vo);
        for (int l = 0; l < 4; l++) check(bits32(vo[l]), c32(va[l] + vb[l]), "v4_add");
        v4_copy(va, vo);
        for (int l = 0; l < 4; l++) check(bits32(vo[l]), bits32(va[l]), "v4_copy");
        check((uint32_t)v4_red(va), c32(((va[0] + va[1]) + va[2]) + va[3]), "v4_red");

        /* P3.5: NaNs produced inside loops reach the observing use canonical; bit-preserved
         * inputs on other edges keep payload and sign. */
        check((uint32_t)f32_mixed((int32_t)a, 1), c32(fa + fa), "f32_mixed[add]");
        check((uint32_t)f32_mixed((int32_t)a, 0), a, "f32_mixed[copy]");
        check((uint32_t)f32_sqrtchain((int32_t)a), c32(sqrtf(fa)), "f32_sqrtchain");
        for (intptr_t n = 0; n < 4; n++) {
            v4_acc(va, n, vo);
            for (int l = 0; l < 4; l++) {
                float acc = va[l] + va[l];
                for (intptr_t k = 0; k < n; k++) acc = acc + va[l];
                check(bits32(vo[l]), c32(acc), "v4_acc");
            }
            float ho[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
            f32_hdr((int32_t)a, n, ho);
            float h = fa + fa;
            for (intptr_t k = 0; k < 4; k++) {
                check(bits32(ho[k]), k < n ? c32(h) : 0u, "f32_hdr");
                if (k < n) h = h + fa;
            }
        }
    }
    for (intptr_t n = 0; n < 4; n++) {
        /* n == 0 returns the payload literal untouched; any iteration produces a NaN. */
        check((uint32_t)f32_litloop(n), n == 0 ? 0x7fc00001u : CANON32, "f32_litloop");
    }
    for (int i = 0; i < n64; i++) {
        const uint64_t a = in64[i];
        const double da = d_of(a);
        check((uint32_t)f64_trunc((int64_t)a), c32((float)da), "f64_trunc");
        for (int j = 0; j < n64; j++) {
            const double db = d_of(in64[j]);
            check((uint64_t)f64_mul((int64_t)a, (int64_t)in64[j]), c64(da * db), "f64_mul");
            for (intptr_t n = 0; n < 3; n++) {
                double acc = 0.0;
                for (intptr_t k = 0; k < n; k++) acc = acc + da * db;
                check((uint64_t)f64_acc((int64_t)a, (int64_t)in64[j], n), c64(acc), "f64_acc");
            }
        }
        double xa[2] = { da, d_of(in64[(i + 3) % n64]) };
        double xb[2] = { d_of(in64[(i + 1) % n64]), d_of(in64[(i * 7) % n64]) };
        double xo[2];
        v2_div(xa, xb, xo);
        for (int l = 0; l < 2; l++) {
            uint64_t ob; memcpy(&ob, &xo[l], 8);
            check(ob, c64(xa[l] / xb[l]), "v2_div");
        }
    }
    printf("nan_canon: %d checks, %d failures\n", check_no, failures);
    return failures == 0 ? 0 : 1;
}
