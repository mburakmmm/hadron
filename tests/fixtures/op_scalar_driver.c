/* Oracle for tests/fixtures/op_scalar.hir (P6.T1): comparisons, FP classes and min/max, addresses, pointer conversions, memory blocks, saturating products, traps. */
#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif
#if !defined(_WIN32)
#define _DEFAULT_SOURCE
#define _DARWIN_C_SOURCE
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>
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

int32_t cmp_oeq_f32(float, float);
int32_t cmp_one_f32(float, float);
int32_t cmp_olt_f32(float, float);
int32_t cmp_ole_f32(float, float);
int32_t cmp_ogt_f32(float, float);
int32_t cmp_oge_f32(float, float);
int32_t cmp_ord_f32(float, float);
int32_t cmp_ueq_f32(float, float);
int32_t cmp_une_f32(float, float);
int32_t cmp_ult_f32(float, float);
int32_t cmp_ule_f32(float, float);
int32_t cmp_ugt_f32(float, float);
int32_t cmp_uge_f32(float, float);
int32_t cmp_uno_f32(float, float);
int32_t fisnan_f32(float);
int32_t fisinf_f32(float);
int32_t fisfinite_f32(float);
int32_t fsignbit_f32(float);
float fmin_f32(float, float);
float fmax_f32(float, float);
float fminnum_f32(float, float);
float fmaxnum_f32(float, float);
int32_t cmp_oeq_f64(double, double);
int32_t cmp_one_f64(double, double);
int32_t cmp_olt_f64(double, double);
int32_t cmp_ole_f64(double, double);
int32_t cmp_ogt_f64(double, double);
int32_t cmp_oge_f64(double, double);
int32_t cmp_ord_f64(double, double);
int32_t cmp_ueq_f64(double, double);
int32_t cmp_une_f64(double, double);
int32_t cmp_ult_f64(double, double);
int32_t cmp_ule_f64(double, double);
int32_t cmp_ugt_f64(double, double);
int32_t cmp_uge_f64(double, double);
int32_t cmp_uno_f64(double, double);
int32_t fisnan_f64(double);
int32_t fisinf_f64(double);
int32_t fisfinite_f64(double);
int32_t fsignbit_f64(double);
double fmin_f64(double, double);
double fmax_f64(double, double);
double fminnum_f64(double, double);
double fmaxnum_f64(double, double);
int32_t ptr_eq(const void *, const void *);
int32_t ptr_ne(const void *, const void *);
int32_t ptr_lt(const void *, const void *);
int32_t ptr_le(const void *, const void *);
int32_t ptr_gt(const void *, const void *);
int32_t ptr_ge(const void *, const void *);
intptr_t p2i(const void *);
void *i2p(intptr_t);
int32_t via_int(const void *);
int32_t i2b_8(const void *);
void msat_s8(const void *, const void *, void *);
void msat_u8(const void *, const void *, void *);
int32_t i2b_16(const void *);
void msat_s16(const void *, const void *, void *);
void msat_u16(const void *, const void *, void *);
int32_t i2b_32(const void *);
void msat_s32(const void *, const void *, void *);
void msat_u32(const void *, const void *, void *);
int32_t i2b_64(const void *);
void msat_s64(const void *, const void *, void *);
void msat_u64(const void *, const void *, void *);
void memcpy_n(void *, const void *, intptr_t);
void memcpy_0(void *, const void *);
void memcpy_1(void *, const void *);
void memcpy_3(void *, const void *);
void memcpy_8(void *, const void *);
void memcpy_15(void *, const void *);
void memcpy_16(void *, const void *);
void memcpy_17(void *, const void *);
void memcpy_31(void *, const void *);
void memcpy_40(void *, const void *);
void memcpy_64(void *, const void *);
void memcpy_100(void *, const void *);
void memmove_n(void *, const void *, intptr_t);
void memmove_0(void *, const void *);
void memmove_1(void *, const void *);
void memmove_3(void *, const void *);
void memmove_8(void *, const void *);
void memmove_15(void *, const void *);
void memmove_16(void *, const void *);
void memmove_17(void *, const void *);
void memmove_31(void *, const void *);
void memmove_40(void *, const void *);
void memmove_64(void *, const void *);
void memmove_100(void *, const void *);
void memset_n(void *, int32_t, intptr_t);
void memset_0(void *, int32_t);
void memset_1(void *, int32_t);
void memset_3(void *, int32_t);
void memset_8(void *, int32_t);
void memset_15(void *, int32_t);
void memset_16(void *, int32_t);
void memset_17(void *, int32_t);
void memset_31(void *, int32_t);
void memset_40(void *, int32_t);
void memset_64(void *, int32_t);
void memset_100(void *, int32_t);
void trap_now(int32_t *);
void guard_nz(int32_t, int32_t *);
int64_t counter_add(int64_t);
int64_t *counter_addr(void);
static const int KL[] = { 0, 1, 3, 8, 15, 16, 17, 31, 40, 64, 100 };
static void (*const CPY[])(void *, const void *) = { memcpy_0, memcpy_1, memcpy_3, memcpy_8, memcpy_15, memcpy_16, memcpy_17, memcpy_31, memcpy_40, memcpy_64, memcpy_100 };
static void (*const MOV[])(void *, const void *) = { memmove_0, memmove_1, memmove_3, memmove_8, memmove_15, memmove_16, memmove_17, memmove_31, memmove_40, memmove_64, memmove_100 };
static void (*const SET[])(void *, int32_t) = { memset_0, memset_1, memset_3, memset_8, memset_15, memset_16, memset_17, memset_31, memset_40, memset_64, memset_100 };

