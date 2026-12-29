/* Conversion and narrow-rotate oracle for tests/fixtures/conv_edge.hir (H02 fuzz regressions).
 *
 * Expected values are derived independently in C from HIR.md §4 conversion rules:
 * - fptosi/fptoui.saturating: truncate toward zero, then clamp; NaN = 0.
 * - fptosi/fptoui: truncate toward zero; NaN, infinity or out-of-range results trap.
 * - uitofp: unsigned source, round to nearest even (C's own conversion of uint64_t).
 * - rotl/rotr on i8/i16 rotate within the operand width, amount taken modulo the width.
 * - clz/ctz/popcnt count within the operand width (clz/ctz of zero = width).
 * - zext/sext/trunc with isize follow HIR.md's isize conversion row (identity at equal width).
 * Build with strict FP: cc -std=c11 -O0 -ffp-contract=off conv_edge_driver.c conv_edge.o
 * Exit status 0 = all checks passed; otherwise 1 (each failure is printed). */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#ifndef _WIN32
#include <sys/wait.h>
#include <unistd.h>
#endif

int64_t sat_s8(int64_t);
int64_t sat_u8(int64_t);
int64_t sat_s16(int64_t);
int64_t sat_u16(int64_t);
int64_t sat_s32(int64_t);
int64_t sat_u32(int64_t);
int64_t sat_s64(int64_t);
int64_t sat_u64(int64_t);
int64_t cvt_s32(int64_t);
int64_t cvt_u64(int64_t);
int64_t cvt_s64(int64_t);
int64_t cvtf_s32(int32_t);
int64_t cvtf_s64(int32_t);
int64_t satf_s32(int32_t);
int64_t satf_u64(int32_t);
int32_t u64_f32(int64_t);
int64_t u64_f64(int64_t);
int32_t rotl8(int32_t, int32_t);
int32_t rotr8(int32_t, int32_t);
int32_t rotl16(int32_t, int32_t);
int32_t rotr16(int32_t, int32_t);
int64_t s32_f64(int32_t);
int64_t u32_f64(int32_t);
int32_t s64_f32(int64_t);
int32_t u32_f32(int32_t);
int64_t s8_f64(int32_t);
int32_t u16_f32(int32_t);
int64_t isz_zext32(int32_t);
int64_t isz_sext32(int32_t);
int32_t isz_trunc64(int64_t);
int64_t isz_sext8(int32_t);
int64_t isz_round(int64_t);
int64_t clz8(int64_t), ctz8(int64_t), popcnt8(int64_t);
int64_t clz16(int64_t), ctz16(int64_t), popcnt16(int64_t);
int64_t clz32(int64_t), ctz32(int64_t), popcnt32(int64_t);
int64_t clz64(int64_t), ctz64(int64_t), popcnt64(int64_t);

static unsigned failures = 0;
static unsigned checks = 0;

static void check(const char *what, double in, uint64_t got, uint64_t want) {
    checks++;
    if (got != want) {
        failures++;
        printf("conv_edge mismatch: %s(%a): got 0x%llx expected 0x%llx\n", what, in, (unsigned long long)got,
               (unsigned long long)want);
    }
}

static int64_t bits_of(double d) {
    int64_t b;
    memcpy(&b, &d, sizeof b);
    return b;
}

static int32_t bits_of_f(float f) {
    int32_t b;
    memcpy(&b, &f, sizeof b);
    return b;
}

/* Reference saturating conversion. Bounds are exact powers of two in double. */
static uint64_t ref_sat(double x, int bits, int is_signed) {
    if (isnan(x)) return 0;
    if (is_signed) {
        double lo = -ldexp(1.0, bits - 1), hi = ldexp(1.0, bits - 1);
        int64_t mn = bits == 64 ? INT64_MIN : -((int64_t)1 << (bits - 1));
        int64_t mx = bits == 64 ? INT64_MAX : ((int64_t)1 << (bits - 1)) - 1;
        if (x <= lo) return (uint64_t)mn; /* truncation of (lo-1, lo] is lo itself */
        if (x >= hi) return (uint64_t)mx;
        return (uint64_t)(int64_t)x;
    }
    double hi = ldexp(1.0, bits);
    uint64_t mx = bits == 64 ? UINT64_MAX : (((uint64_t)1 << bits) - 1);
    if (x <= 0.0) return 0; /* (-1, 0] truncates to 0, below clamps to 0 */
    if (x >= hi) return mx;
    return (uint64_t)x;
}

