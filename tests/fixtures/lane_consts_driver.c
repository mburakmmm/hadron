/* Oracle for tests/fixtures/lane_consts.hir. Exit status 0 = passed. Where there is fork(), a shift by the
 * width or more must trap. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#if !defined(_WIN32)
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

static unsigned checks, failures;
static void same(const char *what, int k, uint64_t got, uint64_t want) {
    checks++;
    if (got != want && failures++ < 12) printf("lane_consts mismatch: %s k=%d got 0x%llx expected 0x%llx\n", what, k, (unsigned long long)got, (unsigned long long)want);
}
static uint64_t r = 88172645463325252u;
static uint64_t rnd(void) { r ^= r << 13; r ^= r >> 7; r ^= r << 17; return r; }
static const double EDGE[] = {0.0, -0.0, 0.5, -0.5, 1.5, 2.5, -2.5, 0.99, -0.99, 0x1p31, -0x1p31, 0x1.fffffep30, -0x1.000002p31, 0x1p32, 1e30, -1e30, INFINITY, -INFINITY, NAN, 0x1p52, 7.0, -7.75};
static double fp(void) { uint64_t v = rnd(); return v % 3 ? EDGE[(v >> 8) % 22] : (double)(int32_t)(v >> 20) * 0x1p-8; }
/* A computed NaN is the quiet one without a sign. */
static uint64_t b64(double d) { uint64_t u; if (d != d) return 0x7ff8000000000000u; memcpy(&u, &d, 8); return u; }
static uint32_t b32(float f) { uint32_t u; if (f != f) return 0x7fc00000u; memcpy(&u, &f, 4); return u; }
static uint64_t raw(const void *p, int w) { uint64_t u = 0; for (int k = 0; k < w; k++) u |= (uint64_t)((const unsigned char *)p)[k] << 8 * k; return u; }
static int32_t clamp(float x) { return x != x ? 0 : x >= 0x1p31f ? INT32_MAX : x < -0x1p31f ? INT32_MIN : (int32_t)x; }

