/* Reference functions and checks of wide_carry.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
static inline float BF32(u32 v) { float r; memcpy(&r, &v, 4); return r; }
static inline double BF64(u64 v) { double r; memcpy(&r, &v, 8); return r; }
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
#define MM(T, p, q, mx, num) ({ T a_ = (p), b_ = (q), r_; if (a_ != a_ || b_ != b_) r_ = !(num) || (a_ != a_ && b_ != b_) ? (T)__builtin_nan("") : a_ != a_ ? b_ : a_; else if (a_ == b_) r_ = (mx) ? (__builtin_signbit(a_) ? b_ : a_) : (__builtin_signbit(a_) ? a_ : b_); else r_ = (mx) ? (a_ > b_ ? a_ : b_) : (a_ < b_ ? a_ : b_); r_; })
static u16 ref_cb0_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = x ^ 3ull;
    u64 v1 = y * 3ull;
    u64 v2 = v1 + y;
    u64 v3 = v2 + x;
    u64 v4 = x & v0;
    u64 v5 = v2 + v2;
    u64 v6 = v0 + 5ull;
    u64 v7 = y & v1;
    u64 v8 = v6 * v5;
    u64 v9 = v5 ^ v1;
    u64 v10 = v9 - 3ull;
    u64 v11 = v5 ^ v2;
    u64 v12 = y + v0;
    u64 v13 = v0 * x;
    return (u16)v13;
}
static u16 ref_cb0_f1(u64 x, u64 y) {
    u64 v0 = y | y;
    u64 v1 = y + y;
    u64 v2 = x + 255ull;
    return (u16)v2;
}
static u64 ref_cb0_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u32, a, i), s); ST(u16, d, i, r); s += (u64)(int64_t)(int16_t)r; } return s; }
static u64 ref_cb0_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int16_t)f(x, y); return w ^ (u64)(int64_t)(int16_t)g(w, x); }
int64_t cb_0(const void *, void *, intptr_t);
static int64_t ref_cb_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb0_each(a, d, n, ref_cb0_f1, s);
    s = ref_cb0_each(a, d, n, ref_cb0_f0, s);
    s = (u64)(int64_t)(int16_t)ref_cb0_f0(x0, s);
    s = ref_cb0_each(a, d, n, ref_cb0_f1, s);
    s = ref_cb0_each(a, d, n, ((x0 & 8) == 0 ? ref_cb0_f1 : ref_cb0_f1), s);
    return (int64_t)s;
}
static u32 ref_cb1_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb1_f0((x - 1) >> 1, y + x);
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = x + 5ull;
    u64 v1 = x + 1000003ull;
    return (u32)v1;
}
static u32 ref_cb1_f1(u64 x, u64 y) {
    u64 v0 = y & x;
    u64 v1 = v0 & y;
    u64 v2 = v1 * 1000003ull;
    u64 v3 = v1 + x;
    u64 v4 = v1 - v0;
    u64 v5 = x + 5ull;
    u64 v6 = v3 & y;
    u64 v7 = v4 - v3;
    u64 v8 = v5 + v5;
    u64 v9 = v5 * 1000003ull;
    u64 v10 = y | 255ull;
    u64 v11 = v9 - v1;
    u64 v12 = v6 ^ v9;
    u64 v13 = x & v8;
    return (u32)v13;
}
static u32 ref_cb1_f2(u64 x, u64 y) {
    u64 v0 = y - x;
    u64 v1 = v0 ^ v0;
    u64 v2 = y - 1000003ull;
    return (u32)v2;
}
static u64 ref_cb1_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u64, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb1_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_1(const void *, void *, intptr_t);
static int64_t ref_cb_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb1_two(ref_cb1_f1, ref_cb1_f1, x0, s);
    s = ref_cb1_each(a, d, n, ((x0 & 1) == 0 ? ref_cb1_f2 : ref_cb1_f1), s);
    s = ref_cb1_each(a, d, n, ref_cb1_f0, s);
    return (int64_t)s;
}
static u64 ref_cb2_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = y | x;
    u64 v1 = v0 - x;
    u64 v2 = v0 + v1;
    u64 v3 = x | y;
    u64 v4 = x - 1000003ull;
    u64 v5 = v4 & v3;
    return (u64)v5;
}
static u64 ref_cb2_f1(u64 x, u64 y) {
    u64 v0 = x | x;
    return (u64)v0;
}
static u64 ref_cb2_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u64, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb2_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_2(const void *, void *, intptr_t);
static int64_t ref_cb_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb2_each(a, d, n, ref_cb2_f0, s);
    s = ref_cb2_each(a, d, n, ((x0 & 2) == 0 ? ref_cb2_f0 : ref_cb2_f1), s);
    return (int64_t)s;
}
static u8 ref_cb3_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb3_f0((x - 1) >> 1, y + x);
    u64 v0 = y & x;
    u64 v1 = x * 5ull;
    u64 v2 = y - v1;
    u64 v3 = x & v0;
    u64 v4 = v2 & x;
    u64 v5 = x - 5ull;
    u64 v6 = y & x;
    u64 v7 = y * v6;
    u64 v8 = v1 | v5;
    u64 v9 = v5 & v6;
    u64 v10 = v2 & 5ull;
    u64 v11 = y * 1000003ull;
    u64 v12 = v1 * v1;
    u64 v13 = v10 + v9;
    return (u8)v13;
}
static u8 ref_cb3_f1(u64 x, u64 y) {
    u64 v0 = y - y;
    u64 v1 = x | x;
    return (u8)v1;
}
static u8 ref_cb3_f2(u64 x, u64 y) {
    u64 v0 = y * 5ull;
    u64 v1 = v0 ^ y;
    u64 v2 = v1 | 3ull;
    u64 v3 = v2 ^ x;
    u64 v4 = y + 3ull;
    u64 v5 = v4 - 255ull;
    return (u8)v5;
}
static u64 ref_cb3_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u64, a, i), s); ST(u8, d, i, r); s += (u64)(int64_t)(int8_t)r; } return s; }
static u64 ref_cb3_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int8_t)f(x, y); return w ^ (u64)(int64_t)(int8_t)g(w, x); }
int64_t cb_3(const void *, void *, intptr_t);
static int64_t ref_cb_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb3_each(a, d, n, ref_cb3_f2, s);
    s = (u64)(int64_t)(int8_t)ref_cb3_f2(x0, s);
    s = (u64)(int64_t)(int8_t)((x0 & 1) == 0 ? ref_cb3_f1 : ref_cb3_f2)(x0, s);
    s = ref_cb3_each(a, d, n, ref_cb3_f0, s);
    s = ref_cb3_each(a, d, n, ((x0 & 1) == 0 ? ref_cb3_f1 : ref_cb3_f1), s);
    return (int64_t)s;
}
static u32 ref_cb4_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb4_f0((x - 1) >> 1, y + x);
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = x + 5ull;
    return (u32)v0;
}
static u32 ref_cb4_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = x ^ 1000003ull;
    u64 v1 = x ^ 3ull;
    u64 v2 = y & y;
    return (u32)v2;
}
static u64 ref_cb4_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u64, a, i), s); s += (u64)(int64_t)(int32_t)r; } return s; }
static u64 ref_cb4_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int32_t)f(x, y); return w ^ (u64)(int64_t)(int32_t)g(w, x); }
int64_t cb_4(const void *, void *, intptr_t);
static int64_t ref_cb_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = (u64)(int64_t)(int32_t)ref_cb4_f1(x0, s);
    s = (u64)(int64_t)(int32_t)ref_cb4_f1(x0, s);
    s = ref_cb4_each(a, d, n, ref_cb4_f0, s);
    s = ref_cb4_two(((x0 & 1) == 0 ? ref_cb4_f0 : ref_cb4_f0), ref_cb4_f1, x0, s);
    s = (u64)(int64_t)(int32_t)ref_cb4_f0(x0, s);
    return (int64_t)s;
}
static u64 ref_cb5_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb5_f0((x - 1) >> 1, y + x);
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x * 5ull;
    u64 v1 = x ^ y;
    u64 v2 = v0 - 3ull;
    return (u64)v2;
}
static u64 ref_cb5_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = y ^ x;
    return (u64)v0;
}
static u64 ref_cb5_f2(u64 x, u64 y) {
    u64 v0 = x - 1000003ull;
    u64 v1 = y ^ x;
    u64 v2 = y | v0;
    return (u64)v2;
}
static u64 ref_cb5_f3(u64 x, u64 y) {
    u64 v0 = x + x;
    u64 v1 = v0 & v0;
    u64 v2 = y + 3ull;
    return (u64)v2;
}
static u64 ref_cb5_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u8, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb5_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_5(const void *, void *, intptr_t);
static int64_t ref_cb_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb5_two(ref_cb5_f0, ref_cb5_f1, x0, s);
    s = ref_cb5_each(a, d, n, ref_cb5_f0, s);
    s = ref_cb5_each(a, d, n, ref_cb5_f0, s);
    s = ref_cb5_each(a, d, n, ref_cb5_f3, s);
    s = ref_cb5_two(ref_cb5_f2, ((x0 & 2) == 0 ? ref_cb5_f1 : ref_cb5_f3), x0, s);
    return (int64_t)s;
}
static u8 ref_cb6_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb6_f0((x - 1) >> 1, y + x);
    u64 v0 = x + 5ull;
    u64 v1 = v0 | v0;
    u64 v2 = x * 3ull;
    u64 v3 = x | 5ull;
    u64 v4 = v2 ^ v1;
    u64 v5 = x & v0;
    u64 v6 = v5 + 255ull;
    u64 v7 = v6 * 255ull;
    u64 v8 = v1 + v0;
    u64 v9 = v2 ^ v7;
    u64 v10 = v6 ^ 3ull;
    u64 v11 = v5 * 1000003ull;
    u64 v12 = v5 | 1000003ull;
    u64 v13 = v0 * 255ull;
    return (u8)v13;
}
static u8 ref_cb6_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u8)(y - x);
    u64 v0 = y + x;
    u64 v1 = y ^ 255ull;
    u64 v2 = x ^ v0;
    return (u8)v2;
}
static u64 ref_cb6_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u32, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb6_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_6(const void *, void *, intptr_t);
static int64_t ref_cb_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb6_each(a, d, n, ref_cb6_f0, s);
    s = ref_cb6_each(a, d, n, ref_cb6_f1, s);
    s = ref_cb6_each(a, d, n, ((x0 & 8) == 0 ? ref_cb6_f1 : ref_cb6_f1), s);
    return (int64_t)s;
}
static u8 ref_cb7_f0(u64 x, u64 y) {
    u64 v0 = x | 255ull;
    u64 v1 = v0 - y;
    u64 v2 = v0 ^ v0;
    u64 v3 = y ^ v2;
    u64 v4 = x - 5ull;
    u64 v5 = v4 * v1;
    u64 v6 = v5 * 5ull;
    u64 v7 = v0 ^ 3ull;
    u64 v8 = v2 & x;
    u64 v9 = v4 * 1000003ull;
    u64 v10 = v2 ^ 3ull;
    u64 v11 = v3 - 5ull;
    u64 v12 = v1 * v8;
    u64 v13 = v2 + x;
    return (u8)v13;
}
static u8 ref_cb7_f1(u64 x, u64 y) {
    u64 v0 = y + y;
    u64 v1 = v0 * x;
    u64 v2 = y - x;
    u64 v3 = v1 + x;
    u64 v4 = y & v3;
    u64 v5 = y | v2;
    u64 v6 = y + v2;
    u64 v7 = v1 * v1;
    u64 v8 = x + 255ull;
    u64 v9 = v3 | v5;
    u64 v10 = v6 - v4;
    u64 v11 = v2 + v1;
    u64 v12 = v8 | 1000003ull;
    u64 v13 = v8 * v1;
    return (u8)v13;
}
static u8 ref_cb7_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u8)(y - x);
    u64 v0 = y | 1000003ull;
    u64 v1 = y | x;
    u64 v2 = y ^ y;
    u64 v3 = v0 ^ v2;
    u64 v4 = y - v1;
    u64 v5 = x & 5ull;
    return (u8)v5;
}
static u64 ref_cb7_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u64, a, i), s); ST(u8, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb7_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_7(const void *, void *, intptr_t);
static int64_t ref_cb_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = (u64)ref_cb7_f0(x0, s);
    return (int64_t)s;
}
static u8 ref_cb8_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb8_f0((x - 1) >> 1, y + x);
    if ((int64_t)x < (int64_t)y) return (u8)(y - x);
    u64 v0 = x | 1000003ull;
    u64 v1 = v0 * y;
    return (u8)v1;
}
static u8 ref_cb8_f1(u64 x, u64 y) {
    u64 v0 = y * 3ull;
    return (u8)v0;
}
static u8 ref_cb8_f2(u64 x, u64 y) {
    u64 v0 = y + 3ull;
    u64 v1 = v0 * 5ull;
    u64 v2 = v1 + y;
    return (u8)v2;
}
static u64 ref_cb8_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u8, a, i), s); ST(u8, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb8_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_8(const void *, void *, intptr_t);
static int64_t ref_cb_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb8_each(a, d, n, ((x0 & 2) == 0 ? ref_cb8_f0 : ref_cb8_f0), s);
    s = ref_cb8_each(a, d, n, ((x0 & 2) == 0 ? ref_cb8_f0 : ref_cb8_f1), s);
    s = ref_cb8_two(ref_cb8_f2, ref_cb8_f2, x0, s);
    s = ref_cb8_two(ref_cb8_f1, ((x0 & 1) == 0 ? ref_cb8_f2 : ref_cb8_f2), x0, s);
    s = ref_cb8_two(((x0 & 2) == 0 ? ref_cb8_f0 : ref_cb8_f0), ((x0 & 2) == 0 ? ref_cb8_f1 : ref_cb8_f1), x0, s);
    return (int64_t)s;
}
static u64 ref_cb9_f0(u64 x, u64 y) {
    u64 v0 = x | x;
    u64 v1 = y ^ y;
    return (u64)v1;
}
static u64 ref_cb9_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x - x;
    u64 v1 = y & x;
    u64 v2 = x + 255ull;
    u64 v3 = v1 * 1000003ull;
    u64 v4 = v1 * v3;
    u64 v5 = v4 | v4;
    return (u64)v5;
}
static u64 ref_cb9_f2(u64 x, u64 y) {
    u64 v0 = y ^ 255ull;
    u64 v1 = x - 5ull;
    u64 v2 = y ^ 3ull;
    u64 v3 = y & x;
    u64 v4 = x + v1;
    u64 v5 = y * x;
    u64 v6 = v1 + v1;
    u64 v7 = v1 + v6;
    u64 v8 = v5 & 255ull;
    u64 v9 = v7 | 255ull;
    u64 v10 = v3 - v1;
    u64 v11 = x & x;
    u64 v12 = v4 | v0;
    u64 v13 = y - v10;
    return (u64)v13;
}
static u64 ref_cb9_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u8, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb9_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_9(const void *, void *, intptr_t);
static int64_t ref_cb_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb9_two(ref_cb9_f2, ref_cb9_f0, x0, s);
    s = ref_cb9_each(a, d, n, ref_cb9_f1, s);
    s = ref_cb9_each(a, d, n, ref_cb9_f1, s);
    s = ref_cb9_two(ref_cb9_f0, ref_cb9_f1, x0, s);
    s = ref_cb9_each(a, d, n, ((x0 & 8) == 0 ? ref_cb9_f0 : ref_cb9_f1), s);
    return (int64_t)s;
}
static u16 ref_cb10_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb10_f0((x - 1) >> 1, y + x);
    u64 v0 = x + y;
    u64 v1 = x - x;
    u64 v2 = v1 + 255ull;
    u64 v3 = v0 - 5ull;
    u64 v4 = v1 - y;
    u64 v5 = x * x;
    return (u16)v5;
}
static u16 ref_cb10_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = x | y;
    u64 v1 = x * 5ull;
    u64 v2 = v1 & 5ull;
    u64 v3 = y - x;
    u64 v4 = v3 + 255ull;
    u64 v5 = v1 & v3;
    u64 v6 = v1 * v3;
    u64 v7 = v5 - x;
    u64 v8 = v5 * v5;
    u64 v9 = v5 - 1000003ull;
    u64 v10 = v0 ^ 1000003ull;
    u64 v11 = v5 & x;
    u64 v12 = y | v10;
    u64 v13 = y + v8;
    return (u16)v13;
}
static u64 ref_cb10_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u8, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb10_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_10(const void *, void *, intptr_t);
static int64_t ref_cb_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = (u64)ref_cb10_f0(x0, s);
    return (int64_t)s;
}
static u16 ref_cb11_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb11_f0((x - 1) >> 1, y + x);
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = y - y;
    u64 v1 = y - v0;
    u64 v2 = v1 - 255ull;
    return (u16)v2;
}
static u16 ref_cb11_f1(u64 x, u64 y) {
    u64 v0 = y | 255ull;
    u64 v1 = y + v0;
    return (u16)v1;
}
static u64 ref_cb11_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u64, a, i), s); ST(u16, d, i, r); s += (u64)(int64_t)(int16_t)r; } return s; }
static u64 ref_cb11_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int16_t)f(x, y); return w ^ (u64)(int64_t)(int16_t)g(w, x); }
int64_t cb_11(const void *, void *, intptr_t);
static int64_t ref_cb_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb11_two(((x0 & 8) == 0 ? ref_cb11_f1 : ref_cb11_f1), ref_cb11_f1, x0, s);
    return (int64_t)s;
}
static u64 ref_cb12_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x * x;
    u64 v1 = x ^ y;
    u64 v2 = v0 | 3ull;
    return (u64)v2;
}
static u64 ref_cb12_f1(u64 x, u64 y) {
    u64 v0 = y + 5ull;
    u64 v1 = v0 + 3ull;
    u64 v2 = v0 ^ v0;
    u64 v3 = v1 & 255ull;
    u64 v4 = v0 & 1000003ull;
    u64 v5 = v4 - 5ull;
    return (u64)v5;
}
static u64 ref_cb12_f2(u64 x, u64 y) {
    u64 v0 = y ^ x;
    u64 v1 = v0 ^ v0;
    u64 v2 = v1 - 5ull;
    return (u64)v2;
}
static u64 ref_cb12_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u8, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb12_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_12(const void *, void *, intptr_t);
static int64_t ref_cb_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb12_two(ref_cb12_f0, ref_cb12_f0, x0, s);
    s = ref_cb12_each(a, d, n, ((x0 & 2) == 0 ? ref_cb12_f2 : ref_cb12_f0), s);
    return (int64_t)s;
}
static u64 ref_cb13_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb13_f0((x - 1) >> 1, y + x);
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x ^ y;
    u64 v1 = x * v0;
    u64 v2 = x | 1000003ull;
    return (u64)v2;
}
static u64 ref_cb13_f1(u64 x, u64 y) {
    u64 v0 = x ^ 255ull;
    return (u64)v0;
}
static u64 ref_cb13_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = y ^ x;
    u64 v1 = x - x;
    u64 v2 = y - y;
    u64 v3 = v0 & v1;
    u64 v4 = v3 | v1;
    u64 v5 = v3 + v1;
    return (u64)v5;
}
static u64 ref_cb13_f3(u64 x, u64 y) {
    u64 v0 = x * 3ull;
    u64 v1 = x + v0;
    u64 v2 = v0 - 3ull;
    return (u64)v2;
}
static u64 ref_cb13_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u8, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb13_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_13(const void *, void *, intptr_t);
static int64_t ref_cb_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb13_two(ref_cb13_f0, ref_cb13_f2, x0, s);
    return (int64_t)s;
}
static u64 ref_cb14_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x + x;
    u64 v1 = v0 + 255ull;
    return (u64)v1;
}
static u64 ref_cb14_f1(u64 x, u64 y) {
    u64 v0 = y ^ 255ull;
    u64 v1 = y ^ x;
    return (u64)v1;
}
static u64 ref_cb14_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u8, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb14_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_14(const void *, void *, intptr_t);
static int64_t ref_cb_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb14_each(a, d, n, ref_cb14_f1, s);
    s = ref_cb14_each(a, d, n, ref_cb14_f1, s);
    s = ref_cb14_two(ref_cb14_f0, ((x0 & 8) == 0 ? ref_cb14_f0 : ref_cb14_f0), x0, s);
    s = ref_cb14_each(a, d, n, ref_cb14_f1, s);
    s = ref_cb14_two(ref_cb14_f0, ref_cb14_f0, x0, s);
    return (int64_t)s;
}
static u8 ref_cb15_f0(u64 x, u64 y) {
    u64 v0 = y & 255ull;
    u64 v1 = x | 5ull;
    u64 v2 = x * 3ull;
    u64 v3 = v1 * v1;
    u64 v4 = x ^ 5ull;
    u64 v5 = v2 & v1;
    u64 v6 = v1 * 5ull;
    u64 v7 = v3 & v5;
    u64 v8 = v3 - v5;
    u64 v9 = v2 & 5ull;
    u64 v10 = v8 | 5ull;
    u64 v11 = v2 | 5ull;
    u64 v12 = v1 | v7;
    u64 v13 = v0 - 255ull;
    return (u8)v13;
}
static u8 ref_cb15_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u8)(y - x);
    u64 v0 = x - x;
    u64 v1 = y | 255ull;
    return (u8)v1;
}
static u8 ref_cb15_f2(u64 x, u64 y) {
    u64 v0 = y - 1000003ull;
    return (u8)v0;
}
static u64 ref_cb15_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u32, a, i), s); s += (u64)(int64_t)(int8_t)r; } return s; }
static u64 ref_cb15_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int8_t)f(x, y); return w ^ (u64)(int64_t)(int8_t)g(w, x); }
int64_t cb_15(const void *, void *, intptr_t);
static int64_t ref_cb_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb15_each(a, d, n, ref_cb15_f1, s);
    s = ref_cb15_two(ref_cb15_f2, ((x0 & 8) == 0 ? ref_cb15_f1 : ref_cb15_f2), x0, s);
    s = ref_cb15_each(a, d, n, ref_cb15_f2, s);
    return (int64_t)s;
}
static u16 ref_cb16_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb16_f0((x - 1) >> 1, y + x);
    u64 v0 = y ^ 3ull;
    u64 v1 = y | y;
    u64 v2 = v1 * v1;
    u64 v3 = y | 255ull;
    u64 v4 = v1 + v0;
    u64 v5 = y | 5ull;
    return (u16)v5;
}
static u16 ref_cb16_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = y & y;
    u64 v1 = y | x;
    return (u16)v1;
}
static u16 ref_cb16_f2(u64 x, u64 y) {
    u64 v0 = x | 255ull;
    u64 v1 = y * 3ull;
    u64 v2 = v1 | 255ull;
    u64 v3 = v0 | v2;
    u64 v4 = v1 * 5ull;
    u64 v5 = v4 + v1;
    u64 v6 = v1 - v4;
    u64 v7 = v2 & 5ull;
    u64 v8 = v1 ^ v2;
    u64 v9 = v8 - x;
    u64 v10 = v2 ^ 5ull;
    u64 v11 = v5 * v7;
    u64 v12 = v8 ^ v2;
    u64 v13 = x + v10;
    return (u16)v13;
}
static u64 ref_cb16_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u64, a, i), s); s += (u64)(int64_t)(int16_t)r; } return s; }
static u64 ref_cb16_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int16_t)f(x, y); return w ^ (u64)(int64_t)(int16_t)g(w, x); }
int64_t cb_16(const void *, void *, intptr_t);
static int64_t ref_cb_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = (u64)(int64_t)(int16_t)ref_cb16_f2(x0, s);
    return (int64_t)s;
}
static u32 ref_cb17_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = x - 5ull;
    u64 v1 = x - 1000003ull;
    u64 v2 = x | y;
    u64 v3 = y & v1;
    u64 v4 = x & v0;
    u64 v5 = v4 - v1;
    u64 v6 = v5 * 5ull;
    u64 v7 = v0 & v0;
    u64 v8 = v5 | v2;
    u64 v9 = v3 * 1000003ull;
    u64 v10 = v8 ^ x;
    u64 v11 = v8 | v10;
    u64 v12 = v6 * v10;
    u64 v13 = x - 1000003ull;
    return (u32)v13;
}
static u32 ref_cb17_f1(u64 x, u64 y) {
    u64 v0 = y & y;
    u64 v1 = y ^ 3ull;
    u64 v2 = v1 * v0;
    return (u32)v2;
}
static u64 ref_cb17_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u64, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb17_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_17(const void *, void *, intptr_t);
static int64_t ref_cb_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb17_two(ref_cb17_f1, ref_cb17_f0, x0, s);
    return (int64_t)s;
}
static u8 ref_cb18_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb18_f0((x - 1) >> 1, y + x);
    u64 v0 = x * 255ull;
    u64 v1 = x * v0;
    u64 v2 = v1 & 5ull;
    u64 v3 = v1 | x;
    u64 v4 = x * 3ull;
    u64 v5 = v4 - v2;
    u64 v6 = v2 - 1000003ull;
    u64 v7 = v4 & v5;
    u64 v8 = x + v7;
    u64 v9 = v4 * x;
    u64 v10 = v7 & v5;
    u64 v11 = v6 + v8;
    u64 v12 = v0 | 3ull;
    u64 v13 = v8 | 3ull;
    return (u8)v13;
}
static u8 ref_cb18_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u8)(y - x);
    u64 v0 = y | y;
    return (u8)v0;
}
static u8 ref_cb18_f2(u64 x, u64 y) {
    u64 v0 = y | 5ull;
    return (u8)v0;
}
static u8 ref_cb18_f3(u64 x, u64 y) {
    u64 v0 = y | x;
    u64 v1 = x + v0;
    u64 v2 = x * v0;
    u64 v3 = y * 3ull;
    u64 v4 = v2 | v1;
    u64 v5 = y + 255ull;
    return (u8)v5;
}
static u64 ref_cb18_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u32, a, i), s); ST(u8, d, i, r); s += (u64)(int64_t)(int8_t)r; } return s; }
static u64 ref_cb18_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int8_t)f(x, y); return w ^ (u64)(int64_t)(int8_t)g(w, x); }
int64_t cb_18(const void *, void *, intptr_t);
static int64_t ref_cb_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb18_each(a, d, n, ((x0 & 2) == 0 ? ref_cb18_f2 : ref_cb18_f2), s);
    s = ref_cb18_two(((x0 & 1) == 0 ? ref_cb18_f2 : ref_cb18_f0), ref_cb18_f2, x0, s);
    s = ref_cb18_two(ref_cb18_f1, ((x0 & 8) == 0 ? ref_cb18_f1 : ref_cb18_f2), x0, s);
    s = ref_cb18_each(a, d, n, ref_cb18_f0, s);
    s = (u64)(int64_t)(int8_t)ref_cb18_f1(x0, s);
    return (int64_t)s;
}
static u32 ref_cb19_f0(u64 x, u64 y) {
    u64 v0 = y & y;
    u64 v1 = v0 & 1000003ull;
    return (u32)v1;
}
static u32 ref_cb19_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = y & y;
    u64 v1 = x ^ y;
    return (u32)v1;
}
static u32 ref_cb19_f2(u64 x, u64 y) {
    u64 v0 = x - y;
    u64 v1 = v0 ^ v0;
    u64 v2 = y - 5ull;
    return (u32)v2;
}
static u32 ref_cb19_f3(u64 x, u64 y) {
    u64 v0 = y * 5ull;
    u64 v1 = y ^ y;
    u64 v2 = x - 255ull;
    return (u32)v2;
}
static u64 ref_cb19_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u8, a, i), s); ST(u32, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb19_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_19(const void *, void *, intptr_t);
static int64_t ref_cb_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb19_each(a, d, n, ref_cb19_f3, s);
    s = (u64)ref_cb19_f2(x0, s);
    return (int64_t)s;
}
static u32 ref_cb20_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb20_f0((x - 1) >> 1, y + x);
    u64 v0 = x * 3ull;
    u64 v1 = v0 ^ y;
    return (u32)v1;
}
static u32 ref_cb20_f1(u64 x, u64 y) {
    u64 v0 = y + 3ull;
    u64 v1 = x | v0;
    u64 v2 = y * v0;
    u64 v3 = y - v0;
    u64 v4 = x & 3ull;
    u64 v5 = v2 | 1000003ull;
    u64 v6 = v3 + v2;
    u64 v7 = v5 | 3ull;
    u64 v8 = v2 * v3;
    u64 v9 = v0 * v0;
    u64 v10 = x * 5ull;
    u64 v11 = v1 + 255ull;
    u64 v12 = v5 + 1000003ull;
    u64 v13 = y * v3;
    return (u32)v13;
}
static u32 ref_cb20_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = x ^ 5ull;
    u64 v1 = y & y;
    u64 v2 = v0 * 1000003ull;
    return (u32)v2;
}
static u64 ref_cb20_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u8, a, i), s); ST(u32, d, i, r); s += (u64)(int64_t)(int32_t)r; } return s; }
static u64 ref_cb20_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int32_t)f(x, y); return w ^ (u64)(int64_t)(int32_t)g(w, x); }
int64_t cb_20(const void *, void *, intptr_t);
static int64_t ref_cb_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb20_each(a, d, n, ref_cb20_f1, s);
    s = (u64)(int64_t)(int32_t)ref_cb20_f1(x0, s);
    return (int64_t)s;
}
static u16 ref_cb21_f0(u64 x, u64 y) {
    u64 v0 = y - y;
    return (u16)v0;
}
static u16 ref_cb21_f1(u64 x, u64 y) {
    u64 v0 = y ^ 1000003ull;
    return (u16)v0;
}
static u16 ref_cb21_f2(u64 x, u64 y) {
    u64 v0 = x | y;
    u64 v1 = y & 5ull;
    u64 v2 = v0 - 255ull;
    return (u16)v2;
}
static u64 ref_cb21_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u64, a, i), s); ST(u16, d, i, r); s += (u64)(int64_t)(int16_t)r; } return s; }
static u64 ref_cb21_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int16_t)f(x, y); return w ^ (u64)(int64_t)(int16_t)g(w, x); }
int64_t cb_21(const void *, void *, intptr_t);
static int64_t ref_cb_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb21_each(a, d, n, ref_cb21_f0, s);
    s = ref_cb21_each(a, d, n, ref_cb21_f0, s);
    return (int64_t)s;
}
static u64 ref_cb22_f0(u64 x, u64 y) {
    u64 v0 = x - x;
    u64 v1 = x + v0;
    u64 v2 = v1 | 3ull;
    return (u64)v2;
}
static u64 ref_cb22_f1(u64 x, u64 y) {
    u64 v0 = x + 1000003ull;
    u64 v1 = v0 ^ x;
    u64 v2 = v0 + v0;
    u64 v3 = x ^ 1000003ull;
    u64 v4 = v0 | v0;
    u64 v5 = v4 * v0;
    return (u64)v5;
}
static u64 ref_cb22_f2(u64 x, u64 y) {
    u64 v0 = y & 3ull;
    u64 v1 = x - 5ull;
    u64 v2 = v0 & 3ull;
    u64 v3 = y ^ v2;
    u64 v4 = v1 & v3;
    u64 v5 = v0 + 5ull;
    return (u64)v5;
}
static u64 ref_cb22_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u64, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb22_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_22(const void *, void *, intptr_t);
static int64_t ref_cb_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb22_each(a, d, n, ref_cb22_f0, s);
    s = ref_cb22_each(a, d, n, ref_cb22_f0, s);
    s = ref_cb22_two(ref_cb22_f0, ref_cb22_f2, x0, s);
    return (int64_t)s;
}
static u64 ref_cb23_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x * 3ull;
    u64 v1 = x ^ v0;
    u64 v2 = v0 * v0;
    u64 v3 = v0 - 1000003ull;
    u64 v4 = v2 - v0;
    u64 v5 = v2 | 3ull;
    u64 v6 = v4 * 3ull;
    u64 v7 = v2 | v6;
    u64 v8 = x & 3ull;
    u64 v9 = x * 5ull;
    u64 v10 = v2 ^ 5ull;
    u64 v11 = v6 ^ v5;
    u64 v12 = v0 * 3ull;
    u64 v13 = v2 * 255ull;
    return (u64)v13;
}
static u64 ref_cb23_f1(u64 x, u64 y) {
    u64 v0 = x | x;
    u64 v1 = y * v0;
    u64 v2 = v0 + 5ull;
    u64 v3 = v2 & 1000003ull;
    u64 v4 = v0 - v0;
    u64 v5 = v1 ^ 255ull;
    return (u64)v5;
}
static u64 ref_cb23_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x & y;
    u64 v1 = v0 * y;
    return (u64)v1;
}
static u64 ref_cb23_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u64, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb23_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_23(const void *, void *, intptr_t);
static int64_t ref_cb_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb23_each(a, d, n, ref_cb23_f1, s);
    s = ref_cb23_two(ref_cb23_f2, ((x0 & 1) == 0 ? ref_cb23_f1 : ref_cb23_f2), x0, s);
    return (int64_t)s;
}
static u32 ref_cb24_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb24_f0((x - 1) >> 1, y + x);
    u64 v0 = y + y;
    u64 v1 = v0 + y;
    return (u32)v1;
}
static u32 ref_cb24_f1(u64 x, u64 y) {
    u64 v0 = x * 1000003ull;
    u64 v1 = y ^ y;
    u64 v2 = v1 | x;
    return (u32)v2;
}
static u32 ref_cb24_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = y * x;
    u64 v1 = x * 1000003ull;
    u64 v2 = v0 ^ 5ull;
    u64 v3 = v1 + 3ull;
    u64 v4 = v1 ^ v2;
    u64 v5 = v1 & v1;
    return (u32)v5;
}
static u32 ref_cb24_f3(u64 x, u64 y) {
    u64 v0 = y + 3ull;
    u64 v1 = y & v0;
    u64 v2 = y - v1;
    return (u32)v2;
}
static u64 ref_cb24_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u64, a, i), s); s += (u64)(int64_t)(int32_t)r; } return s; }
static u64 ref_cb24_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int32_t)f(x, y); return w ^ (u64)(int64_t)(int32_t)g(w, x); }
int64_t cb_24(const void *, void *, intptr_t);
static int64_t ref_cb_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb24_each(a, d, n, ref_cb24_f1, s);
    return (int64_t)s;
}
static u32 ref_cb25_f0(u64 x, u64 y) {
    u64 v0 = y | y;
    return (u32)v0;
}
static u32 ref_cb25_f1(u64 x, u64 y) {
    u64 v0 = x * x;
    u64 v1 = v0 + v0;
    return (u32)v1;
}
static u64 ref_cb25_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u64, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb25_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_25(const void *, void *, intptr_t);
static int64_t ref_cb_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb25_two(ref_cb25_f0, ((x0 & 1) == 0 ? ref_cb25_f0 : ref_cb25_f1), x0, s);
    return (int64_t)s;
}
static u8 ref_cb26_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb26_f0((x - 1) >> 1, y + x);
    u64 v0 = y | x;
    u64 v1 = x - v0;
    u64 v2 = x + 3ull;
    u64 v3 = v2 * v2;
    u64 v4 = x | v3;
    u64 v5 = v0 - 5ull;
    u64 v6 = x ^ 3ull;
    u64 v7 = v5 & 1000003ull;
    u64 v8 = v4 & 3ull;
    u64 v9 = v1 - 5ull;
    u64 v10 = v7 - x;
    u64 v11 = v5 ^ 1000003ull;
    u64 v12 = v5 + 5ull;
    u64 v13 = v9 & 5ull;
    return (u8)v13;
}
static u8 ref_cb26_f1(u64 x, u64 y) {
    u64 v0 = x - 5ull;
    u64 v1 = x ^ 1000003ull;
    return (u8)v1;
}
static u8 ref_cb26_f2(u64 x, u64 y) {
    u64 v0 = y * x;
    u64 v1 = y & 5ull;
    u64 v2 = v0 ^ 5ull;
    u64 v3 = x ^ y;
    u64 v4 = x - v2;
    u64 v5 = y & v1;
    return (u8)v5;
}
static u64 ref_cb26_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u8, a, i), s); ST(u8, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb26_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_26(const void *, void *, intptr_t);
static int64_t ref_cb_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb26_two(ref_cb26_f2, ref_cb26_f2, x0, s);
    s = ref_cb26_each(a, d, n, ref_cb26_f1, s);
    return (int64_t)s;
}
static u16 ref_cb27_f0(u64 x, u64 y) {
    u64 v0 = y & y;
    u64 v1 = x - v0;
    u64 v2 = v0 | x;
    u64 v3 = v2 - 255ull;
    u64 v4 = x | 5ull;
    u64 v5 = v3 + v2;
    return (u16)v5;
}
static u16 ref_cb27_f1(u64 x, u64 y) {
    u64 v0 = x | 255ull;
    u64 v1 = x | 1000003ull;
    return (u16)v1;
}
static u16 ref_cb27_f2(u64 x, u64 y) {
    u64 v0 = x ^ 5ull;
    u64 v1 = v0 | 255ull;
    u64 v2 = v1 - v0;
    u64 v3 = x - 255ull;
    u64 v4 = v2 | v3;
    u64 v5 = v1 + 5ull;
    return (u16)v5;
}
static u16 ref_cb27_f3(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = x & x;
    u64 v1 = x & v0;
    u64 v2 = v1 | 255ull;
    u64 v3 = v0 + y;
    u64 v4 = x ^ v0;
    u64 v5 = x * v3;
    return (u16)v5;
}
static u64 ref_cb27_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u64, a, i), s); ST(u16, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb27_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_27(const void *, void *, intptr_t);
static int64_t ref_cb_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb27_each(a, d, n, ((x0 & 8) == 0 ? ref_cb27_f3 : ref_cb27_f3), s);
    s = ref_cb27_each(a, d, n, ref_cb27_f1, s);
    s = ref_cb27_each(a, d, n, ref_cb27_f1, s);
    s = ref_cb27_each(a, d, n, ref_cb27_f2, s);
    s = ref_cb27_each(a, d, n, ref_cb27_f1, s);
    return (int64_t)s;
}
static u16 ref_cb28_f0(u64 x, u64 y) {
    u64 v0 = x | 255ull;
    return (u16)v0;
}
static u16 ref_cb28_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = x + x;
    u64 v1 = y | x;
    return (u16)v1;
}
static u16 ref_cb28_f2(u64 x, u64 y) {
    u64 v0 = x ^ y;
    u64 v1 = x | v0;
    u64 v2 = v1 - 3ull;
    u64 v3 = v1 - x;
    u64 v4 = v0 - 3ull;
    u64 v5 = x - v1;
    u64 v6 = v3 ^ 5ull;
    u64 v7 = v5 * v3;
    u64 v8 = v7 ^ v5;
    u64 v9 = v5 - 255ull;
    u64 v10 = y | v8;
    u64 v11 = v9 | 255ull;
    u64 v12 = v0 | x;
    u64 v13 = v11 - 255ull;
    return (u16)v13;
}
static u64 ref_cb28_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u32, a, i), s); ST(u16, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb28_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_28(const void *, void *, intptr_t);
static int64_t ref_cb_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb28_each(a, d, n, ref_cb28_f2, s);
    s = ref_cb28_each(a, d, n, ((x0 & 1) == 0 ? ref_cb28_f2 : ref_cb28_f1), s);
    s = ref_cb28_each(a, d, n, ((x0 & 1) == 0 ? ref_cb28_f2 : ref_cb28_f1), s);
    return (int64_t)s;
}
static u64 ref_cb29_f0(u64 x, u64 y) {
    u64 v0 = x - y;
    u64 v1 = x ^ x;
    u64 v2 = y - 1000003ull;
    u64 v3 = x * 1000003ull;
    u64 v4 = v0 + v2;
    u64 v5 = v4 & 1000003ull;
    return (u64)v5;
}
static u64 ref_cb29_f1(u64 x, u64 y) {
    u64 v0 = y + x;
    u64 v1 = x | 5ull;
    u64 v2 = v1 & y;
    u64 v3 = v2 ^ v1;
    u64 v4 = v3 - v2;
    u64 v5 = v4 + v2;
    return (u64)v5;
}
static u64 ref_cb29_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = y * y;
    u64 v1 = v0 | 3ull;
    u64 v2 = v1 | y;
    u64 v3 = v0 & v0;
    u64 v4 = v2 * 1000003ull;
    u64 v5 = y - y;
    return (u64)v5;
}
static u64 ref_cb29_f3(u64 x, u64 y) {
    u64 v0 = x & 255ull;
    return (u64)v0;
}
static u64 ref_cb29_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u64, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb29_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_29(const void *, void *, intptr_t);
static int64_t ref_cb_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb29_each(a, d, n, ((x0 & 2) == 0 ? ref_cb29_f0 : ref_cb29_f0), s);
    return (int64_t)s;
}
static u64 ref_cb30_f0(u64 x, u64 y) {
    u64 v0 = x - 1000003ull;
    u64 v1 = v0 + 1000003ull;
    u64 v2 = x + 5ull;
    u64 v3 = y * v2;
    u64 v4 = y & v3;
    u64 v5 = y ^ v4;
    return (u64)v5;
}
static u64 ref_cb30_f1(u64 x, u64 y) {
    u64 v0 = x ^ 255ull;
    return (u64)v0;
}
static u64 ref_cb30_f2(u64 x, u64 y) {
    u64 v0 = y & 255ull;
    return (u64)v0;
}
static u64 ref_cb30_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u8, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb30_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_30(const void *, void *, intptr_t);
static int64_t ref_cb_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb30_each(a, d, n, ref_cb30_f0, s);
    s = ref_cb30_two(ref_cb30_f2, ref_cb30_f1, x0, s);
    s = ref_cb30_two(ref_cb30_f1, ((x0 & 2) == 0 ? ref_cb30_f1 : ref_cb30_f2), x0, s);
    return (int64_t)s;
}
static u64 ref_cb31_f0(u64 x, u64 y) {
    u64 v0 = y + y;
    u64 v1 = y & x;
    u64 v2 = x + v1;
    return (u64)v2;
}
static u64 ref_cb31_f1(u64 x, u64 y) {
    u64 v0 = y - 3ull;
    u64 v1 = x ^ v0;
    u64 v2 = y - 255ull;
    u64 v3 = v1 * 255ull;
    u64 v4 = v2 * 255ull;
    u64 v5 = v1 & 3ull;
    return (u64)v5;
}
static u64 ref_cb31_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = y ^ 3ull;
    u64 v1 = v0 & 5ull;
    u64 v2 = x - 1000003ull;
    return (u64)v2;
}
static u64 ref_cb31_f3(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x | y;
    u64 v1 = y | v0;
    return (u64)v1;
}
static u64 ref_cb31_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u32, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb31_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_31(const void *, void *, intptr_t);
static int64_t ref_cb_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb31_each(a, d, n, ref_cb31_f2, s);
    s = ref_cb31_each(a, d, n, ((x0 & 8) == 0 ? ref_cb31_f2 : ref_cb31_f3), s);
    s = ref_cb31_each(a, d, n, ((x0 & 1) == 0 ? ref_cb31_f1 : ref_cb31_f2), s);
    s = ref_cb31_each(a, d, n, ((x0 & 2) == 0 ? ref_cb31_f0 : ref_cb31_f3), s);
    s = ref_cb31_each(a, d, n, ((x0 & 1) == 0 ? ref_cb31_f2 : ref_cb31_f0), s);
    return (int64_t)s;
}
static u32 ref_cb32_f0(u64 x, u64 y) {
    u64 v0 = y + x;
    u64 v1 = y & 255ull;
    u64 v2 = v1 | 3ull;
    u64 v3 = y ^ 255ull;
    u64 v4 = y | y;
    u64 v5 = y + 1000003ull;
    u64 v6 = v2 & 3ull;
    u64 v7 = x - 3ull;
    u64 v8 = v7 ^ 5ull;
    u64 v9 = v6 | 3ull;
    u64 v10 = x - v3;
    u64 v11 = x | v4;
    u64 v12 = v10 ^ x;
    u64 v13 = v10 + v8;
    return (u32)v13;
}
static u32 ref_cb32_f1(u64 x, u64 y) {
    u64 v0 = y * x;
    u64 v1 = v0 | x;
    u64 v2 = v0 - 3ull;
    u64 v3 = y & v0;
    u64 v4 = v1 ^ v3;
    u64 v5 = v2 ^ v3;
    return (u32)v5;
}
static u32 ref_cb32_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = x | y;
    u64 v1 = y & 255ull;
    u64 v2 = v1 + y;
    u64 v3 = y * x;
    u64 v4 = x + v2;
    u64 v5 = v0 & 255ull;
    return (u32)v5;
}
static u32 ref_cb32_f3(u64 x, u64 y) {
    u64 v0 = x ^ y;
    u64 v1 = y - y;
    return (u32)v1;
}
static u64 ref_cb32_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u64, a, i), s); ST(u32, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb32_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_32(const void *, void *, intptr_t);
static int64_t ref_cb_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = (u64)((x0 & 8) == 0 ? ref_cb32_f0 : ref_cb32_f3)(x0, s);
    return (int64_t)s;
}
static u16 ref_cb33_f0(u64 x, u64 y) {
    u64 v0 = x + 255ull;
    u64 v1 = y - 5ull;
    u64 v2 = v1 | v0;
    u64 v3 = v1 - v1;
    u64 v4 = v0 - 255ull;
    u64 v5 = x * 5ull;
    return (u16)v5;
}
static u16 ref_cb33_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = x - x;
    u64 v1 = y - x;
    return (u16)v1;
}
static u16 ref_cb33_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = x - x;
    return (u16)v0;
}
static u64 ref_cb33_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u64, a, i), s); ST(u16, d, i, r); s += (u64)(int64_t)(int16_t)r; } return s; }
static u64 ref_cb33_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int16_t)f(x, y); return w ^ (u64)(int64_t)(int16_t)g(w, x); }
int64_t cb_33(const void *, void *, intptr_t);
static int64_t ref_cb_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb33_each(a, d, n, ref_cb33_f1, s);
    s = ref_cb33_two(ref_cb33_f1, ((x0 & 8) == 0 ? ref_cb33_f1 : ref_cb33_f0), x0, s);
    return (int64_t)s;
}
static u16 ref_cb34_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb34_f0((x - 1) >> 1, y + x);
    u64 v0 = x & x;
    u64 v1 = x ^ 3ull;
    return (u16)v1;
}
static u16 ref_cb34_f1(u64 x, u64 y) {
    u64 v0 = x - x;
    u64 v1 = v0 & 3ull;
    u64 v2 = v1 + y;
    u64 v3 = y | v0;
    u64 v4 = x ^ x;
    u64 v5 = y & v1;
    return (u16)v5;
}
static u64 ref_cb34_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u64, a, i), s); ST(u16, d, i, r); s += (u64)(int64_t)(int16_t)r; } return s; }
static u64 ref_cb34_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int16_t)f(x, y); return w ^ (u64)(int64_t)(int16_t)g(w, x); }
int64_t cb_34(const void *, void *, intptr_t);
static int64_t ref_cb_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb34_each(a, d, n, ref_cb34_f1, s);
    return (int64_t)s;
}
static u32 ref_cb35_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb35_f0((x - 1) >> 1, y + x);
    u64 v0 = y * y;
    u64 v1 = y - x;
    u64 v2 = v0 | y;
    return (u32)v2;
}
static u32 ref_cb35_f1(u64 x, u64 y) {
    u64 v0 = x | y;
    u64 v1 = y | v0;
    u64 v2 = v1 & v1;
    u64 v3 = v1 & v2;
    u64 v4 = v1 - v0;
    u64 v5 = v1 & v2;
    u64 v6 = v3 + 5ull;
    u64 v7 = v5 | v6;
    u64 v8 = v7 - y;
    u64 v9 = v6 ^ 5ull;
    u64 v10 = v3 - v0;
    u64 v11 = v5 - 3ull;
    u64 v12 = v11 * 3ull;
    u64 v13 = v2 * 3ull;
    return (u32)v13;
}
static u32 ref_cb35_f2(u64 x, u64 y) {
    u64 v0 = y * 3ull;
    u64 v1 = y | y;
    u64 v2 = y & x;
    u64 v3 = v0 * 5ull;
    u64 v4 = v0 * x;
    u64 v5 = x & x;
    u64 v6 = v2 | 255ull;
    u64 v7 = v2 * v6;
    u64 v8 = y - v4;
    u64 v9 = v2 & x;
    u64 v10 = v4 ^ v9;
    u64 v11 = v4 * 255ull;
    u64 v12 = v11 & 5ull;
    u64 v13 = v11 | y;
    return (u32)v13;
}
static u64 ref_cb35_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u32, a, i), s); ST(u32, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb35_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_35(const void *, void *, intptr_t);
static int64_t ref_cb_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb35_each(a, d, n, ref_cb35_f1, s);
    s = ref_cb35_two(((x0 & 1) == 0 ? ref_cb35_f2 : ref_cb35_f0), ((x0 & 2) == 0 ? ref_cb35_f1 : ref_cb35_f2), x0, s);
    s = ref_cb35_each(a, d, n, ((x0 & 1) == 0 ? ref_cb35_f1 : ref_cb35_f0), s);
    s = ref_cb35_two(ref_cb35_f1, ref_cb35_f0, x0, s);
    s = ref_cb35_each(a, d, n, ref_cb35_f2, s);
    return (int64_t)s;
}
static u64 ref_cb36_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb36_f0((x - 1) >> 1, y + x);
    u64 v0 = x + x;
    u64 v1 = x + x;
    u64 v2 = y & x;
    u64 v3 = y | v1;
    u64 v4 = v2 | 1000003ull;
    u64 v5 = v1 + 5ull;
    return (u64)v5;
}
static u64 ref_cb36_f1(u64 x, u64 y) {
    u64 v0 = y & 255ull;
    u64 v1 = y | 255ull;
    u64 v2 = v1 | 3ull;
    u64 v3 = v1 * 255ull;
    u64 v4 = x - v1;
    u64 v5 = v3 & v0;
    u64 v6 = v3 - x;
    u64 v7 = x & v4;
    u64 v8 = v3 + v1;
    u64 v9 = v2 - v7;
    u64 v10 = v4 | v1;
    u64 v11 = x - 1000003ull;
    u64 v12 = v0 + 1000003ull;
    u64 v13 = v9 & 5ull;
    return (u64)v13;
}
static u64 ref_cb36_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x & x;
    u64 v1 = v0 - 3ull;
    u64 v2 = x + y;
    return (u64)v2;
}
static u64 ref_cb36_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u32, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb36_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_36(const void *, void *, intptr_t);
static int64_t ref_cb_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb36_each(a, d, n, ((x0 & 1) == 0 ? ref_cb36_f0 : ref_cb36_f2), s);
    s = ref_cb36_each(a, d, n, ref_cb36_f1, s);
    s = ref_cb36_two(((x0 & 8) == 0 ? ref_cb36_f2 : ref_cb36_f2), ((x0 & 8) == 0 ? ref_cb36_f1 : ref_cb36_f1), x0, s);
    s = ref_cb36_two(ref_cb36_f0, ref_cb36_f0, x0, s);
    s = ref_cb36_each(a, d, n, ref_cb36_f0, s);
    return (int64_t)s;
}
static u16 ref_cb37_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb37_f0((x - 1) >> 1, y + x);
    if ((int64_t)x < (int64_t)y) return (u16)(y - x);
    u64 v0 = x | 5ull;
    u64 v1 = y + 3ull;
    u64 v2 = y | v0;
    u64 v3 = x * y;
    u64 v4 = v0 & 3ull;
    u64 v5 = v0 - x;
    return (u16)v5;
}
static u16 ref_cb37_f1(u64 x, u64 y) {
    u64 v0 = x | 255ull;
    u64 v1 = y * 1000003ull;
    return (u16)v1;
}
static u64 ref_cb37_each(const void *a, void *d, intptr_t n, u16 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u16 r = f(LD(u64, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb37_two(u16 (*f)(u64, u64), u16 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_37(const void *, void *, intptr_t);
static int64_t ref_cb_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb37_two(((x0 & 1) == 0 ? ref_cb37_f0 : ref_cb37_f1), ((x0 & 2) == 0 ? ref_cb37_f0 : ref_cb37_f1), x0, s);
    s = ref_cb37_each(a, d, n, ref_cb37_f0, s);
    s = ref_cb37_two(ref_cb37_f0, ref_cb37_f1, x0, s);
    return (int64_t)s;
}
static u8 ref_cb38_f0(u64 x, u64 y) {
    u64 v0 = x ^ 3ull;
    u64 v1 = y + 3ull;
    return (u8)v1;
}
static u8 ref_cb38_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u8)(y - x);
    u64 v0 = y * x;
    return (u8)v0;
}
static u8 ref_cb38_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u8)(y - x);
    u64 v0 = y - y;
    u64 v1 = x - 5ull;
    u64 v2 = x * 5ull;
    return (u8)v2;
}
static u64 ref_cb38_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u32, a, i), s); s += (u64)(int64_t)(int8_t)r; } return s; }
static u64 ref_cb38_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int8_t)f(x, y); return w ^ (u64)(int64_t)(int8_t)g(w, x); }
int64_t cb_38(const void *, void *, intptr_t);
static int64_t ref_cb_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb38_each(a, d, n, ref_cb38_f1, s);
    s = ref_cb38_two(((x0 & 8) == 0 ? ref_cb38_f2 : ref_cb38_f0), ref_cb38_f0, x0, s);
    s = ref_cb38_each(a, d, n, ((x0 & 1) == 0 ? ref_cb38_f2 : ref_cb38_f0), s);
    s = ref_cb38_two(((x0 & 1) == 0 ? ref_cb38_f1 : ref_cb38_f0), ref_cb38_f2, x0, s);
    s = (u64)(int64_t)(int8_t)ref_cb38_f1(x0, s);
    return (int64_t)s;
}
static u64 ref_cb39_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb39_f0((x - 1) >> 1, y + x);
    u64 v0 = y * x;
    u64 v1 = x | x;
    u64 v2 = y - y;
    return (u64)v2;
}
static u64 ref_cb39_f1(u64 x, u64 y) {
    u64 v0 = y + y;
    return (u64)v0;
}
static u64 ref_cb39_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u8, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb39_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_39(const void *, void *, intptr_t);
static int64_t ref_cb_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb39_two(((x0 & 1) == 0 ? ref_cb39_f0 : ref_cb39_f1), ref_cb39_f1, x0, s);
    s = ref_cb39_two(ref_cb39_f1, ref_cb39_f0, x0, s);
    return (int64_t)s;
}
int64_t cb_order(const void *, void *, intptr_t);
static int64_t ref_cb_order(const void *a, void *d, intptr_t n) { (void)d; (void)n; u64 x = LD(u64, a, 0); return (int64_t)(((int64_t)x < 77 ? x - 9 : x + x) ^ (x + 3)); }
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"cb_order", cb_order, ref_cb_order},
    {"cb_0", cb_0, ref_cb_0},
    {"cb_1", cb_1, ref_cb_1},
    {"cb_2", cb_2, ref_cb_2},
    {"cb_3", cb_3, ref_cb_3},
    {"cb_4", cb_4, ref_cb_4},
    {"cb_5", cb_5, ref_cb_5},
    {"cb_6", cb_6, ref_cb_6},
    {"cb_7", cb_7, ref_cb_7},
    {"cb_8", cb_8, ref_cb_8},
    {"cb_9", cb_9, ref_cb_9},
    {"cb_10", cb_10, ref_cb_10},
    {"cb_11", cb_11, ref_cb_11},
    {"cb_12", cb_12, ref_cb_12},
    {"cb_13", cb_13, ref_cb_13},
    {"cb_14", cb_14, ref_cb_14},
    {"cb_15", cb_15, ref_cb_15},
    {"cb_16", cb_16, ref_cb_16},
    {"cb_17", cb_17, ref_cb_17},
    {"cb_18", cb_18, ref_cb_18},
    {"cb_19", cb_19, ref_cb_19},
    {"cb_20", cb_20, ref_cb_20},
    {"cb_21", cb_21, ref_cb_21},
    {"cb_22", cb_22, ref_cb_22},
    {"cb_23", cb_23, ref_cb_23},
    {"cb_24", cb_24, ref_cb_24},
    {"cb_25", cb_25, ref_cb_25},
    {"cb_26", cb_26, ref_cb_26},
    {"cb_27", cb_27, ref_cb_27},
    {"cb_28", cb_28, ref_cb_28},
    {"cb_29", cb_29, ref_cb_29},
    {"cb_30", cb_30, ref_cb_30},
    {"cb_31", cb_31, ref_cb_31},
    {"cb_32", cb_32, ref_cb_32},
    {"cb_33", cb_33, ref_cb_33},
    {"cb_34", cb_34, ref_cb_34},
    {"cb_35", cb_35, ref_cb_35},
    {"cb_36", cb_36, ref_cb_36},
    {"cb_37", cb_37, ref_cb_37},
    {"cb_38", cb_38, ref_cb_38},
    {"cb_39", cb_39, ref_cb_39},
};
enum { SIZE = 4096 };
static _Alignas(16) unsigned char x[SIZE], y[SIZE], in[SIZE];
static u64 s = 88172645463325252ull;
static u64 rnd(void) { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s; }
/* 0: random bits; 1: small and special integers; 2: doubles; 3: floats. */
static void fill(int kind) {
    static const u64 sp[] = {0, 1, 2, ~0ull, ~0ull - 1, 1ull << 63, (1ull << 63) - 1, 1ull << 32, 1200000000000ull, 0xffffffffull};
    static const double fs[] = {0.0, -0.0, 1.0, -1.5, 3.25, 1e10, -1e-3, 7.0};
    for (int i = 0; i < SIZE; i += 8) {
        u64 v = rnd(), w = rnd();
        if (kind == 1) v = v & 1 ? sp[(v >> 8) % 10] : v >> (v >> 58);
        if (kind == 2) { double q = v & 7 ? (double)(int)(v >> 40) / 16 : fs[(v >> 8) & 7]; memcpy(&v, &q, 8); if ((w & 63) == 0) v = 0x7ff8000000000000ull; }
        if (kind == 3) { float q[2] = {(float)((int)(v >> 48) - 30000) / 8, (float)fs[v & 7]}; memcpy(&v, q, 8); }
        memcpy(x + i, &v, 8); w = kind == 1 ? sp[w % 10] : v ^ (kind == 0 ? w : 0); memcpy(in + i, &w, 8);
    }
    memcpy(y, x, SIZE);
}
int main(void) {
    static const int ns[] = {0, 1, 2, 3, 4, 5, 7, 8, 11, 16, 17, 23, 31};
    int bad = 0; long checks = 0;
    for (unsigned f = 0; f < sizeof fns / sizeof *fns; f++) {
        const char *nm = fns[f].name; int w = nm[0] == 'w';
        for (unsigned q = 0; q < (w ? 96 : 13 * 4); q++) {
            int n = w ? (int)q : ns[q % 13], kind = w ? (int)(q % 3 != 0) : (int)(q / 13);
            fill(kind);
            int64_t g = fns[f].f(in, x + 1024, n), e = fns[f].ref(in, y + 1024, n);
            checks++;
            if (g != e || memcmp(x, y, SIZE)) {
                if (bad++ < 10) printf("FAIL %s n=%d fill=%d: %llx, want %llx%s\n", nm, n, kind, (unsigned long long)g, (unsigned long long)e, memcmp(x, y, SIZE) ? ", memory differs" : "");
            }
        }
    }
    printf("callback: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