static uint32_t raw32(float x) { uint32_t v; memcpy(&v, &x, 4); return v; }
static uint64_t raw64(double x) { uint64_t v; memcpy(&v, &x, 8); return v; }
/* Exact product clamped to the type: magnitudes multiplied in 32-bit halves. */
static uint64_t msat(int bits, int is_signed, uint64_t a, uint64_t b) {
    uint64_t mask = bits == 64 ? ~0ull : (1ull << bits) - 1, min = 1ull << (bits - 1);
    int neg = is_signed && ((a & min) != 0) != ((b & min) != 0);
    if (is_signed && (a & min)) a = (0 - a) & mask;
    if (is_signed && (b & min)) b = (0 - b) & mask;
    uint64_t al = (uint32_t)a, ah = a >> 32, bl = (uint32_t)b, bh = b >> 32, m1 = al * bh, m2 = ah * bl, lo = al * bl;
    uint64_t mid = (lo >> 32) + (uint32_t)m1 + (uint32_t)m2, hi = ah * bh + (m1 >> 32) + (m2 >> 32) + (mid >> 32);
    lo = a * b;
    uint64_t lim = !is_signed ? mask : neg ? min : min - 1;
    if (hi || lo > lim) lo = lim;
    return (neg ? 0 - lo : lo) & mask;
}

/* op: 0 memcpy, 1 memmove, 2 memset. k < 0: variable length n; else the constant length KL[k]. */
static void mem_case(int op, int k, int n, int dst, int src) {
    unsigned char got[512], want[512], tmp[256];
    static const char *const names[] = { "memcpy", "memmove", "memset" };
    for (int i = 0; i < 512; i++) got[i] = want[i] = (unsigned char)rnd();
    int byte = (int)rnd();
    if (op == 2) for (int i = 0; i < n; i++) want[dst + i] = (unsigned char)byte;
    else { for (int i = 0; i < n; i++) tmp[i] = want[src + i]; for (int i = 0; i < n; i++) want[dst + i] = tmp[i]; }
    if (op == 0) { if (k < 0) memcpy_n(got + dst, got + src, n); else CPY[k](got + dst, got + src); }
    if (op == 1) { if (k < 0) memmove_n(got + dst, got + src, n); else MOV[k](got + dst, got + src); }
    if (op == 2) { if (k < 0) memset_n(got + dst, byte, n); else SET[k](got + dst, byte); }
    int bad = -1;
    for (int i = 0; i < 512 && bad < 0; i++) if (got[i] != want[i]) bad = i;
    expect(names[op], (uint64_t)n, (uint64_t)(int64_t)(dst - src), (uint64_t)(int64_t)bad, ~0ull);
}
static void mem_all(int k, int n) {
    static const int delta[] = { -100, -65, -33, -16, -9, -8, -7, -1, 0, 1, 7, 8, 9, 16, 33, 65, 100 };
    for (int a = 0; a < 4; a++) {
        mem_case(0, k, n, 8 + a, 300 + (int)(rnd() & 7));
        mem_case(2, k, n, 128 + a, 0);
        for (int j = 0; j < LEN(delta); j++) mem_case(1, k, n, 180 + a + delta[j], 180 + a);
    }
}