int32_t m_f64_olt_any(const void *, const void *);
int32_t m_f64_olt_all(const void *, const void *);
int32_t m_f64_une_any(const void *, const void *);
int32_t m_f64_une_all(const void *, const void *);
int32_t m_f32_oge_any(const void *, const void *);
int32_t m_f32_oge_all(const void *, const void *);
int32_t m_f32_uno_any(const void *, const void *);
int32_t m_f32_uno_all(const void *, const void *);
int32_t m_i64_ne_any(const void *, const void *);
int32_t m_i64_ne_all(const void *, const void *);
int32_t m_i64_ule_any(const void *, const void *);
int32_t m_i64_ule_all(const void *, const void *);
int32_t m_i64_sgt_any(const void *, const void *);
int32_t m_i64_sgt_all(const void *, const void *);
int32_t m_i32_uge_any(const void *, const void *);
int32_t m_i32_uge_all(const void *, const void *);
int32_t m_i32_slt_any(const void *, const void *);
int32_t m_i32_slt_all(const void *, const void *);
int32_t m_i32_eq_any(const void *, const void *);
int32_t m_i32_eq_all(const void *, const void *);
int32_t m_i16_ult_any(const void *, const void *);
int32_t m_i16_ult_all(const void *, const void *);
int32_t m_i16_sge_any(const void *, const void *);
int32_t m_i16_sge_all(const void *, const void *);
void r_ffloor_f32_4(const void *, void *);
void r_ffloor_f32_8(const void *, void *);
void r_ffloor_f64_2(const void *, void *);
void r_ffloor_f64_4(const void *, void *);
void r_fceil_f32_4(const void *, void *);
void r_fceil_f32_8(const void *, void *);
void r_fceil_f64_2(const void *, void *);
void r_fceil_f64_4(const void *, void *);
void r_ftrunc_f32_4(const void *, void *);
void r_ftrunc_f32_8(const void *, void *);
void r_ftrunc_f64_2(const void *, void *);
void r_ftrunc_f64_4(const void *, void *);
void r_froundeven_f32_4(const void *, void *);
void r_froundeven_f32_8(const void *, void *);
void r_froundeven_f64_2(const void *, void *);
void r_froundeven_f64_4(const void *, void *);
void c_4(const float *, int32_t *);
void c_8(const float *, int32_t *);
uint8_t s_shl8m(uint8_t, uint8_t);
uint8_t s_shl8t(uint8_t, uint8_t);
uint16_t s_shl16m(uint16_t, uint16_t);
uint16_t s_shl16t(uint16_t, uint16_t);
uint32_t s_shl32m(uint32_t, uint32_t);
uint32_t s_shl32t(uint32_t, uint32_t);
uint64_t s_shl64m(uint64_t, uint64_t);
uint64_t s_shl64t(uint64_t, uint64_t);
uint8_t s_lshr8m(uint8_t, uint8_t);
uint8_t s_lshr8t(uint8_t, uint8_t);
uint16_t s_lshr16m(uint16_t, uint16_t);
uint16_t s_lshr16t(uint16_t, uint16_t);
uint32_t s_lshr32m(uint32_t, uint32_t);
uint32_t s_lshr32t(uint32_t, uint32_t);
uint64_t s_lshr64m(uint64_t, uint64_t);
uint64_t s_lshr64t(uint64_t, uint64_t);
uint8_t s_ashr8m(uint8_t, uint8_t);
uint8_t s_ashr8t(uint8_t, uint8_t);
uint16_t s_ashr16m(uint16_t, uint16_t);
uint16_t s_ashr16t(uint16_t, uint16_t);
uint32_t s_ashr32m(uint32_t, uint32_t);
uint32_t s_ashr32t(uint32_t, uint32_t);
uint64_t s_ashr64m(uint64_t, uint64_t);
uint64_t s_ashr64t(uint64_t, uint64_t);
void k_i64_0(void *, intptr_t);
void k_i64_1(void *, intptr_t);
void k_i64_2(void *, intptr_t);
void k_i64_3(void *, intptr_t);
void k_i32_0(void *, intptr_t);
void k_i32_1(void *, intptr_t);
void k_i32_2(void *, intptr_t);
void k_i32_3(void *, intptr_t);
void k_i32x8_0(void *, intptr_t);
void k_i32x8_1(void *, intptr_t);
void k_i16_0(void *, intptr_t);
void g_fneg_f32_4(void *, intptr_t);
void g_fneg_f32_8(void *, intptr_t);
void g_fneg_f64_2(void *, intptr_t);
void g_fneg_f64_4(void *, intptr_t);
void g_fabs_f32_4(void *, intptr_t);
void g_fabs_f32_8(void *, intptr_t);
void g_fabs_f64_2(void *, intptr_t);
void g_fabs_f64_4(void *, intptr_t);