static uint64_t sext_bits(uint64_t v, int bits) {
    if (bits == 64) return v;
    uint64_t m = (uint64_t)1 << (bits - 1);
    v &= ((uint64_t)1 << bits) - 1;
    return (v ^ m) - m;
}

static uint32_t ref_rot(uint32_t a, uint32_t b, int bits, int left) {
    uint32_t mask = (1u << bits) - 1u;
    a &= mask;
    uint32_t s = (b & mask) % (uint32_t)bits;
    if (s == 0) return a;
    return (left ? ((a << s) | (a >> (bits - s))) : ((a >> s) | (a << (bits - s)))) & mask;
}

static uint64_t ref_clz(uint64_t v, int bits) {
    v &= bits == 64 ? UINT64_MAX : (((uint64_t)1 << bits) - 1);
    uint64_t n = 0;
    for (int i = bits - 1; i >= 0 && !((v >> i) & 1); i--) n++;
    return n;
}

static uint64_t ref_ctz(uint64_t v, int bits) {
    v &= bits == 64 ? UINT64_MAX : (((uint64_t)1 << bits) - 1);
    uint64_t n = 0;
    for (int i = 0; i < bits && !((v >> i) & 1); i++) n++;
    return n;
}

static uint64_t ref_popcnt(uint64_t v, int bits) {
    v &= bits == 64 ? UINT64_MAX : (((uint64_t)1 << bits) - 1);
    uint64_t n = 0;
    for (; v != 0; v &= v - 1) n++;
    return n;
}

