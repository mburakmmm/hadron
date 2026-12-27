/* Reference functions and checks of loop_chains.hir (generated file). */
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
int64_t chn_0(const void *, void *, intptr_t);
static int64_t ref_chn_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        if ((x0 == 80ull)) goto t1;
        if (!((x0 >= 48ull))) goto t1;
        u64 v4 = x0;
        if ((v4 < 77)) goto t1;
        if ((x0 >= 48ull)) goto t0;
        goto t2;
        t0: acc = acc * 81; goto j;
        t1: acc = acc * 98; goto j;
        t2: acc = acc * 56; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t chn_1(const void *, void *, intptr_t);
static int64_t ref_chn_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        u32 v3 = (u32)(x0 - 97ull);
        if (((x0 == 3ull) && ((int32_t)v3 <= (int32_t)9ull))) goto t1;
        if ((x0 <= 4294967294ull)) goto t1;
        u32 v7 = (u32)(x0 - 48ull);
        u64 v8 = v7;
        if ((v8 == 9ull)) goto t0;
        if ((x0 >= 3ull)) goto t0;
        goto t2;
        t0: acc = acc ^ 86; goto j;
        t1: acc = acc * 6; goto j;
        t2: acc = acc * 28; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t ful_2(const void *, void *, intptr_t);