static void masks(void) {
    for (int k = 0; k < 600; k++) {
        { double x[4], y[4]; int odd = (int)(rnd() % 6); double u = (double)(fp()), v = (double)(fp());
            for (int i = 0; i < 4; i++) { int s = (i == odd) != (k & 1); x[i] = s ? v : u; y[i] = k % 5 ? (k & 2 ? u : v) : (double)(fp()); }
            { int any = 0, all = 1; for (int i = 0; i < 4; i++) { int s = x[i] < y[i]; any |= s; all &= s; } same("m_f64_olt", k, (uint64_t)(m_f64_olt_any(x, y) | m_f64_olt_all(x, y) << 1), (uint64_t)(any | all << 1)); }
            { int any = 0, all = 1; for (int i = 0; i < 4; i++) { int s = !(x[i] == y[i]); any |= s; all &= s; } same("m_f64_une", k, (uint64_t)(m_f64_une_any(x, y) | m_f64_une_all(x, y) << 1), (uint64_t)(any | all << 1)); }
        }
        { float x[8], y[8]; int odd = (int)(rnd() % 10); float u = (float)(fp()), v = (float)(fp());
            for (int i = 0; i < 8; i++) { int s = (i == odd) != (k & 1); x[i] = s ? v : u; y[i] = k % 5 ? (k & 2 ? u : v) : (float)(fp()); }
            { int any = 0, all = 1; for (int i = 0; i < 8; i++) { int s = x[i] >= y[i]; any |= s; all &= s; } same("m_f32_oge", k, (uint64_t)(m_f32_oge_any(x, y) | m_f32_oge_all(x, y) << 1), (uint64_t)(any | all << 1)); }
            { int any = 0, all = 1; for (int i = 0; i < 8; i++) { int s = x[i] != x[i] || y[i] != y[i]; any |= s; all &= s; } same("m_f32_uno", k, (uint64_t)(m_f32_uno_any(x, y) | m_f32_uno_all(x, y) << 1), (uint64_t)(any | all << 1)); }
        }
        { typedef uint64_t U; int64_t x[4], y[4]; int odd = (int)(rnd() % 6); int64_t u = (int64_t)(rnd() >> 0), v = (int64_t)(rnd() >> 0);
            for (int i = 0; i < 4; i++) { int s = (i == odd) != (k & 1); x[i] = s ? v : u; y[i] = k % 5 ? (k & 2 ? u : v) : (int64_t)(rnd() >> 0); }
            { int any = 0, all = 1; for (int i = 0; i < 4; i++) { int s = x[i] != y[i]; any |= s; all &= s; } same("m_i64_ne", k, (uint64_t)(m_i64_ne_any(x, y) | m_i64_ne_all(x, y) << 1), (uint64_t)(any | all << 1)); }
            { int any = 0, all = 1; for (int i = 0; i < 4; i++) { int s = (U)x[i] <= (U)y[i]; any |= s; all &= s; } same("m_i64_ule", k, (uint64_t)(m_i64_ule_any(x, y) | m_i64_ule_all(x, y) << 1), (uint64_t)(any | all << 1)); }
            { int any = 0, all = 1; for (int i = 0; i < 4; i++) { int s = x[i] > y[i]; any |= s; all &= s; } same("m_i64_sgt", k, (uint64_t)(m_i64_sgt_any(x, y) | m_i64_sgt_all(x, y) << 1), (uint64_t)(any | all << 1)); }
        }
        { typedef uint32_t U; int32_t x[8], y[8]; int odd = (int)(rnd() % 10); int32_t u = (int32_t)(rnd() >> 32), v = (int32_t)(rnd() >> 32);
            for (int i = 0; i < 8; i++) { int s = (i == odd) != (k & 1); x[i] = s ? v : u; y[i] = k % 5 ? (k & 2 ? u : v) : (int32_t)(rnd() >> 32); }
            { int any = 0, all = 1; for (int i = 0; i < 8; i++) { int s = (U)x[i] >= (U)y[i]; any |= s; all &= s; } same("m_i32_uge", k, (uint64_t)(m_i32_uge_any(x, y) | m_i32_uge_all(x, y) << 1), (uint64_t)(any | all << 1)); }
            { int any = 0, all = 1; for (int i = 0; i < 8; i++) { int s = x[i] < y[i]; any |= s; all &= s; } same("m_i32_slt", k, (uint64_t)(m_i32_slt_any(x, y) | m_i32_slt_all(x, y) << 1), (uint64_t)(any | all << 1)); }
            { int any = 0, all = 1; for (int i = 0; i < 8; i++) { int s = x[i] == y[i]; any |= s; all &= s; } same("m_i32_eq", k, (uint64_t)(m_i32_eq_any(x, y) | m_i32_eq_all(x, y) << 1), (uint64_t)(any | all << 1)); }
        }
        { typedef uint16_t U; int16_t x[16], y[16]; int odd = (int)(rnd() % 18); int16_t u = (int16_t)(rnd() >> 48), v = (int16_t)(rnd() >> 48);
            for (int i = 0; i < 16; i++) { int s = (i == odd) != (k & 1); x[i] = s ? v : u; y[i] = k % 5 ? (k & 2 ? u : v) : (int16_t)(rnd() >> 48); }
            { int any = 0, all = 1; for (int i = 0; i < 16; i++) { int s = (U)x[i] < (U)y[i]; any |= s; all &= s; } same("m_i16_ult", k, (uint64_t)(m_i16_ult_any(x, y) | m_i16_ult_all(x, y) << 1), (uint64_t)(any | all << 1)); }
            { int any = 0, all = 1; for (int i = 0; i < 16; i++) { int s = x[i] >= y[i]; any |= s; all &= s; } same("m_i16_sge", k, (uint64_t)(m_i16_sge_any(x, y) | m_i16_sge_all(x, y) << 1), (uint64_t)(any | all << 1)); }
        }
    }
}