int main(void) {
    const double two63 = ldexp(1.0, 63), two64 = ldexp(1.0, 64);
    const double vals[] = {
        NAN, -NAN, INFINITY, -INFINITY, 0.0, -0.0, 0.5, -0.5, -0.999, -1.0, -1.5, 127.9, 128.0, -128.5, -129.0,
        255.9, 256.0, 32767.5, 32768.0, -32768.9, -32769.0, 65535.9, 65536.0, 2147483647.9, 2147483648.0,
        -2147483648.9, -2147483649.0, 4294967295.5, 4294967296.0, 9.2e18, two63, -two63, nextafter(-two63, -INFINITY),
        nextafter(two63, 0.0), two63 + 4096.0, 1.8e19, nextafter(two64, 0.0), two64, 1e300, -1e300, 4.9e-324,
    };
    const unsigned nvals = sizeof vals / sizeof vals[0];
    for (unsigned i = 0; i < nvals; i++) {
        const double x = vals[i];
        const int64_t xb = bits_of(x);
        check("sat_s8", x, (uint64_t)sat_s8(xb), sext_bits(ref_sat(x, 8, 1), 8));
        check("sat_u8", x, (uint64_t)sat_u8(xb), ref_sat(x, 8, 0));
        check("sat_s16", x, (uint64_t)sat_s16(xb), sext_bits(ref_sat(x, 16, 1), 16));
        check("sat_u16", x, (uint64_t)sat_u16(xb), ref_sat(x, 16, 0));
        check("sat_s32", x, (uint64_t)sat_s32(xb), sext_bits(ref_sat(x, 32, 1), 32));
        check("sat_u32", x, (uint64_t)sat_u32(xb), ref_sat(x, 32, 0));
        check("sat_s64", x, (uint64_t)sat_s64(xb), ref_sat(x, 64, 1));
        check("sat_u64", x, (uint64_t)sat_u64(xb), ref_sat(x, 64, 0));
        /* f32 sources: only values exactly representable in float keep the same reference. */
        const float xf = (float)x;
        if (isnan(x) || (double)xf == x) {
            check("satf_s32", x, (uint64_t)satf_s32(bits_of_f(xf)), sext_bits(ref_sat(x, 32, 1), 32));
            check("satf_u64", x, (uint64_t)satf_u64(bits_of_f(xf)), ref_sat(x, 64, 0));
        }
        /* Non-saturating conversions on in-range inputs (trapping inputs are checked below). */
        if (!isnan(x) && x > -2147483649.0 && x < 2147483648.0)
            check("cvt_s32", x, (uint64_t)cvt_s32(xb), (uint64_t)(int64_t)(int32_t)x);
        if (!isnan(x) && x > -1.0 && x < two64) check("cvt_u64", x, (uint64_t)cvt_u64(xb), (uint64_t)x);
        if (x >= -two63 && x < two63) check("cvt_s64", x, (uint64_t)cvt_s64(xb), (uint64_t)(int64_t)x);
        if (xf >= -2147483648.0f && xf < 2147483648.0f)
            check("cvtf_s32", x, (uint64_t)cvtf_s32(bits_of_f(xf)), (uint64_t)(int64_t)(int32_t)xf);
        if (xf >= -0x1p63f && xf < 0x1p63f) check("cvtf_s64", x, (uint64_t)cvtf_s64(bits_of_f(xf)), (uint64_t)(int64_t)xf);
    }

    const uint64_t ints[] = {
        0, 1, 0x7fffffffffffffffull, 0x8000000000000000ull, 0x8000000000000001ull, 0x8000000000000400ull,
        0x8000000000000401ull, 0x8000008000000000ull, 0x8000008000000001ull, 0xfffffffffffffbffull,
        0xfffffffffffffc00ull, 0xffffffffffffffffull, 0xfedcba9876543210ull, 0x345c6c18a006b8c1ull,
        0x0000000100000001ull, 0xffffff7fffffffffull, 0xc000000000000000ull, 0x8000000000000800ull,
    };
    for (unsigned i = 0; i < sizeof ints / sizeof ints[0]; i++) {
        const uint64_t v = ints[i];
        check("u64_f32", (double)v, (uint32_t)u64_f32((int64_t)v), (uint32_t)bits_of_f((float)v));
        check("u64_f64", (double)v, (uint64_t)u64_f64((int64_t)v), (uint64_t)bits_of((double)v));
    }

    /* Mixed-width int -> fp: the integer width follows the source, not the FP result (H02 AArch64 regression). */
    for (unsigned i = 0; i < sizeof ints / sizeof ints[0]; i++) {
        const uint64_t v = ints[i];
        const uint32_t lo = (uint32_t)v;
        check("s32_f64", (double)lo, (uint64_t)s32_f64((int32_t)lo), (uint64_t)bits_of((double)(int32_t)lo));
        check("u32_f64", (double)lo, (uint64_t)u32_f64((int32_t)lo), (uint64_t)bits_of((double)lo));
        check("s64_f32", (double)v, (uint32_t)s64_f32((int64_t)v), (uint32_t)bits_of_f((float)(int64_t)v));
        check("u32_f32", (double)lo, (uint32_t)u32_f32((int32_t)lo), (uint32_t)bits_of_f((float)lo));
        check("s8_f64", (double)lo, (uint64_t)s8_f64((int32_t)lo), (uint64_t)bits_of((double)(int8_t)lo));
        check("u16_f32", (double)lo, (uint32_t)u16_f32((int32_t)lo), (uint32_t)bits_of_f((float)(uint16_t)lo));
    }

    /* isize conversions (64-bit pointer targets): zext/sext into isize, trunc out, identity round trip. */
    if (sizeof(void *) == 8) {
        for (unsigned i = 0; i < sizeof ints / sizeof ints[0]; i++) {
            const uint64_t v = ints[i];
            const uint32_t lo = (uint32_t)v;
            check("isz_zext32", (double)lo, (uint64_t)isz_zext32((int32_t)lo), (uint64_t)lo);
            check("isz_sext32", (double)lo, (uint64_t)isz_sext32((int32_t)lo), (uint64_t)(int64_t)(int32_t)lo);
            check("isz_trunc64", (double)v, (uint32_t)isz_trunc64((int64_t)v), lo);
            check("isz_sext8", (double)lo, (uint64_t)isz_sext8((int32_t)lo), (uint64_t)(int64_t)(int8_t)lo);
            check("isz_round", (double)v, (uint64_t)isz_round((int64_t)v), v);
        }
    }

    const uint32_t rot_a[] = { 0x0, 0x1, 0x80, 0x81, 0xff, 0x8001, 0xc0de, 0x2ebf5174, 0xffff8000, 0x5a5a };
    const uint32_t rot_b[] = { 0, 1, 3, 7, 8, 9, 15, 16, 17, 0x81, 0xffff, 0x29f, 0xffffffff };
    for (unsigned i = 0; i < sizeof rot_a / sizeof rot_a[0]; i++) {
        for (unsigned j = 0; j < sizeof rot_b / sizeof rot_b[0]; j++) {
            const uint32_t a = rot_a[i], b = rot_b[j];
            check("rotl8", (double)a, (uint32_t)rotl8((int32_t)a, (int32_t)b), ref_rot(a, b, 8, 1));
            check("rotr8", (double)a, (uint32_t)rotr8((int32_t)a, (int32_t)b), ref_rot(a, b, 8, 0));
            check("rotl16", (double)a, (uint32_t)rotl16((int32_t)a, (int32_t)b), ref_rot(a, b, 16, 1));
            check("rotr16", (double)a, (uint32_t)rotr16((int32_t)a, (int32_t)b), ref_rot(a, b, 16, 0));
        }
    }

    /* Bit counts: baseline x86-64 has no LZCNT/TZCNT/POPCNT, so BSR/BSF/SWAR paths are exercised. */
    for (unsigned i = 0; i < sizeof ints / sizeof ints[0]; i++) {
        for (int k = 0; k < 3; k++) {
            const uint64_t v = k == 0 ? ints[i] : (k == 1 ? ints[i] >> 33 : ints[i] << 17);
            const double dv = (double)v;
            check("clz8", dv, (uint64_t)clz8((int64_t)v), ref_clz(v, 8));
            check("ctz8", dv, (uint64_t)ctz8((int64_t)v), ref_ctz(v, 8));
            check("popcnt8", dv, (uint64_t)popcnt8((int64_t)v), ref_popcnt(v, 8));
            check("clz16", dv, (uint64_t)clz16((int64_t)v), ref_clz(v, 16));
            check("ctz16", dv, (uint64_t)ctz16((int64_t)v), ref_ctz(v, 16));
            check("popcnt16", dv, (uint64_t)popcnt16((int64_t)v), ref_popcnt(v, 16));
            check("clz32", dv, (uint64_t)clz32((int64_t)v), ref_clz(v, 32));
            check("ctz32", dv, (uint64_t)ctz32((int64_t)v), ref_ctz(v, 32));
            check("popcnt32", dv, (uint64_t)popcnt32((int64_t)v), ref_popcnt(v, 32));
            check("clz64", dv, (uint64_t)clz64((int64_t)v), ref_clz(v, 64));
            check("ctz64", dv, (uint64_t)ctz64((int64_t)v), ref_ctz(v, 64));
            check("popcnt64", dv, (uint64_t)popcnt64((int64_t)v), ref_popcnt(v, 64));
        }
    }

#ifndef _WIN32
    /* Trap path: NaN, infinity and out-of-range inputs must terminate the process abnormally. */
    const double trap_vals[] = { NAN, INFINITY, -INFINITY, 2147483648.0, -2147483649.0, 1e300 };
    for (unsigned i = 0; i < sizeof trap_vals / sizeof trap_vals[0]; i++) {
        for (int which = 0; which < 2; which++) {
            const double x = trap_vals[i];
            if (which == 1 && !(isnan(x) || isinf(x) || x < -1.0 || x >= two64)) continue;
            fflush(stdout);
            pid_t pid = fork();
            if (pid == 0) {
                volatile int64_t r = which == 0 ? cvt_s32(bits_of(x)) : cvt_u64(bits_of(x));
                (void)r;
                _exit(0);
            }
            int status = 0;
            checks++;
            if (pid < 0 || waitpid(pid, &status, 0) != pid || !WIFSIGNALED(status)) {
                failures++;
                printf("conv_edge mismatch: %s(%a) did not trap\n", which == 0 ? "cvt_s32" : "cvt_u64", x);
            }
        }
    }
#endif

#ifndef _WIN32
    /* P6.V2: the signed conversions whose bounds are whole numbers of the source type, one step outside. */
    const double wide_traps[] = { NAN, -NAN, INFINITY, -INFINITY, two63, nextafter(-two63, -INFINITY), 1e300, -1e300 };
    const float narrow_traps[] = { NAN, INFINITY, -INFINITY, 0x1p31f, -0x1.000002p31f, 0x1p63f, -0x1.000002p63f };
    for (unsigned i = 0; i < 8 + 2 * 7; i++) {
        const float xf = i < 8 ? 0.0f : narrow_traps[(i - 8) % 7];
        const int to64 = i >= 8 + 7;
        if (to64 && fabsf(xf) < 0x1p63f) continue;
        fflush(stdout);
        pid_t pid = fork();
        if (pid == 0) {
            volatile int64_t r = i < 8 ? cvt_s64(bits_of(wide_traps[i])) : to64 ? cvtf_s64(bits_of_f(xf)) : cvtf_s32(bits_of_f(xf));
            (void)r;
            _exit(0);
        }
        int status = 0;
        checks++;
        if (pid < 0 || waitpid(pid, &status, 0) != pid || !WIFSIGNALED(status)) {
            failures++;
            printf("conv_edge mismatch: trap case %u did not trap\n", i);
        }
    }
#endif

    if (failures != 0) {
        printf("conv_edge: %u of %u checks failed\n", failures, checks);
        return 1;
    }
    printf("conv_edge: ok, %u checks\n", checks);
    return 0;
}