int main(void) {
    for (int i = 0; i < LEN(E32) * LEN(E32) + 2000; i++) {
        uint32_t a = i < LEN(E32) * LEN(E32) ? E32[i / LEN(E32)] : (uint32_t)rnd(), b = i < LEN(E32) * LEN(E32) ? E32[i % LEN(E32)] : (uint32_t)rnd();
        float x = f32_of(a), y = f32_of(b);
        int xn = (a << 1) > (uint32_t)0xff000000u, yn = (b << 1) > (uint32_t)0xff000000u, un = xn || yn;
        expect("fcmp.oeq.f32", a, b, (uint32_t)cmp_oeq_f32(x, y), (!un && (x == y)) ? 7 : 0);
        expect("fcmp.one.f32", a, b, (uint32_t)cmp_one_f32(x, y), (!un && (x < y || x > y)) ? 7 : 0);
        expect("fcmp.olt.f32", a, b, (uint32_t)cmp_olt_f32(x, y), (!un && (x < y)) ? 7 : 0);
        expect("fcmp.ole.f32", a, b, (uint32_t)cmp_ole_f32(x, y), (!un && (x <= y)) ? 7 : 0);
        expect("fcmp.ogt.f32", a, b, (uint32_t)cmp_ogt_f32(x, y), (!un && (x > y)) ? 7 : 0);
        expect("fcmp.oge.f32", a, b, (uint32_t)cmp_oge_f32(x, y), (!un && (x >= y)) ? 7 : 0);
        expect("fcmp.ord.f32", a, b, (uint32_t)cmp_ord_f32(x, y), (!un) ? 7 : 0);
        expect("fcmp.ueq.f32", a, b, (uint32_t)cmp_ueq_f32(x, y), (un || (x == y)) ? 7 : 0);
        expect("fcmp.une.f32", a, b, (uint32_t)cmp_une_f32(x, y), (un || (x < y || x > y)) ? 7 : 0);
        expect("fcmp.ult.f32", a, b, (uint32_t)cmp_ult_f32(x, y), (un || (x < y)) ? 7 : 0);
        expect("fcmp.ule.f32", a, b, (uint32_t)cmp_ule_f32(x, y), (un || (x <= y)) ? 7 : 0);
        expect("fcmp.ugt.f32", a, b, (uint32_t)cmp_ugt_f32(x, y), (un || (x > y)) ? 7 : 0);
        expect("fcmp.uge.f32", a, b, (uint32_t)cmp_uge_f32(x, y), (un || (x >= y)) ? 7 : 0);
        expect("fcmp.uno.f32", a, b, (uint32_t)cmp_uno_f32(x, y), (un) ? 7 : 0);
        expect("fisnan.f32", a, 0, (uint32_t)fisnan_f32(x), (xn) ? 7 : 0);
        expect("fisinf.f32", a, 0, (uint32_t)fisinf_f32(x), ((uint32_t)(a << 1) == 0xff000000u) ? 7 : 0);
        expect("fisfinite.f32", a, 0, (uint32_t)fisfinite_f32(x), ((uint32_t)(a << 1) < 0xff000000u) ? 7 : 0);
        expect("fsignbit.f32", a, 0, (uint32_t)fsignbit_f32(x), (a >> 31) ? 7 : 0);
        expect("fmin.f32", a, b, raw32(fmin_f32(x, y)), un ? b32(NAN) : (x == y ? (uint32_t)(a | b) : x < y ? a : b));
        expect("fminnum.f32", a, b, raw32(fminnum_f32(x, y)), xn && yn ? b32(NAN) : xn ? b : yn ? a : (x == y ? (uint32_t)(a | b) : x < y ? a : b));
        expect("fmax.f32", a, b, raw32(fmax_f32(x, y)), un ? b32(NAN) : (x == y ? (uint32_t)(a & b) : x > y ? a : b));
        expect("fmaxnum.f32", a, b, raw32(fmaxnum_f32(x, y)), xn && yn ? b32(NAN) : xn ? b : yn ? a : (x == y ? (uint32_t)(a & b) : x > y ? a : b));
    }
    for (int i = 0; i < LEN(E64) * LEN(E64) + 2000; i++) {
        uint64_t a = i < LEN(E64) * LEN(E64) ? E64[i / LEN(E64)] : (uint64_t)rnd(), b = i < LEN(E64) * LEN(E64) ? E64[i % LEN(E64)] : (uint64_t)rnd();
        double x = f64_of(a), y = f64_of(b);
        int xn = (a << 1) > (uint64_t)0xffe0000000000000ull, yn = (b << 1) > (uint64_t)0xffe0000000000000ull, un = xn || yn;
        expect("fcmp.oeq.f64", a, b, (uint32_t)cmp_oeq_f64(x, y), (!un && (x == y)) ? 7 : 0);
        expect("fcmp.one.f64", a, b, (uint32_t)cmp_one_f64(x, y), (!un && (x < y || x > y)) ? 7 : 0);
        expect("fcmp.olt.f64", a, b, (uint32_t)cmp_olt_f64(x, y), (!un && (x < y)) ? 7 : 0);
        expect("fcmp.ole.f64", a, b, (uint32_t)cmp_ole_f64(x, y), (!un && (x <= y)) ? 7 : 0);
        expect("fcmp.ogt.f64", a, b, (uint32_t)cmp_ogt_f64(x, y), (!un && (x > y)) ? 7 : 0);
        expect("fcmp.oge.f64", a, b, (uint32_t)cmp_oge_f64(x, y), (!un && (x >= y)) ? 7 : 0);
        expect("fcmp.ord.f64", a, b, (uint32_t)cmp_ord_f64(x, y), (!un) ? 7 : 0);
        expect("fcmp.ueq.f64", a, b, (uint32_t)cmp_ueq_f64(x, y), (un || (x == y)) ? 7 : 0);
        expect("fcmp.une.f64", a, b, (uint32_t)cmp_une_f64(x, y), (un || (x < y || x > y)) ? 7 : 0);
        expect("fcmp.ult.f64", a, b, (uint32_t)cmp_ult_f64(x, y), (un || (x < y)) ? 7 : 0);
        expect("fcmp.ule.f64", a, b, (uint32_t)cmp_ule_f64(x, y), (un || (x <= y)) ? 7 : 0);
        expect("fcmp.ugt.f64", a, b, (uint32_t)cmp_ugt_f64(x, y), (un || (x > y)) ? 7 : 0);
        expect("fcmp.uge.f64", a, b, (uint32_t)cmp_uge_f64(x, y), (un || (x >= y)) ? 7 : 0);
        expect("fcmp.uno.f64", a, b, (uint32_t)cmp_uno_f64(x, y), (un) ? 7 : 0);
        expect("fisnan.f64", a, 0, (uint32_t)fisnan_f64(x), (xn) ? 7 : 0);
        expect("fisinf.f64", a, 0, (uint32_t)fisinf_f64(x), ((uint64_t)(a << 1) == 0xffe0000000000000ull) ? 7 : 0);
        expect("fisfinite.f64", a, 0, (uint32_t)fisfinite_f64(x), ((uint64_t)(a << 1) < 0xffe0000000000000ull) ? 7 : 0);
        expect("fsignbit.f64", a, 0, (uint32_t)fsignbit_f64(x), (a >> 63) ? 7 : 0);
        expect("fmin.f64", a, b, raw64(fmin_f64(x, y)), un ? b64(NAN) : (x == y ? (uint64_t)(a | b) : x < y ? a : b));
        expect("fminnum.f64", a, b, raw64(fminnum_f64(x, y)), xn && yn ? b64(NAN) : xn ? b : yn ? a : (x == y ? (uint64_t)(a | b) : x < y ? a : b));
        expect("fmax.f64", a, b, raw64(fmax_f64(x, y)), un ? b64(NAN) : (x == y ? (uint64_t)(a & b) : x > y ? a : b));
        expect("fmaxnum.f64", a, b, raw64(fmaxnum_f64(x, y)), xn && yn ? b64(NAN) : xn ? b : yn ? a : (x == y ? (uint64_t)(a & b) : x > y ? a : b));
    }
    {
        static unsigned char buf[64];
        for (int i = 0; i < 64; i++) for (int j = 0; j < 64; j++) {
            expect("ptrcmp.eq", i, j, (uint32_t)ptr_eq(buf + i, buf + j), i == j ? 7 : 0);
            expect("ptrcmp.ne", i, j, (uint32_t)ptr_ne(buf + i, buf + j), i != j ? 7 : 0);
            expect("ptrcmp.lt", i, j, (uint32_t)ptr_lt(buf + i, buf + j), i < j ? 7 : 0);
            expect("ptrcmp.le", i, j, (uint32_t)ptr_le(buf + i, buf + j), i <= j ? 7 : 0);
            expect("ptrcmp.gt", i, j, (uint32_t)ptr_gt(buf + i, buf + j), i > j ? 7 : 0);
            expect("ptrcmp.ge", i, j, (uint32_t)ptr_ge(buf + i, buf + j), i >= j ? 7 : 0);
        }
        /* Addresses compare as unsigned numbers, also across the sign bit. */
        const uintptr_t u[] = { 0, 1, (uintptr_t)-1 / 2, (uintptr_t)-1 / 2 + 1, (uintptr_t)-2, (uintptr_t)-1 };
        for (int i = 0; i < 6; i++) for (int j = 0; j < 6; j++) {
            expect("ptrcmp.eq numeric", u[i], u[j], (uint32_t)ptr_eq((void *)u[i], (void *)u[j]), i == j ? 7 : 0);
            expect("ptrcmp.ne numeric", u[i], u[j], (uint32_t)ptr_ne((void *)u[i], (void *)u[j]), i != j ? 7 : 0);
            expect("ptrcmp.lt numeric", u[i], u[j], (uint32_t)ptr_lt((void *)u[i], (void *)u[j]), i < j ? 7 : 0);
            expect("ptrcmp.le numeric", u[i], u[j], (uint32_t)ptr_le((void *)u[i], (void *)u[j]), i <= j ? 7 : 0);
            expect("ptrcmp.gt numeric", u[i], u[j], (uint32_t)ptr_gt((void *)u[i], (void *)u[j]), i > j ? 7 : 0);
            expect("ptrcmp.ge numeric", u[i], u[j], (uint32_t)ptr_ge((void *)u[i], (void *)u[j]), i >= j ? 7 : 0);
        }
        for (int i = 0; i < 48; i++) {
            int32_t w; buf[i] = (unsigned char)rnd(); memcpy(&w, buf + i + 4, 4);
            expect("ptrtoint", i, 0, (uint64_t)p2i(buf + i), (uint64_t)(intptr_t)(buf + i));
            expect("inttoptr", i, 0, (uint64_t)(uintptr_t)i2p((intptr_t)(buf + i)), (uint64_t)(uintptr_t)(buf + i));
            expect("inttoptr load", i, 0, (uint32_t)via_int(buf + i), (uint32_t)w);
        }
    }
    for (int i = 0; i < 300; i++) { uint8_t a = i == 0 ? 0 : i <= 8 ? (uint8_t)1 << (i - 1) : (uint8_t)rnd(); expect("inttobool.i8", a, 0, (uint32_t)i2b_8(&a), a ? 3 : 0); }
    for (int i = 0; i < 700; i++) {
        uint8_t min = (uint8_t)1 << 7, e[] = { 0, 1, 2, 11, (uint8_t)-1, (uint8_t)-2, min, (uint8_t)(min - 1), (uint8_t)(min + 1), (uint8_t)1 << 4, (uint8_t)(((uint8_t)1 << 4) - 1), (uint8_t)(0 - ((uint8_t)1 << 3)) };
        uint8_t a = i < 144 ? e[i / 12] : (uint8_t)(rnd() >> (rnd() & 63)), b = i < 144 ? e[i % 12] : (uint8_t)(rnd() >> (rnd() & 63)), g[3];
        msat_s8(&a, &b, g);
        expect("mul.saturating.s.i8", a, b, g[0], msat(8, 1, a, b)); expect("mul.saturating.s.i8 by 11", a, 11, g[1], msat(8, 1, a, 11)); expect("mul.saturating.s.i8 square", a, a, g[2], msat(8, 1, a, a));
    }
    for (int i = 0; i < 700; i++) {
        uint8_t min = (uint8_t)1 << 7, e[] = { 0, 1, 2, 11, (uint8_t)-1, (uint8_t)-2, min, (uint8_t)(min - 1), (uint8_t)(min + 1), (uint8_t)1 << 4, (uint8_t)(((uint8_t)1 << 4) - 1), (uint8_t)(0 - ((uint8_t)1 << 3)) };
        uint8_t a = i < 144 ? e[i / 12] : (uint8_t)(rnd() >> (rnd() & 63)), b = i < 144 ? e[i % 12] : (uint8_t)(rnd() >> (rnd() & 63)), g[3];
        msat_u8(&a, &b, g);
        expect("mul.saturating.u.i8", a, b, g[0], msat(8, 0, a, b)); expect("mul.saturating.u.i8 by 11", a, 11, g[1], msat(8, 0, a, 11)); expect("mul.saturating.u.i8 square", a, a, g[2], msat(8, 0, a, a));
    }
    for (int i = 0; i < 300; i++) { uint16_t a = i == 0 ? 0 : i <= 16 ? (uint16_t)1 << (i - 1) : (uint16_t)rnd(); expect("inttobool.i16", a, 0, (uint32_t)i2b_16(&a), a ? 3 : 0); }
    for (int i = 0; i < 700; i++) {
        uint16_t min = (uint16_t)1 << 15, e[] = { 0, 1, 2, 11, (uint16_t)-1, (uint16_t)-2, min, (uint16_t)(min - 1), (uint16_t)(min + 1), (uint16_t)1 << 8, (uint16_t)(((uint16_t)1 << 8) - 1), (uint16_t)(0 - ((uint16_t)1 << 7)) };
        uint16_t a = i < 144 ? e[i / 12] : (uint16_t)(rnd() >> (rnd() & 63)), b = i < 144 ? e[i % 12] : (uint16_t)(rnd() >> (rnd() & 63)), g[3];
        msat_s16(&a, &b, g);
        expect("mul.saturating.s.i16", a, b, g[0], msat(16, 1, a, b)); expect("mul.saturating.s.i16 by 11", a, 11, g[1], msat(16, 1, a, 11)); expect("mul.saturating.s.i16 square", a, a, g[2], msat(16, 1, a, a));
    }
    for (int i = 0; i < 700; i++) {
        uint16_t min = (uint16_t)1 << 15, e[] = { 0, 1, 2, 11, (uint16_t)-1, (uint16_t)-2, min, (uint16_t)(min - 1), (uint16_t)(min + 1), (uint16_t)1 << 8, (uint16_t)(((uint16_t)1 << 8) - 1), (uint16_t)(0 - ((uint16_t)1 << 7)) };
        uint16_t a = i < 144 ? e[i / 12] : (uint16_t)(rnd() >> (rnd() & 63)), b = i < 144 ? e[i % 12] : (uint16_t)(rnd() >> (rnd() & 63)), g[3];
        msat_u16(&a, &b, g);
        expect("mul.saturating.u.i16", a, b, g[0], msat(16, 0, a, b)); expect("mul.saturating.u.i16 by 11", a, 11, g[1], msat(16, 0, a, 11)); expect("mul.saturating.u.i16 square", a, a, g[2], msat(16, 0, a, a));
    }
    for (int i = 0; i < 300; i++) { uint32_t a = i == 0 ? 0 : i <= 32 ? (uint32_t)1 << (i - 1) : (uint32_t)rnd(); expect("inttobool.i32", a, 0, (uint32_t)i2b_32(&a), a ? 3 : 0); }
    for (int i = 0; i < 700; i++) {
        uint32_t min = (uint32_t)1 << 31, e[] = { 0, 1, 2, 11, (uint32_t)-1, (uint32_t)-2, min, (uint32_t)(min - 1), (uint32_t)(min + 1), (uint32_t)1 << 16, (uint32_t)(((uint32_t)1 << 16) - 1), (uint32_t)(0 - ((uint32_t)1 << 15)) };
        uint32_t a = i < 144 ? e[i / 12] : (uint32_t)(rnd() >> (rnd() & 63)), b = i < 144 ? e[i % 12] : (uint32_t)(rnd() >> (rnd() & 63)), g[3];
        msat_s32(&a, &b, g);
        expect("mul.saturating.s.i32", a, b, g[0], msat(32, 1, a, b)); expect("mul.saturating.s.i32 by 11", a, 11, g[1], msat(32, 1, a, 11)); expect("mul.saturating.s.i32 square", a, a, g[2], msat(32, 1, a, a));
    }
    for (int i = 0; i < 700; i++) {
        uint32_t min = (uint32_t)1 << 31, e[] = { 0, 1, 2, 11, (uint32_t)-1, (uint32_t)-2, min, (uint32_t)(min - 1), (uint32_t)(min + 1), (uint32_t)1 << 16, (uint32_t)(((uint32_t)1 << 16) - 1), (uint32_t)(0 - ((uint32_t)1 << 15)) };
        uint32_t a = i < 144 ? e[i / 12] : (uint32_t)(rnd() >> (rnd() & 63)), b = i < 144 ? e[i % 12] : (uint32_t)(rnd() >> (rnd() & 63)), g[3];
        msat_u32(&a, &b, g);
        expect("mul.saturating.u.i32", a, b, g[0], msat(32, 0, a, b)); expect("mul.saturating.u.i32 by 11", a, 11, g[1], msat(32, 0, a, 11)); expect("mul.saturating.u.i32 square", a, a, g[2], msat(32, 0, a, a));
    }
    for (int i = 0; i < 300; i++) { uint64_t a = i == 0 ? 0 : i <= 64 ? (uint64_t)1 << (i - 1) : (uint64_t)rnd(); expect("inttobool.i64", a, 0, (uint32_t)i2b_64(&a), a ? 3 : 0); }
    for (int i = 0; i < 700; i++) {
        uint64_t min = (uint64_t)1 << 63, e[] = { 0, 1, 2, 11, (uint64_t)-1, (uint64_t)-2, min, (uint64_t)(min - 1), (uint64_t)(min + 1), (uint64_t)1 << 32, (uint64_t)(((uint64_t)1 << 32) - 1), (uint64_t)(0 - ((uint64_t)1 << 31)) };
        uint64_t a = i < 144 ? e[i / 12] : (uint64_t)(rnd() >> (rnd() & 63)), b = i < 144 ? e[i % 12] : (uint64_t)(rnd() >> (rnd() & 63)), g[3];
        msat_s64(&a, &b, g);
        expect("mul.saturating.s.i64", a, b, g[0], msat(64, 1, a, b)); expect("mul.saturating.s.i64 by 11", a, 11, g[1], msat(64, 1, a, 11)); expect("mul.saturating.s.i64 square", a, a, g[2], msat(64, 1, a, a));
    }
    for (int i = 0; i < 700; i++) {
        uint64_t min = (uint64_t)1 << 63, e[] = { 0, 1, 2, 11, (uint64_t)-1, (uint64_t)-2, min, (uint64_t)(min - 1), (uint64_t)(min + 1), (uint64_t)1 << 32, (uint64_t)(((uint64_t)1 << 32) - 1), (uint64_t)(0 - ((uint64_t)1 << 31)) };
        uint64_t a = i < 144 ? e[i / 12] : (uint64_t)(rnd() >> (rnd() & 63)), b = i < 144 ? e[i % 12] : (uint64_t)(rnd() >> (rnd() & 63)), g[3];
        msat_u64(&a, &b, g);
        expect("mul.saturating.u.i64", a, b, g[0], msat(64, 0, a, b)); expect("mul.saturating.u.i64 by 11", a, 11, g[1], msat(64, 0, a, 11)); expect("mul.saturating.u.i64 square", a, a, g[2], msat(64, 0, a, a));
    }
    { int64_t v = 7; for (int i = 0; i < 50; i++) { int64_t n = (int64_t)(rnd() >> 8); expect("addr", (uint64_t)n, 0, (uint64_t)counter_add(n), (uint64_t)v); v += n; expect("addr value", (uint64_t)n, 0, (uint64_t)*counter_addr(), (uint64_t)v); *counter_addr() = v = (int64_t)(rnd() >> 8); } }
    for (int n = 0; n <= 100; n++) mem_all(-1, n);
    for (int k = 0; k < LEN(KL); k++) mem_all(k, KL[k]);
    int32_t seen = 0;
    guard_nz(5, &seen); expect("guard true", 5, 0, (uint32_t)seen, 2);
#ifndef _WIN32
    /* `trap` and a failed guard end the process; the store before them must be visible, the one after must not. */
    int32_t *sh = mmap(0, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANON, -1, 0);
    for (int i = 0; i < 2; i++) {
        int status = 0;
        *sh = 0; fflush(stdout);
        pid_t pid = fork();
        if (pid == 0) { if (i) guard_nz(0, sh); else trap_now(sh); _exit(0); }
        int ok = pid > 0 && waitpid(pid, &status, 0) == pid && WIFSIGNALED(status);
        expect(i ? "guard false" : "trap", 0, 0, (uint64_t)ok, 1); expect("effects before trap", (uint64_t)i, 0, (uint32_t)*sh, 1);
    }
#endif
    printf("op_scalar: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