static void rounds(void) {
    for (int k = 0; k < 200; k++) {
        double x[4], y[4]; float p[8], q[8]; int32_t c[8];
        for (int i = 0; i < 4; i++) x[i] = fp();
        for (int i = 0; i < 8; i++) p[i] = (float)fp();
        r_ffloor_f32_4(p, q); for (int i = 0; i < 4; i++) same("r_ffloor_f32_4", i, raw(&q[i], 4), b32(floorf(p[i])));
        r_ffloor_f32_8(p, q); for (int i = 0; i < 8; i++) same("r_ffloor_f32_8", i, raw(&q[i], 4), b32(floorf(p[i])));
        r_ffloor_f64_2(x, y); for (int i = 0; i < 2; i++) same("r_ffloor_f64_2", i, raw(&y[i], 8), b64(floor(x[i])));
        r_ffloor_f64_4(x, y); for (int i = 0; i < 4; i++) same("r_ffloor_f64_4", i, raw(&y[i], 8), b64(floor(x[i])));
        r_fceil_f32_4(p, q); for (int i = 0; i < 4; i++) same("r_fceil_f32_4", i, raw(&q[i], 4), b32(ceilf(p[i])));
        r_fceil_f32_8(p, q); for (int i = 0; i < 8; i++) same("r_fceil_f32_8", i, raw(&q[i], 4), b32(ceilf(p[i])));
        r_fceil_f64_2(x, y); for (int i = 0; i < 2; i++) same("r_fceil_f64_2", i, raw(&y[i], 8), b64(ceil(x[i])));
        r_fceil_f64_4(x, y); for (int i = 0; i < 4; i++) same("r_fceil_f64_4", i, raw(&y[i], 8), b64(ceil(x[i])));
        r_ftrunc_f32_4(p, q); for (int i = 0; i < 4; i++) same("r_ftrunc_f32_4", i, raw(&q[i], 4), b32(truncf(p[i])));
        r_ftrunc_f32_8(p, q); for (int i = 0; i < 8; i++) same("r_ftrunc_f32_8", i, raw(&q[i], 4), b32(truncf(p[i])));
        r_ftrunc_f64_2(x, y); for (int i = 0; i < 2; i++) same("r_ftrunc_f64_2", i, raw(&y[i], 8), b64(trunc(x[i])));
        r_ftrunc_f64_4(x, y); for (int i = 0; i < 4; i++) same("r_ftrunc_f64_4", i, raw(&y[i], 8), b64(trunc(x[i])));
        r_froundeven_f32_4(p, q); for (int i = 0; i < 4; i++) same("r_froundeven_f32_4", i, raw(&q[i], 4), b32(rintf(p[i])));
        r_froundeven_f32_8(p, q); for (int i = 0; i < 8; i++) same("r_froundeven_f32_8", i, raw(&q[i], 4), b32(rintf(p[i])));
        r_froundeven_f64_2(x, y); for (int i = 0; i < 2; i++) same("r_froundeven_f64_2", i, raw(&y[i], 8), b64(rint(x[i])));
        r_froundeven_f64_4(x, y); for (int i = 0; i < 4; i++) same("r_froundeven_f64_4", i, raw(&y[i], 8), b64(rint(x[i])));
        c_4(p, c); for (int i = 0; i < 4; i++) same("c_4", i, (uint32_t)c[i], (uint32_t)clamp(p[i]));
        c_8(p, c); for (int i = 0; i < 8; i++) same("c_8", i, (uint32_t)c[i], (uint32_t)clamp(p[i]));
    }
}