static int64_t ref_ful_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 1; j < 6; j++) {
            u64 x = LD(u16, a, i + j + 2), y;
            switch (x & 3) { case 0: y = 35; break; case 1: y = x * 48; break; case 2: y = s ^ x; break; default: y = x; }
            ST(u64, d, j + 2, y);
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t prt_3(const void *, void *, intptr_t);
static int64_t ref_prt_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 6;
    for (intptr_t i = 3; i < n; i++) {
        u64 v = LD(u64, a, i);
        v = (u64)(v ^ LD(u64, d, g0 + i + -1));
        v = (u64)(v - LD(u64, d, g0 + i + -1));
        v = (u64)(v - LD(u64, d, g0 + i + -1));
        ST(u64, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t swc_4(const void *, void *, intptr_t);
static int64_t ref_swc_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 15 + 0ull);
        if (x == 11ull) { goto b0; }
        if (x == 0ull) { goto b1; }
        if (x == 10ull) { goto b2; }
        if (x == 2ull) { v = acc; g = 3; goto jn; }
        if (x == 5ull) { goto b4; }
        if (x == 9ull) { v = acc; g = 5; goto jn; }
        if (x == 7ull) { goto b6; }
        if (x == 3ull) { goto b7; }
        if (x == 1ull) { goto b8; }
        ST(u64, d, 8, acc);
        if (x == 4ull) { goto b9; }
        if (x == 6ull) { goto b10; }
        ST(u64, d, 10, acc);
        if (x == 11ull) { goto b11; }
        v = acc; g = 9; goto jn;
        b0: v = acc * 69; g = 0; goto jn;
        b1: v = acc + 31; g = 1; goto jn;
        b2: v = acc ^ 75; g = 2; goto jn;
        b4: v = acc - 5; g = 4; goto jn;
        b6: v = acc ^ 52; g = 6; goto jn;
        b7: v = acc * 60; g = 7; goto jn;
        b8: v = acc + 92; g = 8; goto jn;
        b9: v = acc ^ 52; g = 9; goto jn;
        b10: v = acc ^ 75; g = 10; goto jn;
        b11: v = acc ^ 36; g = 11; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t chn_5(const void *, void *, intptr_t);
static int64_t ref_chn_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u16 x0 = LD(u16, a, i + 0);
        u64 v2 = x0;
        if ((((int64_t)v2 >= (int64_t)46ull) || ((int16_t)x0 <= (int16_t)x0))) goto t0;
        if (!(((int16_t)x0 > (int16_t)80ull))) goto t0;
        u64 v7 = x0;
        if (!((v7 <= 58ull))) goto t0;
        if (((int16_t)x0 > (int16_t)57ull)) goto t0;
        u64 v10 = x0;
        if ((v10 == 47ull)) goto t0;
        if (((int16_t)x0 >= (int16_t)47ull)) goto t0;
        goto t1;
        t0: acc = acc * 84; goto j;
        t1: acc = acc ^ 54; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_6(const void *, void *, intptr_t);
static int64_t ref_prt_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 3;
    for (intptr_t i = 1; i <= n; i++) {
        u32 v = LD(u32, a, i);
        ST(u32, d, g1 + i + 0, v);
        v = (u32)(v + LD(u32, d, g1 + i + -2));
        ST(u32, d, g1 + i + -1, v);
        ST(u32, d, g0 + i + -1, v);
        ST(u32, d, g0 + i + 1, v);
        ST(u32, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t prt_7(const void *, void *, intptr_t);
static int64_t ref_prt_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 5;
    intptr_t g2 = n * 0 + 5;
    for (intptr_t i = 0; i < (n - 3); i++) {
        u64 v = LD(u64, a, i);
        ST(u64, d, g1 + i + -2, v);
        ST(u64, d, g1 + i + 1, v);
        v = (u64)(v - LD(u64, d, g1 + i + 1));
        ST(u64, d, g2 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_8(const void *, void *, intptr_t);
static int64_t ref_chn_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        float x0 = LD(float, a, i + 0);
        float x1 = LD(float, a, i + 1);
        float x2 = LD(float, a, i + 2);
        if ((x0 <= 7.0)) goto t0;
        if (!((x0 <= x1))) goto t0;
        if (!((x1 <= 3.25))) goto t0;
        goto t1;
        t0: acc = acc * 8; goto j;
        t1: acc = acc + 23; goto j;
        j: ;
    }
    return (int64_t)acc;
}
static u64 ref_cb9_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x & y;
    u64 v1 = v0 * v0;
    return (u64)v1;
}
static u64 ref_cb9_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x * x;
    u64 v1 = y & v0;
    u64 v2 = x ^ 5ull;
    u64 v3 = v0 - 5ull;
    u64 v4 = x - 255ull;
    u64 v5 = v0 + 1000003ull;
    u64 v6 = v4 & v3;
    u64 v7 = v4 & v4;
    u64 v8 = v3 & 1000003ull;
    u64 v9 = v5 | 1000003ull;
    u64 v10 = v0 - 255ull;
    u64 v11 = v7 ^ 5ull;
    u64 v12 = v7 - 3ull;
    u64 v13 = v10 & v3;
    return (u64)v13;
}
static u64 ref_cb9_f2(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x | 5ull;
    return (u64)v0;
}
static u64 ref_cb9_f3(u64 x, u64 y) {
    u64 v0 = y * x;
    u64 v1 = x ^ 1000003ull;
    u64 v2 = v1 & 255ull;
    u64 v3 = v2 * 5ull;
    u64 v4 = v3 & x;
    u64 v5 = v2 & 1000003ull;
    u64 v6 = x ^ 3ull;
    u64 v7 = v1 - v0;
    u64 v8 = y + v6;
    u64 v9 = v8 ^ 3ull;
    u64 v10 = v9 & v3;
    u64 v11 = v5 ^ v3;
    u64 v12 = v2 ^ v8;
    u64 v13 = v4 + v1;
    return (u64)v13;
}
static u64 ref_cb9_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u32, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb9_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_9(const void *, void *, intptr_t);
static int64_t ref_cb_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb9_each(a, d, n, ref_cb9_f3, s);
    s = (u64)ref_cb9_f1(x0, s);
    return (int64_t)s;
}
int64_t swc_10(const void *, void *, intptr_t);
static int64_t ref_swc_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u16 r = LD(u16, a, i), x; u64 v, g;
        x = (u16)(r % 7 + 1ull);
        if (x == 2ull) { goto b0; }
        if (x == 3ull) { goto b1; }
        if (x == 5ull) { goto b2; }
        if (x == 1ull) { goto b3; }
        if (x == 2ull) { goto b4; }
        v = acc; g = 9; goto jn;
        b0: v = acc - 73; g = 0; goto jn;
        b1: v = acc + 66; g = 1; goto jn;
        b2: v = acc - 73; g = 2; goto jn;
        b3: v = acc ^ 36; g = 3; goto jn;
        b4: v = acc + 15; g = 4; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t col_11(const void *, void *, intptr_t);
static int64_t ref_col_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s0 = (u32)1;
    for (intptr_t i = 0; i < 20; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u32 n0 = s0 * (u32)x;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t prt_12(const void *, void *, intptr_t);
static int64_t ref_prt_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 5;
    intptr_t g2 = n * 0 + 5;
    for (intptr_t i = 1; i <= n; i++) {
        u64 v = LD(u64, a, i);
        v = (u64)(v ^ LD(u64, d, g1 + i + -2));
        ST(u64, d, g2 + i + -1, v);
        ST(u64, d, g0 + i + 1, v);
        v = (u64)(v + LD(u64, d, g2 + i + -2));
        ST(u64, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t swc_13(const void *, void *, intptr_t);
static int64_t ref_swc_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 7 + 1ull);
        if (x == 8ull) { goto b0; }
        if (x == 22ull) { v = acc; g = 1; goto jn; }
        if (x == 1ull) { goto b2; }
        if (x == 29ull) { goto b3; }
        if (x == 15ull) { goto b4; }
        v = acc; g = 9; goto jn;
        b0: v = acc ^ 86; g = 0; goto jn;
        b2: v = acc * 20; g = 2; goto jn;
        b3: v = acc + 71; g = 3; goto jn;
        b4: v = acc + 85; g = 4; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t chn_14(const void *, void *, intptr_t);
static int64_t ref_chn_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u8 x0 = LD(u8, a, i + 0);
        if (((int8_t)x0 > (int8_t)10ull)) goto t0;
        u64 v3 = x0;
        u8 v5 = (u8)(x0 - 127ull);
        if (!(((v3 <= 26ull) && (v5 == 2ull)))) goto t0;
        if (!((x0 <= 26ull))) goto t0;
        if ((x0 < 3ull)) goto t0;
        if ((x0 == 25ull)) goto t0;
        goto t1;
        t0: acc = acc + 27; goto j;
        t1: acc = acc ^ 59; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t chn_15(const void *, void *, intptr_t);
static int64_t ref_chn_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u8 x0 = LD(u8, a, i + 0);
        if (!(((int8_t)x0 <= (int8_t)x0))) goto t0;
        u8 v3 = (u8)(x0 - 127ull);
        if ((v3 > 129ull)) goto t0;
        if (((int8_t)x0 <= (int8_t)127ull)) goto t0;
        goto t1;
        t0: acc = acc ^ 15; goto j;
        t1: acc = acc + 47; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t swc_16(const void *, void *, intptr_t);
static int64_t ref_swc_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 11 + 1ull);
        if (x == 7ull) { goto b0; }
        if (x == 6ull) { acc = 1; continue; }
        if (x == 4ull) { goto b1; }
        if (x == 1ull) { goto b2; }
        if (x == 3ull) { acc = 4; continue; }
        if (x == 9ull) { goto b0; }
        ST(u64, d, 5, acc);
        if (x == 8ull) { goto b2; }
        if (x == 2ull) { goto b3; }
        ST(u64, d, 7, acc);
        if (x == 5ull) { goto b1; }
        v = acc; g = 9; goto jn;
        b0: v = acc * 69; g = 0; goto jn;
        b1: v = acc + 37; g = 1; goto jn;
        b2: v = acc - 75; g = 2; goto jn;
        b3: v = acc ^ 26; g = 3; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t prt_17(const void *, void *, intptr_t);
static int64_t ref_prt_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 3;
    intptr_t g2 = n * 1 + 4;
    for (intptr_t i = 2; i <= n; i++) {
        u32 v = LD(u32, a, i);
        v = (u32)(v + LD(u32, d, g0 + i + 1));
        ST(u32, d, g1 + i + -1, v);
        v = (u32)(v + LD(u32, d, g0 + i + -1));
        ST(u32, d, g2 + i + 0, v);
        ST(u32, d, g2 + i + -1, v);
        ST(u32, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_18(const void *, void *, intptr_t);
static int64_t ref_chn_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        u64 v2 = x0;
        if (((int64_t)v2 >= (int64_t)2147483657ull)) goto t0;
        if (((x0 > 2147483650ull) && (x0 <= x0))) goto t0;
        goto t1;
        t0: acc = acc + 49; goto j;
        t1: acc = acc + 9; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_19(const void *, void *, intptr_t);
static int64_t ref_prt_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 6;
    for (intptr_t i = 2; i < n; i++) {
        u64 v = LD(u64, a, i);
        v = (u64)(v ^ LD(u64, d, g0 + i + -1));
        ST(u64, d, g1 + i + -1, v);
        v = (u64)(v + LD(u64, d, g0 + i + -1));
        ST(u64, d, g1 + i + 1, v);
        ST(u64, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t col_20(const void *, void *, intptr_t);
static int64_t ref_col_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)7;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 * (u64)y;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t chn_21(const void *, void *, intptr_t);
static int64_t ref_chn_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        u32 x1 = LD(u32, a, i + 1);
        u32 x2 = LD(u32, a, i + 2);
        if ((x1 > x0)) goto t1;
        u32 v3 = (u32)(x2 - 2147483647ull);
        u64 v4 = v3;
        if ((v4 != 2147483680ull)) goto t1;
        if (!(((int32_t)x1 > (int32_t)x2))) goto t1;
        u32 v8 = (u32)(x1 - 2147483647ull);
        if (((x1 <= 2147483649ull) && (v8 <= 2147483647ull))) goto t0;
        goto t2;
        t0: acc = acc ^ 54; goto j;
        t1: acc = acc * 86; goto j;
        t2: acc = acc + 84; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t chn_22(const void *, void *, intptr_t);
static int64_t ref_chn_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u64 x0 = LD(u64, a, i + 0);
        if (((x0 == 95ull) && (x0 == 97ull))) goto t0;
        if (!((x0 != x0))) goto t0;
        if ((x0 < x0)) goto t0;
        if (!(((int64_t)x0 >= (int64_t)122ull))) goto t0;
        if (((int64_t)x0 > (int64_t)x0)) goto t0;
        if (!(((int64_t)x0 <= (int64_t)x0))) goto t0;
        goto t1;
        t0: acc = acc * 67; goto j;
        t1: acc = acc * 74; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t ful_23(const void *, void *, intptr_t);
static int64_t ref_ful_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 0; j < 15; j++) {
            u64 x = LD(u8, a, i + j + 2), y;
            y = (x & 1) && !(x > s) ? 17 : t + 72;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t swc_24(const void *, void *, intptr_t);
static int64_t ref_swc_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u16 r = LD(u16, a, i), x; u64 v, g;
        x = (u16)(r % 87 + 1ull);
        if (x == 1ull) { goto b6; }
        if (x == 50ull) { goto b1; }
        if (x == 15ull) { goto b1; }
        if (x == 71ull) { goto b5; }
        if (x == 43ull) { acc = 4; continue; }
        if (x == 8ull) { goto b3; }
        if (x == 57ull) { goto b0; }
        if (x == 29ull) { v = acc; g = 7; goto jn; }
        if (x == 64ull) { goto b4; }
        if (x == 78ull) { goto b2; }
        if (x == 22ull) { goto b6; }
        if (x == 36ull) { goto b3; }
        v = acc; g = 9; goto jn;
        b0: v = acc - 28; g = 0; goto jn;
        b1: v = acc ^ 79; g = 1; goto jn;
        b2: v = acc + 52; g = 2; goto jn;
        b3: v = acc - 83; g = 3; goto jn;
        b4: v = acc + 17; g = 4; goto jn;
        b5: v = acc - 20; g = 5; goto jn;
        b6: v = acc - 38; g = 6; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t swc_25(const void *, void *, intptr_t);
static int64_t ref_swc_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 14 + 0ull);
        if (x == 8ull) { goto b0; }
        if (x == 16ull) { return 1; }
        ST(u64, d, 1, acc);
        if (x == 10ull) { goto b2; }
        if (x == 2ull) { goto b3; }
        if (x == 4ull) { goto b4; }
        if (x == 20ull) { goto b5; }
        if (x == 18ull) { goto b6; }
        if (x == 14ull) { goto b7; }
        if (x == 0ull) { goto b8; }
        if (x == 6ull) { goto b9; }
        if (x == 22ull) { goto b10; }
        if (x == 12ull) { goto b11; }
        v = acc; g = 9; goto jn;
        b0: v = acc - 57; g = 0; goto jn;
        b2: v = acc - 17; g = 2; goto jn;
        b3: v = acc ^ 56; g = 3; goto jn;
        b4: v = acc + 67; g = 4; goto jn;
        b5: v = acc + 12; g = 5; goto jn;
        b6: v = acc ^ 47; g = 6; goto jn;
        b7: v = acc ^ 46; g = 7; goto jn;
        b8: v = acc + 65; g = 8; goto jn;
        b9: v = acc ^ 6; g = 9; goto jn;
        b10: v = acc ^ 77; g = 10; goto jn;
        b11: v = acc + 97; g = 11; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t col_26(const void *, void *, intptr_t);
static int64_t ref_col_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 + (u64)x;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t chn_27(const void *, void *, intptr_t);
static int64_t ref_chn_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        float x0 = LD(float, a, i + 0);
        if (!((x0 < 1.0))) goto t0;
        if (((x0 >= x0) || (x0 < 1.0))) goto t1;
        if (!(((x0 <= 0.0) && (x0 <= x0)))) goto t0;
        if (!((x0 >= 0.0))) goto t1;
        if (!(((x0 > 3.25) && (x0 == 1.0)))) goto t1;
        if ((x0 <= -1.5)) goto t0;
        goto t2;
        t0: acc = acc * 60; goto j;
        t1: acc = acc ^ 26; goto j;
        t2: acc = acc + 37; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t swc_28(const void *, void *, intptr_t);
static int64_t ref_swc_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 5 + 97ull);
        if (x == 98ull) { goto b0; }
        if (x == 97ull) { goto b1; }
        if (x == 99ull) { v = acc; g = 2; goto jn; }
        v = acc; g = 9; goto jn;
        b0: v = acc - 73; g = 0; goto jn;
        b1: v = acc - 96; g = 1; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t ful_29(const void *, void *, intptr_t);
static int64_t ref_ful_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = -2; j < 2; j++) {
            u64 x = LD(u32, a, i + j + 2), y;
            y = x & 64 ? x * 38 : x;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
static u64 ref_cb30_f0(u64 x, u64 y) {
    u64 v0 = y * y;
    u64 v1 = y + 3ull;
    return (u64)v1;
}
static u64 ref_cb30_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x * 5ull;
    u64 v1 = y & v0;
    u64 v2 = x | x;
    u64 v3 = v1 | v0;
    u64 v4 = v3 & v1;
    u64 v5 = v3 - v0;
    return (u64)v5;
}
static u64 ref_cb30_f2(u64 x, u64 y) {
    u64 v0 = x * y;
    u64 v1 = v0 & 255ull;
    u64 v2 = x + 5ull;
    u64 v3 = v0 - x;
    u64 v4 = v2 | v3;
    u64 v5 = v1 + v4;
    return (u64)v5;
}
static u64 ref_cb30_f3(u64 x, u64 y) {
    u64 v0 = x & x;
    u64 v1 = y | x;
    u64 v2 = x - 5ull;
    u64 v3 = y - v2;
    u64 v4 = y ^ v3;
    u64 v5 = v1 * y;
    u64 v6 = v1 + 1000003ull;
    u64 v7 = x + v4;
    u64 v8 = v5 + v1;
    u64 v9 = v6 * 1000003ull;
    u64 v10 = v3 * 1000003ull;
    u64 v11 = v4 & 255ull;
    u64 v12 = y + v1;
    u64 v13 = v1 ^ v2;
    return (u64)v13;
}
static u64 ref_cb30_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u64, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb30_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_30(const void *, void *, intptr_t);
static int64_t ref_cb_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb30_each(a, d, n, ref_cb30_f1, s);
    s = (u64)ref_cb30_f0(x0, s);
    s = ref_cb30_each(a, d, n, ref_cb30_f0, s);
    s = ref_cb30_each(a, d, n, ref_cb30_f1, s);
    s = ref_cb30_each(a, d, n, ref_cb30_f3, s);
    return (int64_t)s;
}
int64_t ful_31(const void *, void *, intptr_t);
static int64_t ref_ful_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 0; j < 15; j++) {
            u64 x = LD(u64, a, i + j + 2), y;
            if ((x & 127) == 1) { acc = x; goto next; }
            y = (x & 2) && !(x > s) ? 16 : t + 48;
            ST(u64, d, j + 2, y);
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t col_32(const void *, void *, intptr_t);
static int64_t ref_col_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s0 = (u32)-1;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u32 n0 = s0 * (u32)y; n0 += n0;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t prt_33(const void *, void *, intptr_t);
static int64_t ref_prt_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 6;
    intptr_t g2 = n * 1 + 4;
    for (intptr_t i = 1; i < n; i++) {
        u16 v = LD(u16, a, i);
        v = (u16)(v + LD(u16, d, g2 + i + 0));
        ST(u16, d, g1 + i + 0, v);
        ST(u16, d, g1 + i + -1, v);
        v = (u16)(v + LD(u16, d, g0 + i + -1));
        v = (u16)(v - LD(u16, d, g1 + i + -2));
        ST(u16, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_34(const void *, void *, intptr_t);
static int64_t ref_chn_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u16 x0 = LD(u16, a, i + 0);
        u16 x1 = LD(u16, a, i + 1);
        u16 x2 = LD(u16, a, i + 2);
        if ((x1 <= 58ull)) goto t0;
        u16 v4 = (u16)(x1 - 1ull);
        u64 v5 = v4;
        if ((((int16_t)x2 > (int16_t)49ull) || ((int64_t)v5 < (int64_t)46ull))) goto t0;
        u16 v8 = (u16)(x0 - 97ull);
        if ((v8 > x0)) goto t0;
        goto t1;
        t0: acc = acc + 88; goto j;
        t1: acc = acc * 32; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t col_35(const void *, void *, intptr_t);
static int64_t ref_col_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)7; u32 s1 = (u32)7; u64 s2 = (u64)-1;
    for (intptr_t i = 2; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 * (u64)y;
        u32 n1 = s1 ^ (u32)x;
        u64 n2 = s2 + (u64)x;
        s0 = n0; s1 = n1; s2 = n2;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    z = z * 1000003 + s1;
    z = z * 1000003 + s2;
    return (int64_t)z;
}
int64_t prt_36(const void *, void *, intptr_t);
static int64_t ref_prt_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 2;
    for (intptr_t i = 1; i < n; i++) {
        u64 v = LD(u64, a, i);
        v = (u64)(v - LD(u64, d, g1 + i + -1));
        v = (u64)(v - LD(u64, d, g1 + i + -1));
        ST(u64, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
static u32 ref_cb37_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = x - y;
    u64 v1 = x + v0;
    u64 v2 = v0 & y;
    u64 v3 = y | y;
    u64 v4 = v2 & 5ull;
    u64 v5 = y ^ 3ull;
    return (u32)v5;
}
static u32 ref_cb37_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u32)(y - x);
    u64 v0 = x & 255ull;
    u64 v1 = v0 | v0;
    u64 v2 = y & y;
    return (u32)v2;
}
static u32 ref_cb37_f2(u64 x, u64 y) {
    u64 v0 = x ^ 255ull;
    u64 v1 = x + y;
    u64 v2 = y ^ y;
    u64 v3 = v1 | x;
    u64 v4 = y | x;
    u64 v5 = v1 & 255ull;
    u64 v6 = v4 - 3ull;
    u64 v7 = x | 5ull;
    u64 v8 = v5 + 255ull;
    u64 v9 = v0 & v6;
    u64 v10 = y ^ 3ull;
    u64 v11 = y | v5;
    u64 v12 = v6 ^ y;
    u64 v13 = v4 ^ v11;
    return (u32)v13;
}
static u32 ref_cb37_f3(u64 x, u64 y) {
    u64 v0 = x * 5ull;
    u64 v1 = x ^ 1000003ull;
    u64 v2 = y | 255ull;
    u64 v3 = v0 & 1000003ull;
    u64 v4 = v3 * 255ull;
    u64 v5 = x & v3;
    u64 v6 = v1 & v0;
    u64 v7 = v3 | v2;
    u64 v8 = x ^ v2;
    u64 v9 = v7 + 3ull;
    u64 v10 = v3 * v9;
    u64 v11 = v8 | 255ull;
    u64 v12 = v7 - v11;
    u64 v13 = v9 & 3ull;
    return (u32)v13;
}
static u64 ref_cb37_each(const void *a, void *d, intptr_t n, u32 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u32 r = f(LD(u64, a, i), s); s += (u64)(int64_t)(int32_t)r; } return s; }
static u64 ref_cb37_two(u32 (*f)(u64, u64), u32 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)(int64_t)(int32_t)f(x, y); return w ^ (u64)(int64_t)(int32_t)g(w, x); }
int64_t cb_37(const void *, void *, intptr_t);
static int64_t ref_cb_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb37_two(ref_cb37_f2, ref_cb37_f2, x0, s);
    s = ref_cb37_each(a, d, n, ((x0 & 2) == 0 ? ref_cb37_f0 : ref_cb37_f2), s);
    s = (u64)(int64_t)(int32_t)ref_cb37_f3(x0, s);
    return (int64_t)s;
}
int64_t col_38(const void *, void *, intptr_t);
static int64_t ref_col_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s0 = (u32)0;
    for (intptr_t i = 2; i < 20; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u32 n0 = s0 - (u32)y;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t ful_39(const void *, void *, intptr_t);
static int64_t ref_ful_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = -2; j < 2; j++) {
            u64 x = LD(u8, a, i + j + 2), y;
            if ((x & 31) == 1) { acc = x; goto next; }
            y = x & 1 ? x * 13 : s - x;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t prt_40(const void *, void *, intptr_t);
static int64_t ref_prt_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 4;
    for (intptr_t i = 0; i < n; i++) {
        u16 v = LD(u16, a, i);
        ST(u16, d, g0 + i + -1, v);
        ST(u16, d, g1 + i + -1, v);
        ST(u16, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_41(const void *, void *, intptr_t);
static int64_t ref_chn_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        float x0 = LD(float, a, i + 0);
        float x1 = LD(float, a, i + 1);
        if (!(((x0 > x1) && (x0 >= x1)))) goto t0;
        if (!(((x1 > 1.0) && (x0 > 7.0)))) goto t1;
        if (!((x0 < -1.5))) goto t0;
        if ((x1 == 7.0)) goto t0;
        goto t2;
        t0: acc = acc ^ 7; goto j;
        t1: acc = acc * 30; goto j;
        t2: acc = acc * 35; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t chn_42(const void *, void *, intptr_t);
static int64_t ref_chn_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        float x0 = LD(float, a, i + 0);
        if (!((x0 < 3.25))) goto t1;
        if (!((x0 > -1.5))) goto t1;
        if ((x0 > 0.0)) goto t1;
        if (!((x0 > x0))) goto t1;
        if (!(((x0 < -1.5) || (x0 >= -1.5)))) goto t0;
        goto t2;
        t0: acc = acc + 44; goto j;
        t1: acc = acc + 78; goto j;
        t2: acc = acc + 67; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t chn_43(const void *, void *, intptr_t);
static int64_t ref_chn_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        double x0 = LD(double, a, i + 0);
        if (!((x0 >= x0))) goto t0;
        if ((x0 <= x0)) goto t0;
        if (((x0 >= 7.0) || (x0 > 7.0))) goto t0;
        goto t1;
        t0: acc = acc ^ 57; goto j;
        t1: acc = acc ^ 71; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t swc_44(const void *, void *, intptr_t);
static int64_t ref_swc_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u8 r = LD(u8, a, i), x; u64 v, g;
        x = (u8)(r % 66 + 252ull);
        if (x == 52ull) { goto b0; }
        if (x == 24ull) { goto b1; }
        if (x == 10ull) { goto b2; }
        if (x == 3ull) { return 3; }
        ST(u64, d, 3, acc);
        if (x == 17ull) { v = acc; g = 4; goto jn; }
        if (x == 252ull) { goto b5; }
        if (x == 45ull) { v = acc; g = 6; goto jn; }
        if (x == 31ull) { goto b7; }
        if (x == 38ull) { goto b8; }
        v = acc; g = 9; goto jn;
        b0: v = acc * 32; g = 0; goto jn;
        b1: v = acc * 83; g = 1; goto jn;
        b2: v = acc ^ 32; g = 2; goto jn;
        b5: v = acc + 29; g = 5; goto jn;
        b7: v = acc + 23; g = 7; goto jn;
        b8: v = acc ^ 27; g = 8; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t col_45(const void *, void *, intptr_t);
static int64_t ref_col_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)7; u64 s1 = (u64)0;
    for (intptr_t i = 2; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 - (u64)x; n0 += n0;
        u64 n1 = s1 ^ (u64)y;
        s0 = n0; s1 = n1;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    z = z * 1000003 + s1;
    return (int64_t)z;
}
int64_t chn_46(const void *, void *, intptr_t);
static int64_t ref_chn_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u64 x0 = LD(u64, a, i + 0);
        if (!(((int64_t)x0 <= (int64_t)x0))) goto t0;
        if (!(((x0 != x0) || (x0 < 9223372036854775816ull)))) goto t0;
        if ((x0 < 9223372036854775833ull)) goto t1;
        if ((x0 == 9223372036854775806ull)) goto t0;
        goto t2;
        t0: acc = acc * 54; goto j;
        t1: acc = acc ^ 18; goto j;
        t2: acc = acc ^ 84; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_47(const void *, void *, intptr_t);
static int64_t ref_prt_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 6;
    for (intptr_t i = 0; i < (n - 3); i++) {
        u64 v = LD(u64, a, i);
        ST(u64, d, g0 + i + 1, v);
        v = (u64)(v - LD(u64, d, g1 + i + -1));
        v = (u64)(v ^ LD(u64, d, g1 + i + 1));
        ST(u64, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t col_48(const void *, void *, intptr_t);
static int64_t ref_col_48(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s0 = (u32)-1; u32 s1 = (u32)1; u64 s2 = (u64)-1;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u32 n0 = s0 + (u32)y;
        ST(u32, d, 3, s1);
        u32 n1 = s1 - (u32)y;
        u64 n2 = s2 * (u64)x;
        s0 = n0; s1 = n1; s2 = n2;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    z = z * 1000003 + s1;
    z = z * 1000003 + s2;
    return (int64_t)z;
}
int64_t swc_49(const void *, void *, intptr_t);
static int64_t ref_swc_49(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u16 r = LD(u16, a, i), x; u64 v, g;
        x = (u16)(r % 7 + 0ull);
        if (x == 28ull) { goto b0; }
        if (x == 0ull) { goto b1; }
        if (x == 7ull) { acc = 2; continue; }
        ST(u64, d, 2, acc);
        if (x == 14ull) { goto b3; }
        if (x == 21ull) { goto b4; }
        v = acc; g = 9; goto jn;
        b0: v = acc ^ 54; g = 0; goto jn;
        b1: v = acc * 81; g = 1; goto jn;
        b3: v = acc ^ 73; g = 3; goto jn;
        b4: v = acc - 78; g = 4; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t col_50(const void *, void *, intptr_t);
static int64_t ref_col_50(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)-1; u32 s1 = (u32)7;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 - (u64)x;
        u32 n1 = s1 | (u32)x;
        s0 = n0; s1 = n1;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    z = z * 1000003 + s1;
    return (int64_t)z;
}
int64_t chn_51(const void *, void *, intptr_t);
static int64_t ref_chn_51(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u16 x0 = LD(u16, a, i + 0);
        u16 v2 = (u16)(x0 - 48ull);
        if ((v2 >= 32768ull)) goto t0;
        if ((x0 <= 32770ull)) goto t0;
        u16 v5 = (u16)(x0 - 32767ull);
        if ((((int16_t)v5 >= (int16_t)32793ull) && (x0 >= 32766ull))) goto t0;
        if ((x0 >= 32769ull)) goto t0;
        u16 v10 = (u16)(x0 - 1ull);
        if ((v10 > 32766ull)) goto t0;
        goto t1;
        t0: acc = acc ^ 93; goto j;
        t1: acc = acc * 10; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_52(const void *, void *, intptr_t);
static int64_t ref_prt_52(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 5;
    for (intptr_t i = 1; i < n; i++) {
        u64 v = LD(u64, a, i);
        ST(u64, d, g0 + i + -1, v);
        ST(u64, d, g1 + i + -1, v);
        ST(u64, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_53(const void *, void *, intptr_t);
static int64_t ref_chn_53(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        float x0 = LD(float, a, i + 0);
        float x1 = LD(float, a, i + 1);
        float x2 = LD(float, a, i + 2);
        if (!(((x2 > x1) || (x0 >= x2)))) goto t1;
        if (!((x0 < 1.0))) goto t1;
        if ((x2 > x2)) goto t0;
        if (!((x2 == x2))) goto t0;
        if ((x0 > 1.0)) goto t0;
        goto t2;
        t0: acc = acc ^ 96; goto j;
        t1: acc = acc ^ 69; goto j;
        t2: acc = acc + 96; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t ful_54(const void *, void *, intptr_t);
static int64_t ref_ful_54(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 0; j < 2; j++) {
            u64 x = LD(u16, a, i + j + 2), y;
            if ((x & 3) == 1) { t = 77; break; }
            y = x & 1 ? x * 23 : x;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t col_55(const void *, void *, intptr_t);
static int64_t ref_col_55(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)1;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 + (u64)x; n0 += n0;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t swc_56(const void *, void *, intptr_t);
static int64_t ref_swc_56(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u16 r = LD(u16, a, i), x; u64 v, g;
        x = (u16)(r % 10 + 65532ull);
        if (x == 1ull) { goto b0; }
        ST(u64, d, 0, acc);
        if (x == 65535ull) { goto b1; }
        if (x == 65534ull) { goto b2; }
        if (x == 65532ull) { goto b3; }
        if (x == 2ull) { goto b4; }
        if (x == 3ull) { goto b5; }
        if (x == 65533ull) { goto b6; }
        if (x == 0ull) { goto b7; }
        v = acc; g = 9; goto jn;
        b0: v = acc + 31; g = 0; goto jn;
        b1: v = acc * 18; g = 1; goto jn;
        b2: v = acc + 41; g = 2; goto jn;
        b3: v = acc * 55; g = 3; goto jn;
        b4: v = acc * 5; g = 4; goto jn;
        b5: v = acc + 69; g = 5; goto jn;
        b6: v = acc + 59; g = 6; goto jn;
        b7: v = acc * 66; g = 7; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t chn_57(const void *, void *, intptr_t);
static int64_t ref_chn_57(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u16 x0 = LD(u16, a, i + 0);
        u16 x1 = LD(u16, a, i + 1);
        if ((x1 > 122ull)) goto t0;
        if (!((x0 == 107ull))) goto t0;
        u16 v4 = (u16)(x1 - 1ull);
        if (!(((int16_t)v4 >= (int16_t)96ull))) goto t0;
        u16 v6 = (u16)(x1 - 97ull);
        if (((int16_t)v6 > (int16_t)100ull)) goto t0;
        if (((int16_t)x0 >= (int16_t)x0)) goto t0;
        goto t1;
        t0: acc = acc + 70; goto j;
        t1: acc = acc * 38; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t chn_58(const void *, void *, intptr_t);
static int64_t ref_chn_58(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u16 x0 = LD(u16, a, i + 0);
        u16 x1 = LD(u16, a, i + 1);
        u64 v2 = x1;
        if (!((((int64_t)v2 >= (int64_t)47ull) || (x1 >= 80ull)))) goto t0;
        if (!(((int16_t)x0 <= (int16_t)49ull))) goto t0;
        if ((x0 == 50ull)) goto t0;
        goto t1;
        t0: acc = acc + 58; goto j;
        t1: acc = acc * 63; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t col_59(const void *, void *, intptr_t);
static int64_t ref_col_59(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)1;
    for (intptr_t i = 2; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 ^ (u64)y;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t col_60(const void *, void *, intptr_t);
static int64_t ref_col_60(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)0;
    for (intptr_t i = 0; i < 9; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 | (u64)y;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t prt_61(const void *, void *, intptr_t);
static int64_t ref_prt_61(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 4;
    intptr_t g2 = n * 2 + 6;
    for (intptr_t i = 3; i < (n - 3); i++) {
        u64 v = LD(u64, a, i);
        ST(u64, d, g0 + i + -1, v);
        v = (u64)(v - LD(u64, d, g0 + i + 0));
        v = (u64)(v + LD(u64, d, g0 + i + -1));
        v = (u64)(v + LD(u64, d, g2 + i + -1));
        ST(u64, d, g1 + i + 1, v);
        ST(u64, d, g2 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t ful_62(const void *, void *, intptr_t);
static int64_t ref_ful_62(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = -2; j < 9; j++) {
            u64 x = LD(u16, a, i + j + 2), y;
            if ((x & 31) == 1) { acc = x; goto next; }
            y = (x & 1) && !(x > s) ? 34 : t + 4;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t chn_63(const void *, void *, intptr_t);
static int64_t ref_chn_63(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        u32 x1 = LD(u32, a, i + 1);
        u32 v2 = (u32)(x0 - 97ull);
        u64 v3 = v2;
        if (((v3 >= 2247059730ull) || (x1 != 2247059752ull))) goto t0;
        u32 v7 = (u32)(x1 - 97ull);
        if ((v7 == 2247059753ull)) goto t0;
        u64 v9 = x1;
        if ((v9 < 2247059759ull)) goto t0;
        if ((((int32_t)x1 <= (int32_t)2247059727ull) && ((int32_t)x0 >= (int32_t)2247059729ull))) goto t0;
        u64 v14 = x0;
        if (((int64_t)v14 <= 77)) goto t0;
        if ((x1 == 2247059725ull)) goto t0;
        goto t1;
        t0: acc = acc + 62; goto j;
        t1: acc = acc + 80; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t ful_64(const void *, void *, intptr_t);
static int64_t ref_ful_64(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 0; j < 12; j++) {
            u64 x = LD(u16, a, i + j + 2), y;
            if ((x & 3) == 1) { acc = x; goto next; }
            y = x & 2 ? x * 71 : x;
            ST(u64, d, j + 2, y);
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t chn_65(const void *, void *, intptr_t);
static int64_t ref_chn_65(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u64 x0 = LD(u64, a, i + 0);
        if (((int64_t)x0 <= (int64_t)47ull)) goto t0;
        if (!((x0 >= 46ull))) goto t0;
        if (!(((int64_t)x0 <= (int64_t)58ull))) goto t0;
        goto t1;
        t0: acc = acc ^ 9; goto j;
        t1: acc = acc ^ 58; goto j;
        j: ;
    }
    return (int64_t)acc;
}
static u8 ref_cb66_f0(u64 x, u64 y) {
    u64 v0 = x - 255ull;
    u64 v1 = v0 * y;
    u64 v2 = v0 * v0;
    u64 v3 = y & 5ull;
    u64 v4 = v3 - v2;
    u64 v5 = v2 * v2;
    u64 v6 = v5 + 255ull;
    u64 v7 = v2 + v1;
    u64 v8 = y ^ v2;
    u64 v9 = v2 ^ v2;
    u64 v10 = x & 255ull;
    u64 v11 = v4 & v7;
    u64 v12 = v10 ^ x;
    u64 v13 = v5 - 1000003ull;
    return (u8)v13;
}
static u8 ref_cb66_f1(u64 x, u64 y) {
    u64 v0 = x | x;
    u64 v1 = x | v0;
    u64 v2 = v1 & x;
    return (u8)v2;
}
static u8 ref_cb66_f2(u64 x, u64 y) {
    u64 v0 = x + 255ull;
    u64 v1 = x & x;
    u64 v2 = v0 | x;
    u64 v3 = y + 5ull;
    u64 v4 = v0 + v1;
    u64 v5 = v4 ^ v2;
    return (u8)v5;
}
static u8 ref_cb66_f3(u64 x, u64 y) {
    u64 v0 = y + 5ull;
    u64 v1 = x + y;
    u64 v2 = v1 + 1000003ull;
    u64 v3 = v2 ^ x;
    u64 v4 = v1 & v3;
    u64 v5 = x & 1000003ull;
    return (u8)v5;
}
static u64 ref_cb66_each(const void *a, void *d, intptr_t n, u8 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u8 r = f(LD(u64, a, i), s); ST(u8, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb66_two(u8 (*f)(u64, u64), u8 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_66(const void *, void *, intptr_t);
static int64_t ref_cb_66(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb66_each(a, d, n, ref_cb66_f0, s);
    return (int64_t)s;
}
int64_t chn_67(const void *, void *, intptr_t);
static int64_t ref_chn_67(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u16 x0 = LD(u16, a, i + 0);
        if ((x0 == x0)) goto t0;
        u16 v3 = (u16)(x0 - 97ull);
        u64 v4 = v3;
        if (!((v4 >= 16977ull))) goto t0;
        if ((((int16_t)x0 <= (int16_t)x0) || (x0 >= 17000ull))) goto t0;
        goto t1;
        t0: acc = acc ^ 55; goto j;
        t1: acc = acc ^ 87; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t ful_68(const void *, void *, intptr_t);
static int64_t ref_ful_68(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 0; j < 15; j++) {
            u64 x = LD(u8, a, i + j + 2), y;
            if ((x & 3) == 1) { acc = x; goto next; }
            y = x & 2 ? x * 35 : s - x;
            ST(u64, d, j + 2, y);
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t prt_69(const void *, void *, intptr_t);
static int64_t ref_prt_69(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 5;
    for (intptr_t i = 3; i <= n; i++) {
        u64 v = LD(u64, a, i);
        v = (u64)(v + LD(u64, d, g0 + i + -1));
        ST(u64, d, g0 + i + -1, v);
        ST(u64, d, g0 + i + -1, v);
        ST(u64, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_70(const void *, void *, intptr_t);
static int64_t ref_chn_70(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        double x0 = LD(double, a, i + 0);
        if (((x0 < x0) || (x0 <= x0))) goto t0;
        if (!((x0 < -1.5))) goto t0;
        goto t1;
        t0: acc = acc + 33; goto j;
        t1: acc = acc * 63; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_71(const void *, void *, intptr_t);
static int64_t ref_prt_71(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 3;
    intptr_t g2 = n * 2 + 6;
    for (intptr_t i = 1; i < n; i++) {
        u64 v = LD(u64, a, i);
        ST(u64, d, g0 + i + -1, v);
        v = (u64)(v - LD(u64, d, g0 + i + -2));
        ST(u64, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t swc_72(const void *, void *, intptr_t);
static int64_t ref_swc_72(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u16 r = LD(u16, a, i), x; u64 v, g;
        x = (u16)(r % 8 + 1ull);
        if (x == 1ull) { acc = 0; continue; }
        if (x == 4ull) { goto b1; }
        if (x == 2ull) { goto b2; }
        if (x == 3ull) { goto b3; }
        if (x == 5ull) { acc = 4; continue; }
        v = acc; g = 9; goto jn;
        b1: v = acc - 21; g = 1; goto jn;
        b2: v = acc * 27; g = 2; goto jn;
        b3: v = acc + 72; g = 3; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t swc_73(const void *, void *, intptr_t);
static int64_t ref_swc_73(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 5 + 2147483647ull);
        if (x == 2147483647ull) { goto b0; }
        if (x == 2147483654ull) { goto b1; }
        if (x == 2147483661ull) { goto b2; }
        v = acc; g = 9; goto jn;
        b0: v = acc * 60; g = 0; goto jn;
        b1: v = acc ^ 63; g = 1; goto jn;
        b2: v = acc * 70; g = 2; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t ful_74(const void *, void *, intptr_t);
static int64_t ref_ful_74(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 1; j < 3; j++) {
            u64 x = LD(u16, a, i + j + 2), y;
            if ((x & 3) == 1) { t = 77; break; }
            y = x & 64 ? x * 3 : s - x;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t swc_75(const void *, void *, intptr_t);
static int64_t ref_swc_75(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 5 + 0ull);
        if (x == 1ull) { goto b0; }
        if (x == 0ull) { goto b1; }
        if (x == 2ull) { goto b2; }
        v = acc; g = 9; goto jn;
        b0: v = acc * 15; g = 0; goto jn;
        b1: v = acc * 63; g = 1; goto jn;
        b2: v = acc - 48; g = 2; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t col_76(const void *, void *, intptr_t);
static int64_t ref_col_76(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s0 = (u32)-1;
    for (intptr_t i = 2; i < 9; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u32 n0 = s0 * (u32)x;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t chn_77(const void *, void *, intptr_t);
static int64_t ref_chn_77(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u16 x0 = LD(u16, a, i + 0);
        u64 v2 = x0;
        if (!((v2 <= 31ull))) goto t1;
        if (((int16_t)x0 <= (int16_t)8ull)) goto t1;
        if (((int16_t)x0 >= (int16_t)9ull)) goto t1;
        if (!((x0 != x0))) goto t0;
        u16 v7 = (u16)(x0 - 48ull);
        u64 v9 = x0;
        if (!(((v7 <= 1ull) || (v9 == 2ull)))) goto t0;
        goto t2;
        t0: acc = acc + 89; goto j;
        t1: acc = acc + 65; goto j;
        t2: acc = acc * 55; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t col_78(const void *, void *, intptr_t);
static int64_t ref_col_78(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)7;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 & (u64)x;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t swc_79(const void *, void *, intptr_t);
static int64_t ref_swc_79(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 9 + 0ull);
        if (x == 0ull) { goto b0; }
        if (x == 5ull) { goto b1; }
        if (x == 3ull) { goto b2; }
        if (x == 2ull) { goto b3; }
        if (x == 4ull) { goto b4; }
        if (x == 1ull) { goto b5; }
        v = acc; g = 9; goto jn;
        b0: v = acc ^ 83; g = 0; goto jn;
        b1: v = acc + 53; g = 1; goto jn;
        b2: v = acc - 96; g = 2; goto jn;
        b3: v = acc - 85; g = 3; goto jn;
        b4: v = acc - 65; g = 4; goto jn;
        b5: v = acc ^ 30; g = 5; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t col_80(const void *, void *, intptr_t);
static int64_t ref_col_80(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)0;
    for (intptr_t i = 2; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 ^ (u64)x;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t swc_81(const void *, void *, intptr_t);
static int64_t ref_swc_81(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u16 r = LD(u16, a, i), x; u64 v, g;
        x = (u16)(r % 9 + 0ull);
        if (x == 3ull) { v = acc; g = 0; goto jn; }
        if (x == 5ull) { goto b1; }
        if (x == 0ull) { acc = 2; continue; }
        if (x == 4ull) { goto b3; }
        ST(u64, d, 3, acc);
        if (x == 1ull) { goto b4; }
        if (x == 2ull) { goto b5; }
        v = acc; g = 9; goto jn;
        b1: v = acc + 77; g = 1; goto jn;
        b3: v = acc - 56; g = 3; goto jn;
        b4: v = acc ^ 92; g = 4; goto jn;
        b5: v = acc ^ 8; g = 5; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t ful_82(const void *, void *, intptr_t);
static int64_t ref_ful_82(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 1; j < 7; j++) {
            u64 x = LD(u8, a, i + j + 2), y;
            y = (x & 1) && !(x > s) ? 42 : t + 9;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
static u64 ref_cb83_f0(u64 x, u64 y) {
    u64 v0 = y - y;
    u64 v1 = v0 | x;
    return (u64)v1;
}
static u64 ref_cb83_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x | 255ull;
    u64 v1 = v0 ^ v0;
    u64 v2 = v0 * y;
    return (u64)v2;
}
static u64 ref_cb83_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u32, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb83_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_83(const void *, void *, intptr_t);
static int64_t ref_cb_83(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb83_each(a, d, n, ((x0 & 1) == 0 ? ref_cb83_f0 : ref_cb83_f1), s);
    return (int64_t)s;
}
int64_t col_84(const void *, void *, intptr_t);
static int64_t ref_col_84(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)-1; u64 s1 = (u64)1;
    for (intptr_t i = 2; i < 20; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 - (u64)y;
        u64 n1 = s1 - (u64)y;
        s0 = n0; s1 = n1;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    z = z * 1000003 + s1;
    return (int64_t)z;
}
int64_t chn_85(const void *, void *, intptr_t);
static int64_t ref_chn_85(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        if (((int32_t)x0 < (int32_t)x0)) goto t1;
        if (((int32_t)x0 <= (int32_t)2147483649ull)) goto t0;
        u32 v4 = (u32)(x0 - 1ull);
        u64 v5 = v4;
        if ((v5 == 2147483648ull)) goto t0;
        goto t2;
        t0: acc = acc ^ 25; goto j;
        t1: acc = acc + 9; goto j;
        t2: acc = acc * 89; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t swc_86(const void *, void *, intptr_t);
static int64_t ref_swc_86(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 7 + 0ull);
        if (x == 1ull) { v = acc; g = 0; goto jn; }
        if (x == 2ull) { goto b1; }
        if (x == 4ull) { v = acc; g = 2; goto jn; }
        ST(u64, d, 2, acc);
        if (x == 3ull) { v = acc; g = 3; goto jn; }
        if (x == 1ull) { goto b4; }
        v = acc; g = 9; goto jn;
        b1: v = acc * 61; g = 1; goto jn;
        b4: v = acc * 31; g = 4; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t prt_87(const void *, void *, intptr_t);
static int64_t ref_prt_87(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 4;
    intptr_t g2 = n * 2 + 4;
    for (intptr_t i = 0; i <= n; i++) {
        u32 v = LD(u32, a, i);
        v = (u32)(v - LD(u32, d, g1 + i + 1));
        v = (u32)(v + LD(u32, d, g2 + i + -1));
        v = (u32)(v ^ LD(u32, d, g0 + i + -2));
        ST(u32, d, g2 + i + -1, v);
        ST(u32, d, g1 + i + -1, v);
        ST(u32, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
static u64 ref_cb88_f0(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = y + 5ull;
    u64 v1 = y & x;
    u64 v2 = y & x;
    return (u64)v2;
}
static u64 ref_cb88_f1(u64 x, u64 y) {
    u64 v0 = x | x;
    u64 v1 = x + 3ull;
    return (u64)v1;
}
static u64 ref_cb88_f2(u64 x, u64 y) {
    u64 v0 = x + x;
    u64 v1 = v0 * x;
    u64 v2 = y - 1000003ull;
    u64 v3 = v1 & 5ull;
    u64 v4 = v2 - 255ull;
    u64 v5 = v0 ^ y;
    u64 v6 = v5 | 255ull;
    u64 v7 = v2 - 1000003ull;
    u64 v8 = v4 * v0;
    u64 v9 = v7 & 5ull;
    u64 v10 = v1 * 1000003ull;
    u64 v11 = v1 | 5ull;
    u64 v12 = v3 & x;
    u64 v13 = v6 & v2;
    return (u64)v13;
}
static u64 ref_cb88_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u8, a, i), s); ST(u64, d, i, r); s += (u64)r; } return s; }
static u64 ref_cb88_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_88(const void *, void *, intptr_t);
static int64_t ref_cb_88(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = (u64)((x0 & 8) == 0 ? ref_cb88_f0 : ref_cb88_f1)(x0, s);
    s = (u64)ref_cb88_f2(x0, s);
    return (int64_t)s;
}
int64_t prt_89(const void *, void *, intptr_t);
static int64_t ref_prt_89(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 3;
    intptr_t g2 = n * 2 + 4;
    for (intptr_t i = 0; i <= n; i++) {
        u16 v = LD(u16, a, i);
        ST(u16, d, g2 + i + 0, v);
        v = (u16)(v + LD(u16, d, g0 + i + -1));
        ST(u16, d, g0 + i + -1, v);
        v = (u16)(v - LD(u16, d, g0 + i + -1));
        ST(u16, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_90(const void *, void *, intptr_t);
static int64_t ref_chn_90(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        if ((x0 == 9ull)) goto t0;
        u32 v3 = (u32)(x0 - 4294967295ull);
        if (!(((int32_t)v3 <= (int32_t)31ull))) goto t0;
        if (!((x0 <= 25ull))) goto t0;
        if ((x0 > 24ull)) goto t0;
        if ((x0 != x0)) goto t0;
        goto t1;
        t0: acc = acc ^ 13; goto j;
        t1: acc = acc ^ 8; goto j;
        j: ;
    }
    return (int64_t)acc;
}
static u64 ref_cb91_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb91_f0((x - 1) >> 1, y + x);
    u64 v0 = x + 3ull;
    u64 v1 = v0 | y;
    return (u64)v1;
}
static u64 ref_cb91_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x & x;
    u64 v1 = v0 & 1000003ull;
    return (u64)v1;
}
static u64 ref_cb91_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u64, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb91_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_91(const void *, void *, intptr_t);
static int64_t ref_cb_91(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb91_each(a, d, n, ref_cb91_f0, s);
    s = ref_cb91_each(a, d, n, ref_cb91_f1, s);
    return (int64_t)s;
}
int64_t ful_92(const void *, void *, intptr_t);
static int64_t ref_ful_92(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 0; j < 14; j++) {
            u64 x = LD(u16, a, i + j + 2), y;
            if ((x & 3) == 1) { t = 77; break; }
            y = (x & 64) && !(x > s) ? 84 : t + 57;
            ST(u64, d, j + 2, y);
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t swc_93(const void *, void *, intptr_t);
static int64_t ref_swc_93(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u32 r = LD(u32, a, i), x; u64 v, g;
        x = (u32)(r % 5 + 97ull);
        if (x == 97ull) { goto b0; }
        if (x == 104ull) { goto b1; }
        if (x == 97ull) { goto b2; }
        v = acc; g = 9; goto jn;
        b0: v = acc - 59; g = 0; goto jn;
        b1: v = acc - 56; g = 1; goto jn;
        b2: v = acc ^ 56; g = 2; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t col_94(const void *, void *, intptr_t);
static int64_t ref_col_94(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)7;
    for (intptr_t i = 2; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 - (u64)y;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t chn_95(const void *, void *, intptr_t);
static int64_t ref_chn_95(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        float x0 = LD(float, a, i + 0);
        float x1 = LD(float, a, i + 1);
        if (!((x1 == x1))) goto t0;
        if (!(((x1 > 1.0) && (x1 < x0)))) goto t0;
        if (!(((x0 >= x0) && (x1 <= x0)))) goto t0;
        if (!((x1 <= 7.0))) goto t0;
        goto t1;
        t0: acc = acc + 3; goto j;
        t1: acc = acc + 46; goto j;
        j: ;
    }
    return (int64_t)acc;
}
static u64 ref_cb96_f0(u64 x, u64 y) {
    if (x <= 40 && (x & 1)) return ref_cb96_f0((x - 1) >> 1, y + x);
    u64 v0 = y | y;
    u64 v1 = v0 * y;
    u64 v2 = v1 ^ y;
    u64 v3 = v1 & v1;
    u64 v4 = v1 ^ y;
    u64 v5 = v2 - v0;
    u64 v6 = v4 ^ v0;
    u64 v7 = v6 | y;
    u64 v8 = v0 ^ v4;
    u64 v9 = y * 1000003ull;
    u64 v10 = v6 & x;
    u64 v11 = v5 + 3ull;
    u64 v12 = v10 + 3ull;
    u64 v13 = v4 ^ v7;
    return (u64)v13;
}
static u64 ref_cb96_f1(u64 x, u64 y) {
    if ((int64_t)x < (int64_t)y) return (u64)(y - x);
    u64 v0 = x * x;
    u64 v1 = y - y;
    u64 v2 = x + 255ull;
    return (u64)v2;
}
static u64 ref_cb96_f2(u64 x, u64 y) {
    u64 v0 = y ^ y;
    u64 v1 = y + v0;
    u64 v2 = y | y;
    u64 v3 = v1 | v1;
    u64 v4 = y & v0;
    u64 v5 = v3 * y;
    return (u64)v5;
}
static u64 ref_cb96_each(const void *a, void *d, intptr_t n, u64 (*f)(u64, u64), u64 s) { (void)d; for (intptr_t i = 0; i < n; i++) { u64 r = f(LD(u32, a, i), s); s += (u64)r; } return s; }
static u64 ref_cb96_two(u64 (*f)(u64, u64), u64 (*g)(u64, u64), u64 x, u64 y) { u64 w = (u64)f(x, y); return w ^ (u64)g(w, x); }
int64_t cb_96(const void *, void *, intptr_t);
static int64_t ref_cb_96(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1, x0 = LD(u64, a, 0);
    s = ref_cb96_each(a, d, n, ref_cb96_f2, s);
    return (int64_t)s;
}
int64_t col_97(const void *, void *, intptr_t);
static int64_t ref_col_97(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 ^ (u64)y;
        s0 = n0;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    return (int64_t)z;
}
int64_t prt_98(const void *, void *, intptr_t);
static int64_t ref_prt_98(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 2;
    for (intptr_t i = 1; i < (n - 3); i++) {
        u64 v = LD(u64, a, i);
        v = (u64)(v - LD(u64, d, g1 + i + -1));
        v = (u64)(v ^ LD(u64, d, g0 + i + -1));
        ST(u64, d, g1 + i + 0, v);
        v = (u64)(v - LD(u64, d, g1 + i + -1));
        ST(u64, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_99(const void *, void *, intptr_t);
static int64_t ref_chn_99(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u8 x0 = LD(u8, a, i + 0);
        u8 x1 = LD(u8, a, i + 1);
        u8 x2 = LD(u8, a, i + 2);
        if ((((int8_t)x1 > (int8_t)x0) && ((int8_t)x1 > (int8_t)x2))) goto t0;
        u8 v5 = (u8)(x2 - 1ull);
        if ((v5 == x0)) goto t0;
        if ((x1 == 51ull)) goto t0;
        if ((x0 == 47ull)) goto t0;
        if ((x2 != 80ull)) goto t0;
        goto t1;
        t0: acc = acc ^ 65; goto j;
        t1: acc = acc + 37; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_100(const void *, void *, intptr_t);
static int64_t ref_prt_100(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 5;
    for (intptr_t i = 1; i < n; i++) {
        u16 v = LD(u16, a, i);
        ST(u16, d, g1 + i + 0, v);
        v = (u16)(v ^ LD(u16, d, g0 + i + -2));
        v = (u16)(v - LD(u16, d, g0 + i + 1));
        v = (u16)(v + LD(u16, d, g0 + i + 1));
        ST(u16, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t swc_101(const void *, void *, intptr_t);
static int64_t ref_swc_101(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i), x; u64 v, g;
        x = (u64)(r % 6 + 18446744073709551612ull);
        if (x == 18446744073709551612ull) { v = acc; g = 0; goto jn; }
        if (x == 18446744073709551614ull) { goto b1; }
        if (x == 18446744073709551613ull) { goto b2; }
        v = acc; g = 9; goto jn;
        b1: v = acc * 76; g = 1; goto jn;
        b2: v = acc * 34; g = 2; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t chn_102(const void *, void *, intptr_t);
static int64_t ref_chn_102(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        if ((x0 == 31ull)) goto t1;
        u64 v3 = x0;
        if (((v3 == 77) && (x0 == 2ull))) goto t0;
        goto t2;
        t0: acc = acc ^ 41; goto j;
        t1: acc = acc + 29; goto j;
        t2: acc = acc ^ 79; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t chn_103(const void *, void *, intptr_t);
static int64_t ref_chn_103(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        double x0 = LD(double, a, i + 0);
        double x1 = LD(double, a, i + 1);
        double x2 = LD(double, a, i + 2);
        if ((x2 <= x0)) goto t0;
        if ((x1 == x0)) goto t0;
        if ((x2 == x1)) goto t0;
        if (!((x0 > 3.25))) goto t0;
        if (!((x1 <= 7.0))) goto t0;
        goto t1;
        t0: acc = acc * 42; goto j;
        t1: acc = acc + 42; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_104(const void *, void *, intptr_t);
static int64_t ref_prt_104(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 4;
    for (intptr_t i = 1; i <= n; i++) {
        u64 v = LD(u64, a, i);
        ST(u64, d, g0 + i + -1, v);
        v = (u64)(v - LD(u64, d, g1 + i + -1));
        ST(u64, d, g1 + i + -1, v);
        ST(u64, d, g0 + i + 1, v);
        v = (u64)(v ^ LD(u64, d, g0 + i + -1));
        ST(u64, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_105(const void *, void *, intptr_t);
static int64_t ref_chn_105(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        u32 v2 = (u32)(x0 - 2147483647ull);
        u64 v3 = v2;
        u64 v5 = x0;
        if (((v3 <= 26ull) && (v5 > 4294967294ull))) goto t0;
        u32 v8 = (u32)(x0 - 1ull);
        u64 v9 = v8;
        if ((((int64_t)v9 < (int64_t)0ull) && (x0 <= 3ull))) goto t0;
        goto t1;
        t0: acc = acc ^ 94; goto j;
        t1: acc = acc ^ 92; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t ful_106(const void *, void *, intptr_t);
static int64_t ref_ful_106(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = -2; j < 8; j++) {
            u64 x = LD(u8, a, i + j + 2), y;
            y = (x & 2) && !(x > s) ? 23 : t + 88;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t chn_107(const void *, void *, intptr_t);
static int64_t ref_chn_107(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        u32 x1 = LD(u32, a, i + 1);
        u32 x2 = LD(u32, a, i + 2);
        u64 v2 = x2;
        if ((v2 <= 2460032551ull)) goto t0;
        u64 v4 = x2;
        if (!((((int64_t)v4 < 77) && (x2 == 2460032552ull)))) goto t0;
        if ((x1 == 2460032558ull)) goto t0;
        goto t1;
        t0: acc = acc ^ 7; goto j;
        t1: acc = acc + 3; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t swc_108(const void *, void *, intptr_t);
static int64_t ref_swc_108(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i), x; u64 v, g;
        x = (u64)(r % 8 + 1ull);
        if (x == 1ull) { return 0; }
        if (x == 3ull) { goto b1; }
        if (x == 2ull) { goto b2; }
        if (x == 4ull) { goto b3; }
        if (x == 5ull) { acc = 4; continue; }
        v = acc; g = 9; goto jn;
        b1: v = acc * 25; g = 1; goto jn;
        b2: v = acc * 96; g = 2; goto jn;
        b3: v = acc + 16; g = 3; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t col_109(const void *, void *, intptr_t);
static int64_t ref_col_109(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = (u64)0; u32 s1 = (u32)1; u32 s2 = (u32)0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i), y = LD(u64, a, x >> 7 & 127);
        u64 n0 = s0 ^ (u64)x; n0 += n0;
        u32 n1 = s1 + (u32)y;
        u32 n2 = s2 & (u32)y;
        s0 = n0; s1 = n1; s2 = n2;
    }
    u64 z = 0;
    z = z * 1000003 + s0;
    z = z * 1000003 + s1;
    z = z * 1000003 + s2;
    return (int64_t)z;
}
int64_t chn_110(const void *, void *, intptr_t);
static int64_t ref_chn_110(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        float x0 = LD(float, a, i + 0);
        if (!((x0 == x0))) goto t0;
        if ((x0 >= 3.25)) goto t0;
        if (!((x0 >= 0.0))) goto t0;
        if ((x0 < 0.0)) goto t0;
        goto t1;
        t0: acc = acc * 28; goto j;
        t1: acc = acc ^ 33; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t swc_111(const void *, void *, intptr_t);
static int64_t ref_swc_111(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u8 r = LD(u8, a, i), x; u64 v, g;
        x = (u8)(r % 9 + 1ull);
        if (x == 1ull) { goto b0; }
        if (x == 2ull) { goto b1; }
        if (x == 3ull) { goto b2; }
        if (x == 6ull) { goto b3; }
        if (x == 4ull) { return 4; }
        if (x == 1ull) { goto b5; }
        v = acc; g = 9; goto jn;
        b0: v = acc - 10; g = 0; goto jn;
        b1: v = acc + 27; g = 1; goto jn;
        b2: v = acc ^ 4; g = 2; goto jn;
        b3: v = acc * 97; g = 3; goto jn;
        b5: v = acc ^ 37; g = 5; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t chn_112(const void *, void *, intptr_t);
static int64_t ref_chn_112(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u64 x0 = LD(u64, a, i + 0);
        u64 x1 = LD(u64, a, i + 1);
        u64 x2 = LD(u64, a, i + 2);
        if (!(((int64_t)x1 > (int64_t)25ull))) goto t0;
        if ((((int64_t)x1 > (int64_t)2ull) || ((int64_t)x2 >= (int64_t)x0))) goto t0;
        if (!(((int64_t)x0 >= (int64_t)3ull))) goto t0;
        goto t1;
        t0: acc = acc + 24; goto j;
        t1: acc = acc ^ 7; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t ful_113(const void *, void *, intptr_t);
static int64_t ref_ful_113(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 0; j < 5; j++) {
            u64 x = LD(u8, a, i + j + 2), y;
            y = x & 1 ? x * 63 : x;
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t ful_114(const void *, void *, intptr_t);
static int64_t ref_ful_114(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 5;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = acc, t = 0; intptr_t j;
        for (j = 0; j < 13; j++) {
            u64 x = LD(u32, a, i + j + 2), y;
            y = x & 2 ? x * 96 : x;
            ST(u64, d, j + 2, y);
            u64 s1 = s * 31 + y; t ^= s; s = s1;
        }
        acc = s + t;
        next: ;
    }
    return (int64_t)acc;
}
int64_t chn_115(const void *, void *, intptr_t);
static int64_t ref_chn_115(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        float x0 = LD(float, a, i + 0);
        float x1 = LD(float, a, i + 1);
        float x2 = LD(float, a, i + 2);
        if (!((x1 <= x1))) goto t0;
        if ((x2 > x2)) goto t0;
        if ((x2 == 1.0)) goto t0;
        if ((x2 > 7.0)) goto t0;
        if ((x2 <= x0)) goto t0;
        goto t1;
        t0: acc = acc * 56; goto j;
        t1: acc = acc + 90; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_116(const void *, void *, intptr_t);
static int64_t ref_prt_116(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 4;
    for (intptr_t i = 1; i < n; i++) {
        u64 v = LD(u64, a, i);
        ST(u64, d, g0 + i + 0, v);
        v = (u64)(v ^ LD(u64, d, g1 + i + 0));
        v = (u64)(v ^ LD(u64, d, g0 + i + -1));
        ST(u64, d, g1 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t chn_117(const void *, void *, intptr_t);
static int64_t ref_chn_117(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u32, a, i + 0);
        u32 v2 = (u32)(x0 - 2147483647ull);
        u64 v3 = v2;
        if (((int64_t)v3 < 77)) goto t0;
        u64 v5 = x0;
        if (!(((int64_t)v5 < 77))) goto t0;
        u64 v7 = x0;
        if (!((v7 == 123ull))) goto t0;
        u32 v9 = (u32)(x0 - 97ull);
        u64 v10 = v9;
        if (!((((int64_t)v10 >= (int64_t)95ull) && (x0 > 95ull)))) goto t0;
        u32 v14 = (u32)(x0 - 97ull);
        u64 v15 = v14;
        if ((v15 == 97ull)) goto t0;
        u32 v17 = (u32)(x0 - 2147483647ull);
        u64 v18 = v17;
        if (((int64_t)v18 < 77)) goto t0;
        goto t1;
        t0: acc = acc * 60; goto j;
        t1: acc = acc * 33; goto j;
        j: ;
    }
    return (int64_t)acc;
}
int64_t prt_118(const void *, void *, intptr_t);
static int64_t ref_prt_118(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 1;
    intptr_t g0 = n * 0 + 4;
    intptr_t g1 = n * 1 + 4;
    for (intptr_t i = 2; i < n; i++) {
        u16 v = LD(u16, a, i);
        ST(u16, d, g1 + i + 1, v);
        ST(u16, d, g0 + i + -1, v);
        v = (u16)(v ^ LD(u16, d, g0 + i + -1));
        v = (u16)(v - LD(u16, d, g0 + i + -1));
        ST(u16, d, g1 + i + 0, v);
        ST(u16, d, g0 + i, v);
        acc = acc * 31 + v;
    }
    return (int64_t)acc;
}
int64_t swc_119(const void *, void *, intptr_t);
static int64_t ref_swc_119(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 3;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i), x; u64 v, g;
        x = (u64)(r % 5 + 97ull);
        if (x == 97ull) { acc = 0; continue; }
        if (x == 98ull) { goto b1; }
        if (x == 99ull) { goto b2; }
        v = acc; g = 9; goto jn;
        b1: v = acc * 66; g = 1; goto jn;
        b2: v = acc - 67; g = 2; goto jn;
        jn: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"chn_0", chn_0, ref_chn_0},
    {"chn_1", chn_1, ref_chn_1},
    {"ful_2", ful_2, ref_ful_2},
    {"prt_3", prt_3, ref_prt_3},
    {"swc_4", swc_4, ref_swc_4},
    {"chn_5", chn_5, ref_chn_5},
    {"prt_6", prt_6, ref_prt_6},
    {"prt_7", prt_7, ref_prt_7},
    {"chn_8", chn_8, ref_chn_8},
    {"cb_9", cb_9, ref_cb_9},
    {"swc_10", swc_10, ref_swc_10},
    {"col_11", col_11, ref_col_11},
    {"prt_12", prt_12, ref_prt_12},
    {"swc_13", swc_13, ref_swc_13},
    {"chn_14", chn_14, ref_chn_14},
    {"chn_15", chn_15, ref_chn_15},
    {"swc_16", swc_16, ref_swc_16},
    {"prt_17", prt_17, ref_prt_17},
    {"chn_18", chn_18, ref_chn_18},
    {"prt_19", prt_19, ref_prt_19},
    {"col_20", col_20, ref_col_20},
    {"chn_21", chn_21, ref_chn_21},
    {"chn_22", chn_22, ref_chn_22},
    {"ful_23", ful_23, ref_ful_23},
    {"swc_24", swc_24, ref_swc_24},
    {"swc_25", swc_25, ref_swc_25},
    {"col_26", col_26, ref_col_26},
    {"chn_27", chn_27, ref_chn_27},
    {"swc_28", swc_28, ref_swc_28},
    {"ful_29", ful_29, ref_ful_29},
    {"cb_30", cb_30, ref_cb_30},
    {"ful_31", ful_31, ref_ful_31},
    {"col_32", col_32, ref_col_32},
    {"prt_33", prt_33, ref_prt_33},
    {"chn_34", chn_34, ref_chn_34},
    {"col_35", col_35, ref_col_35},
    {"prt_36", prt_36, ref_prt_36},
    {"cb_37", cb_37, ref_cb_37},
    {"col_38", col_38, ref_col_38},
    {"ful_39", ful_39, ref_ful_39},
    {"prt_40", prt_40, ref_prt_40},
    {"chn_41", chn_41, ref_chn_41},
    {"chn_42", chn_42, ref_chn_42},
    {"chn_43", chn_43, ref_chn_43},
    {"swc_44", swc_44, ref_swc_44},
    {"col_45", col_45, ref_col_45},
    {"chn_46", chn_46, ref_chn_46},
    {"prt_47", prt_47, ref_prt_47},
    {"col_48", col_48, ref_col_48},
    {"swc_49", swc_49, ref_swc_49},
    {"col_50", col_50, ref_col_50},
    {"chn_51", chn_51, ref_chn_51},
    {"prt_52", prt_52, ref_prt_52},
    {"chn_53", chn_53, ref_chn_53},
    {"ful_54", ful_54, ref_ful_54},
    {"col_55", col_55, ref_col_55},
    {"swc_56", swc_56, ref_swc_56},
    {"chn_57", chn_57, ref_chn_57},
    {"chn_58", chn_58, ref_chn_58},
    {"col_59", col_59, ref_col_59},
    {"col_60", col_60, ref_col_60},
    {"prt_61", prt_61, ref_prt_61},
    {"ful_62", ful_62, ref_ful_62},
    {"chn_63", chn_63, ref_chn_63},
    {"ful_64", ful_64, ref_ful_64},
    {"chn_65", chn_65, ref_chn_65},
    {"cb_66", cb_66, ref_cb_66},
    {"chn_67", chn_67, ref_chn_67},
    {"ful_68", ful_68, ref_ful_68},
    {"prt_69", prt_69, ref_prt_69},
    {"chn_70", chn_70, ref_chn_70},
    {"prt_71", prt_71, ref_prt_71},
    {"swc_72", swc_72, ref_swc_72},
    {"swc_73", swc_73, ref_swc_73},
    {"ful_74", ful_74, ref_ful_74},
    {"swc_75", swc_75, ref_swc_75},
    {"col_76", col_76, ref_col_76},
    {"chn_77", chn_77, ref_chn_77},
    {"col_78", col_78, ref_col_78},
    {"swc_79", swc_79, ref_swc_79},
    {"col_80", col_80, ref_col_80},
    {"swc_81", swc_81, ref_swc_81},
    {"ful_82", ful_82, ref_ful_82},
    {"cb_83", cb_83, ref_cb_83},
    {"col_84", col_84, ref_col_84},
    {"chn_85", chn_85, ref_chn_85},
    {"swc_86", swc_86, ref_swc_86},
    {"prt_87", prt_87, ref_prt_87},
    {"cb_88", cb_88, ref_cb_88},
    {"prt_89", prt_89, ref_prt_89},
    {"chn_90", chn_90, ref_chn_90},
    {"cb_91", cb_91, ref_cb_91},
    {"ful_92", ful_92, ref_ful_92},
    {"swc_93", swc_93, ref_swc_93},
    {"col_94", col_94, ref_col_94},
    {"chn_95", chn_95, ref_chn_95},
    {"cb_96", cb_96, ref_cb_96},
    {"col_97", col_97, ref_col_97},
    {"prt_98", prt_98, ref_prt_98},
    {"chn_99", chn_99, ref_chn_99},
    {"prt_100", prt_100, ref_prt_100},
    {"swc_101", swc_101, ref_swc_101},
    {"chn_102", chn_102, ref_chn_102},
    {"chn_103", chn_103, ref_chn_103},
    {"prt_104", prt_104, ref_prt_104},
    {"chn_105", chn_105, ref_chn_105},
    {"ful_106", ful_106, ref_ful_106},
    {"chn_107", chn_107, ref_chn_107},
    {"swc_108", swc_108, ref_swc_108},
    {"col_109", col_109, ref_col_109},
    {"chn_110", chn_110, ref_chn_110},
    {"swc_111", swc_111, ref_swc_111},
    {"chn_112", chn_112, ref_chn_112},
    {"ful_113", ful_113, ref_ful_113},
    {"ful_114", ful_114, ref_ful_114},
    {"chn_115", chn_115, ref_chn_115},
    {"prt_116", prt_116, ref_prt_116},
    {"chn_117", chn_117, ref_chn_117},
    {"prt_118", prt_118, ref_prt_118},
    {"swc_119", swc_119, ref_swc_119},
};
enum { SIZE = 8192 };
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
    static const int ns[] = {0, 1, 2, 3, 4, 5, 7, 8, 11, 16, 17, 23, 31, 33, 47, 64, 71, 97, 126};
    int bad = 0; long checks = 0;
    for (unsigned f = 0; f < sizeof fns / sizeof *fns; f++) {
        const char *nm = fns[f].name; int w = nm[0] == 'w', m = !strncmp(nm, "il_", 3) ? 19 : 13; /* long trips fill the widest vectors */
        for (unsigned q = 0; q < (w ? 96 : m * 4); q++) {
            int n = w ? (int)q : ns[q % m], kind = w ? (int)(q % 3 != 0) : (int)(q / m);
            fill(kind);
            int64_t g = fns[f].f(in, x + 1024, n), e = fns[f].ref(in, y + 1024, n);
            checks++;
            if (g != e || memcmp(x, y, SIZE)) {
                if (bad++ < 10) printf("FAIL %s n=%d fill=%d: %llx, want %llx%s\n", nm, n, kind, (unsigned long long)g, (unsigned long long)e, memcmp(x, y, SIZE) ? ", memory differs" : "");
            }
        }
    }
    printf("loop_chains: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