static void shifts(void) {
    for (int k = 0; k < 400; k++) {
        uint64_t x = rnd() >> rnd() % 60, n = rnd();
        same("s_shl8m", k, s_shl8m((uint8_t)x, (uint8_t)n), (uint8_t)((uint64_t)(uint8_t)x << (n & 7)));
        same("s_shl8t", k, s_shl8t((uint8_t)x, (uint8_t)(n & 7)), (uint8_t)((uint64_t)(uint8_t)x << (n & 7)));
        same("s_shl16m", k, s_shl16m((uint16_t)x, (uint16_t)n), (uint16_t)((uint64_t)(uint16_t)x << (n & 15)));
        same("s_shl16t", k, s_shl16t((uint16_t)x, (uint16_t)(n & 15)), (uint16_t)((uint64_t)(uint16_t)x << (n & 15)));
        same("s_shl32m", k, s_shl32m((uint32_t)x, (uint32_t)n), (uint32_t)((uint64_t)(uint32_t)x << (n & 31)));
        same("s_shl32t", k, s_shl32t((uint32_t)x, (uint32_t)(n & 31)), (uint32_t)((uint64_t)(uint32_t)x << (n & 31)));
        same("s_shl64m", k, s_shl64m((uint64_t)x, (uint64_t)n), (uint64_t)((uint64_t)(uint64_t)x << (n & 63)));
        same("s_shl64t", k, s_shl64t((uint64_t)x, (uint64_t)(n & 63)), (uint64_t)((uint64_t)(uint64_t)x << (n & 63)));
        same("s_lshr8m", k, s_lshr8m((uint8_t)x, (uint8_t)n), (uint8_t)((uint8_t)x >> (n & 7)));
        same("s_lshr8t", k, s_lshr8t((uint8_t)x, (uint8_t)(n & 7)), (uint8_t)((uint8_t)x >> (n & 7)));
        same("s_lshr16m", k, s_lshr16m((uint16_t)x, (uint16_t)n), (uint16_t)((uint16_t)x >> (n & 15)));
        same("s_lshr16t", k, s_lshr16t((uint16_t)x, (uint16_t)(n & 15)), (uint16_t)((uint16_t)x >> (n & 15)));
        same("s_lshr32m", k, s_lshr32m((uint32_t)x, (uint32_t)n), (uint32_t)((uint32_t)x >> (n & 31)));
        same("s_lshr32t", k, s_lshr32t((uint32_t)x, (uint32_t)(n & 31)), (uint32_t)((uint32_t)x >> (n & 31)));
        same("s_lshr64m", k, s_lshr64m((uint64_t)x, (uint64_t)n), (uint64_t)((uint64_t)x >> (n & 63)));
        same("s_lshr64t", k, s_lshr64t((uint64_t)x, (uint64_t)(n & 63)), (uint64_t)((uint64_t)x >> (n & 63)));
        same("s_ashr8m", k, s_ashr8m((uint8_t)x, (uint8_t)n), (uint8_t)((int8_t)(uint8_t)x >> (n & 7)));
        same("s_ashr8t", k, s_ashr8t((uint8_t)x, (uint8_t)(n & 7)), (uint8_t)((int8_t)(uint8_t)x >> (n & 7)));
        same("s_ashr16m", k, s_ashr16m((uint16_t)x, (uint16_t)n), (uint16_t)((int16_t)(uint16_t)x >> (n & 15)));
        same("s_ashr16t", k, s_ashr16t((uint16_t)x, (uint16_t)(n & 15)), (uint16_t)((int16_t)(uint16_t)x >> (n & 15)));
        same("s_ashr32m", k, s_ashr32m((uint32_t)x, (uint32_t)n), (uint32_t)((int32_t)(uint32_t)x >> (n & 31)));
        same("s_ashr32t", k, s_ashr32t((uint32_t)x, (uint32_t)(n & 31)), (uint32_t)((int32_t)(uint32_t)x >> (n & 31)));
        same("s_ashr64m", k, s_ashr64m((uint64_t)x, (uint64_t)n), (uint64_t)((int64_t)(uint64_t)x >> (n & 63)));
        same("s_ashr64t", k, s_ashr64t((uint64_t)x, (uint64_t)(n & 63)), (uint64_t)((int64_t)(uint64_t)x >> (n & 63)));
    }
}

static void loops(void) {
    unsigned char m[33 * 32], s[sizeof m];
    for (int n = 0; n <= 32; n += 1 + n / 4) {
        { static const int64_t v[] = {0, 1, 2, 3}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i64_0(m, n); for (int i = 0; i < (n + 1) * 4; i++) same("k_i64_0", i, raw(m + i * 8, 8), (uint64_t)(raw(s + i * 8, 8) + (i < n * 4 ? (uint64_t)v[i % 4] : 0))); }
        { static const int64_t v[] = {7, -1, -128, 127}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i64_1(m, n); for (int i = 0; i < (n + 1) * 4; i++) same("k_i64_1", i, raw(m + i * 8, 8), (uint64_t)(raw(s + i * 8, 8) + (i < n * 4 ? (uint64_t)v[i % 4] : 0))); }
        { static const int64_t v[] = {0, 0, 0, 0}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i64_2(m, n); for (int i = 0; i < (n + 1) * 4; i++) same("k_i64_2", i, raw(m + i * 8, 8), (uint64_t)(raw(s + i * 8, 8) + (i < n * 4 ? (uint64_t)v[i % 4] : 0))); }
        { static const int64_t v[] = {5, 4, 3, 1099511627776}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i64_3(m, n); for (int i = 0; i < (n + 1) * 4; i++) same("k_i64_3", i, raw(m + i * 8, 8), (uint64_t)(raw(s + i * 8, 8) + (i < n * 4 ? (uint64_t)v[i % 4] : 0))); }
        { static const int32_t v[] = {0, 1, 2, 3}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i32_0(m, n); for (int i = 0; i < (n + 1) * 4; i++) same("k_i32_0", i, raw(m + i * 4, 4), (uint32_t)(raw(s + i * 4, 4) + (i < n * 4 ? (uint64_t)v[i % 4] : 0))); }
        { static const int32_t v[] = {-4, -3, -2, -1}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i32_1(m, n); for (int i = 0; i < (n + 1) * 4; i++) same("k_i32_1", i, raw(m + i * 4, 4), (uint32_t)(raw(s + i * 4, 4) + (i < n * 4 ? (uint64_t)v[i % 4] : 0))); }
        { static const int32_t v[] = {100, 200, 250, 255}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i32_2(m, n); for (int i = 0; i < (n + 1) * 4; i++) same("k_i32_2", i, raw(m + i * 4, 4), (uint32_t)(raw(s + i * 4, 4) + (i < n * 4 ? (uint64_t)v[i % 4] : 0))); }
        { static const int32_t v[] = {1000, 1, 2, 3}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i32_3(m, n); for (int i = 0; i < (n + 1) * 4; i++) same("k_i32_3", i, raw(m + i * 4, 4), (uint32_t)(raw(s + i * 4, 4) + (i < n * 4 ? (uint64_t)v[i % 4] : 0))); }
        { static const int32_t v[] = {0, 1, 2, 3, 4, 5, 6, 7}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i32x8_0(m, n); for (int i = 0; i < (n + 1) * 8; i++) same("k_i32x8_0", i, raw(m + i * 4, 4), (uint32_t)(raw(s + i * 4, 4) + (i < n * 8 ? (uint64_t)v[i % 8] : 0))); }
        { static const int32_t v[] = {-1, 2, -3, 4, -5, 6, -7, 8}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i32x8_1(m, n); for (int i = 0; i < (n + 1) * 8; i++) same("k_i32x8_1", i, raw(m + i * 4, 4), (uint32_t)(raw(s + i * 4, 4) + (i < n * 8 ? (uint64_t)v[i % 8] : 0))); }
        { static const int16_t v[] = {0, 1, 2, 3, 4, 5, 6, 7}; for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            k_i16_0(m, n); for (int i = 0; i < (n + 1) * 8; i++) same("k_i16_0", i, raw(m + i * 2, 2), (uint16_t)(raw(s + i * 2, 2) + (i < n * 8 ? (uint64_t)v[i % 8] : 0))); }
        { for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            g_fneg_f32_4(m, n); for (int i = 0; i < (n + 1) * 4; i++) { uint64_t v = raw(s + i * 4, 4); same("g_fneg_f32_4", i, raw(m + i * 4, 4), i < n * 4 ? v ^ ((uint64_t)1 << 31) : v); } }
        { for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            g_fneg_f32_8(m, n); for (int i = 0; i < (n + 1) * 8; i++) { uint64_t v = raw(s + i * 4, 4); same("g_fneg_f32_8", i, raw(m + i * 4, 4), i < n * 8 ? v ^ ((uint64_t)1 << 31) : v); } }
        { for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            g_fneg_f64_2(m, n); for (int i = 0; i < (n + 1) * 2; i++) { uint64_t v = raw(s + i * 8, 8); same("g_fneg_f64_2", i, raw(m + i * 8, 8), i < n * 2 ? v ^ ((uint64_t)1 << 63) : v); } }
        { for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            g_fneg_f64_4(m, n); for (int i = 0; i < (n + 1) * 4; i++) { uint64_t v = raw(s + i * 8, 8); same("g_fneg_f64_4", i, raw(m + i * 8, 8), i < n * 4 ? v ^ ((uint64_t)1 << 63) : v); } }
        { for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            g_fabs_f32_4(m, n); for (int i = 0; i < (n + 1) * 4; i++) { uint64_t v = raw(s + i * 4, 4); same("g_fabs_f32_4", i, raw(m + i * 4, 4), i < n * 4 ? v & ~((uint64_t)1 << 31) : v); } }
        { for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            g_fabs_f32_8(m, n); for (int i = 0; i < (n + 1) * 8; i++) { uint64_t v = raw(s + i * 4, 4); same("g_fabs_f32_8", i, raw(m + i * 4, 4), i < n * 8 ? v & ~((uint64_t)1 << 31) : v); } }
        { for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            g_fabs_f64_2(m, n); for (int i = 0; i < (n + 1) * 2; i++) { uint64_t v = raw(s + i * 8, 8); same("g_fabs_f64_2", i, raw(m + i * 8, 8), i < n * 2 ? v & ~((uint64_t)1 << 63) : v); } }
        { for (size_t i = 0; i < sizeof m; i++) s[i] = m[i] = (unsigned char)rnd();
            g_fabs_f64_4(m, n); for (int i = 0; i < (n + 1) * 4; i++) { uint64_t v = raw(s + i * 8, 8); same("g_fabs_f64_4", i, raw(m + i * 8, 8), i < n * 4 ? v & ~((uint64_t)1 << 63) : v); } }
    }
}

static volatile uint64_t sink;
static void traps(void) {
#if !defined(_WIN32)
    for (int f = 0; f < 9; f++) {
        fflush(stdout);
        pid_t c = fork();
        if (c < 0) { failures++; return; }
        if (c == 0) {
            struct rlimit none = {0, 0};
            setrlimit(RLIMIT_CORE, &none);
            if (f == 0) sink = s_shl16t(3, 32768u);
            if (f == 1) sink = s_shl32t(3, 32u);
            if (f == 2) sink = s_shl64t(3, 9223372036854775808ull);
            if (f == 3) sink = s_lshr16t(3, 16u);
            if (f == 4) sink = s_lshr32t(3, 2147483648u);
            if (f == 5) sink = s_lshr64t(3, 64ull);
            if (f == 6) sink = s_ashr16t(3, 32768u);
            if (f == 7) sink = s_ashr32t(3, 32u);
            if (f == 8) sink = s_ashr64t(3, 9223372036854775808ull);
            _exit(0);
        }
        int st = 0;
        waitpid(c, &st, 0);
        same("shift trap", f, WIFSIGNALED(st) != 0, 1);
    }
#endif
}

int main(void) {
    masks();
    rounds();
    shifts();
    loops();
    traps();
    printf("lane_consts: %u checks, %u failures\n", checks, failures);
    return failures != 0;
}
