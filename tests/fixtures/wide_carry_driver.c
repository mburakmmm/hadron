/* Reference functions and checks of wide_carry.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
int64_t fl_0(const void *, void *, intptr_t);
static int64_t ref_fl_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 3); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { float x = LD(float, a, i), s = LD(float, d, k); float y = CN((float)(x * s)); ST(float, d, i + 16, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t cy_1(const void *, void *, intptr_t);
static int64_t ref_cy_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 3 + 8; w += (u32)n;
        float x0 = LD(float, d, ix + 0);
        float x1 = LD(float, a, ix + 0);
        float x2 = CN((float)(x1 * x0));
        ST(float, d, ix + 1, x2);
 (void)x0; (void)x1; (void)x2;
    }
    return 0;
}
int64_t cy_2(const void *, void *, intptr_t);
static int64_t ref_cy_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        u64 x0 = LD(u64, d, ix + 5);
        u64 x1 = LD(u64, a, ix + 0);
        u64 x2 = (u64)((u64)x1 ^ (u64)x0);
        ST(u64, d, ix + 6, x2);
 (void)x0; (void)x1; (void)x2;
    }
    return 0;
}
int64_t sk_3(const void *, void *, intptr_t);
static int64_t ref_sk_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u64 m[4]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 3), j = (intptr_t)((x >> 32) & 3);
        u64 vk = m[k];
        u64 s = (u64)(vk + (u64)x);
        m[j + 0] = s; u64 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t sk_4(const void *, void *, intptr_t);
static int64_t ref_sk_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u64 m[16]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 15), j = (intptr_t)((x >> 32) & 15);
        u64 vk = m[k];
        u64 s = (u64)(vk + (u64)x);
        m[j + 0] = s; u64 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t sk_5(const void *, void *, intptr_t);
static int64_t ref_sk_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u32 m[4]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 3), j = (intptr_t)((x >> 32) & 1);
        u32 vk = m[k];
        u32 s = (u32)(vk + (u32)x);
        m[j + 0] = s; u32 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t wd_6(const void *, void *, intptr_t);
static int64_t ref_wd_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)(s128)(int64_t)v4;
    u128 v6 = v5 << 64;
    u128 v7 = (u128)v1;
    u128 v8 = (u128)(s128)(int64_t)v1;
    u128 v9 = v8 >> 64;
    u128 v10 = v8 - ((u128)0xf552c9402cdf2afull << 64 | 0x19de2bc1b4ff00aeull);
    u64 v11 = (u64)v7;
    u128 v12 = (u128)v11;
    u128 v13 = v10 / (u128)641ull;
    ST(u128, d, 0, v10);
    ST(u128, d, 1, v12);
    ST(u128, d, 2, v13);
    u64 v14 = v1 ^ v2;
    u64 v15 = v14 ^ v3;
    u64 v16 = v15 ^ v4;
    u64 v17 = v16 ^ v11;
    return (int64_t)v17;
}
int64_t sk_7(const void *, void *, intptr_t);
static int64_t ref_sk_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) double m[8]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 7), j = (intptr_t)((x >> 32) & 7);
        double vk = m[k];
        double s = vk + (double)j;
        m[j + 0] = s; double m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)(int64_t)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t cy_8(const void *, void *, intptr_t);
static int64_t ref_cy_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 3 + 8; w += (u32)n;
        u32 x0 = LD(u32, d, ix + 5);
        u32 x1 = LD(u32, a, ix + 0);
        u32 x2 = (u32)((u64)x1 * (u64)x0);
        u32 x3 = (u32)((u64)x2 ^ (u64)x1);
        if ((int32_t)x0 < (int32_t)x3)
        ST(u32, d, ix + 8, x3);
        u32 x4 = LD(u32, d, ix + 5);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4;
    }
    return (int64_t)w;
}
int64_t sh_9(const void *, void *, intptr_t);
static int64_t ref_sh_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float b = LD(float, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        float x = LD(float, a, i); int c = x <= b; if (c) o = b; if (c) at = i; b = c ? x : b;
    }
    ST(float, d, 0, b); ST(float, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t fl_10(const void *, void *, intptr_t);
static int64_t ref_fl_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 3); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u16 x = LD(u16, a, i), s = LD(u16, d, k); u16 y = ((u16)(x + s)); ST(u16, d, i + 1, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t cy_11(const void *, void *, intptr_t);
static int64_t ref_cy_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * -1 + 40; w += (u32)n;
        u16 x0 = LD(u16, d, ix + 4);
        u16 x1 = LD(u16, d, ix + 4);
        u16 x2 = LD(u16, d, ix + 7);
        u16 x3 = LD(u16, a, ix + 0);
        u16 x4 = (u16)((u64)x3 + (u64)x0);
        ST(u16, d, ix + 4, x4);
        u16 x5 = LD(u16, d, ix + 4);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5;
    }
    return (int64_t)w;
}
int64_t fl_12(const void *, void *, intptr_t);
static int64_t ref_fl_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u32 x = LD(u32, a, i), s = LD(u32, d, k); u32 y = ((u32)(x * s)); ST(u32, d, i + 40, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t cy_13(const void *, void *, intptr_t);
static int64_t ref_cy_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 2 + 8; w += (u32)n;
        u16 x0 = LD(u16, d, ix + 5);
        u16 x1 = LD(u16, d, ix + 5);
        u16 x2 = (u16)((u64)x1 ^ (u64)x1);
        ST(u16, d, ix + 5, x2);
        u16 x3 = LD(u16, d, ix + 7);
 (void)x0; (void)x1; (void)x2; (void)x3;
    }
    return 0;
}
int64_t cy_14(const void *, void *, intptr_t);
static int64_t ref_cy_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        u8 x0 = LD(u8, d, ix + 2);
        u8 x1 = LD(u8, d, ix + 2);
        u8 x2 = (u8)((u64)x1 + (u64)x0);
        u8 x3 = (u8)((u64)x2 * (u64)x1);
        u8 x4 = (u8)((u64)x3 + (u64)x2);
        ST(u8, d, ix + 1, x4);
        u8 x5 = LD(u8, d, ix + 0);
        u8 x6 = (u8)((u64)x5 * (u64)x2);
        u8 x7 = (u8)((u64)x6 + (u64)x1);
        u8 x8 = (u8)((u64)x7 ^ (u64)x1);
        ST(u8, d, ix + 1, x8);
        u8 x9 = LD(u8, d, ix + 0);
        u8 x10 = (u8)((u64)x9 + (u64)x5);
        u8 x11 = (u8)((u64)x10 ^ (u64)x10);
        ST(u8, d, ix + 1, x11);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6; (void)x7; (void)x8; (void)x9; (void)x10; (void)x11;
    }
    return 0;
}
int64_t fl_15(const void *, void *, intptr_t);
static int64_t ref_fl_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 15); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { float x = LD(float, a, i), s = LD(float, d, k); float y = CN((float)(x + s)); ST(float, d, i + 0, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t wd_16(const void *, void *, intptr_t);
static int64_t ref_wd_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)(s128)(int64_t)v1;
    u128 v6 = (u128)v3;
    u128 v7 = (u128)v4;
    u128 v8 = v7 >> 1;
    u128 v9 = (u128)v1;
    u128 v10 = v9 << 64;
    u128 v11 = (u128)v4;
    u128 v12 = v10 ^ v11;
    u128 v13 = v11 >> 64;
    u64 v14 = (u64)v13;
    u128 v15 = (u128)v14;
    u128 v16 = v15 | v8;
    int v17 = (u128)v15 > (u128)v12;
    u64 v18 = (u64)v17;
    u128 v19 = v15 | v8;
    u128 v20 = v15 * ((u128)0x0ull << 64 | 0x1ull);
    u128 v21 = v13 % (u128)4611686018427387904ull;
    ST(u128, d, 0, v19);
    ST(u128, d, 1, v20);
    ST(u128, d, 2, v21);
    u64 v22 = v1 ^ v2;
    u64 v23 = v22 ^ v3;
    u64 v24 = v23 ^ v4;
    u64 v25 = v24 ^ v14;
    u64 v26 = v25 ^ v18;
    return (int64_t)v26;
}
int64_t dg_17(const void *, void *, intptr_t);
static int64_t ref_dg_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 10; cnt++; q = v / 10; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 65535, y = (int32_t)((uint32_t)w >> 16) & 255; acc ^= (u64)(int64_t)(x * 1000 - y + last);
    }
    return (int64_t)acc;
}
int64_t fl_18(const void *, void *, intptr_t);
static int64_t ref_fl_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u32 x = LD(u32, a, i), s = LD(u32, d, k); u32 y = ((u32)(x * s)); ST(u32, d, i + 0, y);
        acc += (u64)y;
    }
    return (int64_t)acc;
}
int64_t sk_19(const void *, void *, intptr_t);
static int64_t ref_sk_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) double m[8]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 7), j = (intptr_t)((x >> 32) & 3);
        double vk = m[k];
        double s = vk + (double)j;
        m[j + 2] = s; double m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)(int64_t)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t wd_20(const void *, void *, intptr_t);
static int64_t ref_wd_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v2;
    u128 v6 = v5 << 64;
    u128 v7 = (u128)(s128)(int64_t)v3;
    u128 v8 = v7 << 64;
    u128 v9 = (u128)v1;
    u128 v10 = v9 << 64;
    u128 v11 = v8 >> 64;
    u64 v12 = (u64)v11;
    u128 v13 = (u128)v12;
    u128 v14 = v9 << 1;
    u128 v15 = v11 ^ v14;
    u128 v16 = v11 << 64;
    ST(u128, d, 0, v14);
    ST(u128, d, 1, v15);
    ST(u128, d, 2, v16);
    u64 v17 = v1 ^ v2;
    u64 v18 = v17 ^ v3;
    u64 v19 = v18 ^ v4;
    u64 v20 = v19 ^ v12;
    return (int64_t)v20;
}
int64_t fl_21(const void *, void *, intptr_t);
static int64_t ref_fl_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { double x = LD(double, a, i), s = LD(double, d, k); double y = CN((double)(x * s)); ST(double, d, i + 16, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t wd_22(const void *, void *, intptr_t);
static int64_t ref_wd_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v4;
    u128 v6 = (u128)v3;
    u128 v7 = (u128)(s128)(int64_t)v2;
    int v8 = (u128)v5 <= (u128)v5;
    u128 v9 = v8 ? v6 : v5;
    u128 v10 = (u128)v1;
    u128 v11 = v10 << 64;
    u128 v12 = (u128)v3;
    u128 v13 = v11 ^ v12;
    u128 v14 = v12 | v11;
    u128 v15 = v10 + v9;
    u128 v16 = v11 >> 63;
    u128 v17 = v16 & v14;
    u128 v18 = v16 << 23;
    u128 v19 = (u128)((s128)v18 >> 63);
    u128 v20 = (u128)((s128)v19 >> 100);
    u128 v21 = v17 ^ v14;
    u128 v22 = v20 << 100;
    u128 v23 = (u128)v1;
    u128 v24 = v23 << 64;
    u128 v25 = (u128)v4;
    u128 v26 = v24 | v25;
    u64 v27 = (u64)v22;
    u128 v28 = (u128)v27;
    u128 v29 = v26 % (u128)4611686018427387904ull;
    ST(u128, d, 0, v26);
    ST(u128, d, 1, v28);
    ST(u128, d, 2, v29);
    u64 v30 = v1 ^ v2;
    u64 v31 = v30 ^ v3;
    u64 v32 = v31 ^ v4;
    u64 v33 = v32 ^ v27;
    return (int64_t)v33;
}
int64_t dg_23(const void *, void *, intptr_t);
static int64_t ref_dg_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 7; cnt++; q = v / 7; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 255, y = (int32_t)((uint32_t)w >> 16) & 7; acc ^= (u64)(int64_t)(x * 1000 - y + last);
    }
    return (int64_t)acc;
}
int64_t wd_24(const void *, void *, intptr_t);
static int64_t ref_wd_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)(s128)(int64_t)v3;
    u128 v6 = (u128)(s128)(int64_t)v1;
    u128 v7 = v6 << 64;
    u128 v8 = (u128)v1;
    u128 v9 = v8 << 64;
    u128 v10 = v8 ^ v5;
    u128 v11 = v10 - v9;
    u128 v12 = v10 >> 64;
    u64 v13 = (u64)v12;
    u128 v14 = (u128)v13;
    u128 v15 = (u128)v13;
    u128 v16 = v15 << 64;
    u128 v17 = (u128)v2;
    u128 v18 = v16 ^ v17;
    u128 v19 = v18 - v15;
    u128 v20 = v17 * v7;
    int v21 = (s128)v17 >= (s128)v8;
    u128 v22 = v21 ? v7 : v17;
    int v23 = (s128)v18 > (s128)v7;
    u64 v24 = (u64)v23;
    ST(u128, d, 0, v19);
    ST(u128, d, 1, v20);
    ST(u128, d, 2, v22);
    u64 v25 = v1 ^ v2;
    u64 v26 = v25 ^ v3;
    u64 v27 = v26 ^ v4;
    u64 v28 = v27 ^ v13;
    u64 v29 = v28 ^ v24;
    return (int64_t)v29;
}
int64_t fl_25(const void *, void *, intptr_t);
static int64_t ref_fl_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { float x = LD(float, a, i), s = LD(float, d, k); float y = CN((float)(x * s)); ST(float, d, i + 1, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t wd_26(const void *, void *, intptr_t);
static int64_t ref_wd_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v2;
    u128 v6 = v5 << 64;
    u128 v7 = (u128)(s128)(int64_t)v3;
    u128 v8 = (u128)v3;
    u128 v9 = v8 / (u128)10ull;
    u128 v10 = v6 + v7;
    u128 v11 = (u128)v1;
    u128 v12 = v11 << 64;
    u128 v13 = (u128)v3;
    u128 v14 = v12 + v13;
    u128 v15 = v14 << 65;
    ST(u128, d, 0, v13);
    ST(u128, d, 1, v14);
    ST(u128, d, 2, v15);
    u64 v16 = v1 ^ v2;
    u64 v17 = v16 ^ v3;
    u64 v18 = v17 ^ v4;
    return (int64_t)v18;
}
int64_t wd_27(const void *, void *, intptr_t);
static int64_t ref_wd_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)(s128)(int64_t)v2;
    u128 v6 = v5 << 64;
    u128 v7 = (u128)v3;
    u128 v8 = v7 << 64;
    u128 v9 = (u128)(s128)(int64_t)v2;
    int v10 = (u128)v8 == (u128)v9;
    u128 v11 = v10 ? v7 : v8;
    u128 v12 = v8 % (u128)10ull;
    u128 v13 = v9 | v9;
    u128 v14 = v9 << 63;
    u128 v15 = v12 / (u128)1000000000000ull;
    u128 v16 = v14 & ((u128)0x1ull << 64 | 0x0ull);
    u128 v17 = v15 ^ ((u128)0x8000000000000000ull << 64 | 0x0ull);
    u128 v18 = v14 + v16;
    ST(u128, d, 0, v16);
    ST(u128, d, 1, v17);
    ST(u128, d, 2, v18);
    u64 v19 = v1 ^ v2;
    u64 v20 = v19 ^ v3;
    u64 v21 = v20 ^ v4;
    return (int64_t)v21;
}
int64_t sk_28(const void *, void *, intptr_t);
static int64_t ref_sk_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u32 m[8]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 7), j = (intptr_t)((x >> 32) & 3);
        u32 vk = m[k];
        u32 s = (u32)(vk + (u32)x);
        m[j + 2] = s; u32 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t dg_29(const void *, void *, intptr_t);
static int64_t ref_dg_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 10; cnt++; q = v / 10; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 65535, y = (int32_t)((uint32_t)w >> 16) & 4095; acc ^= (u64)(int64_t)(x * 3 - y + last);
    }
    return (int64_t)acc;
}
int64_t fl_30(const void *, void *, intptr_t);
static int64_t ref_fl_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 15); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { double x = LD(double, a, i), s = LD(double, d, k); double y = CN((double)(x * s)); ST(double, d, i + 0, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t fl_31(const void *, void *, intptr_t);
static int64_t ref_fl_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 3); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u16 x = LD(u16, a, i), s = LD(u16, d, k); u16 y = ((u16)(x & s)); ST(u16, d, i + 16, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t dg_32(const void *, void *, intptr_t);
static int64_t ref_dg_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 16; cnt++; q = v / 16; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 65535, y = (int32_t)((uint32_t)w >> 16) & 7; acc ^= (u64)(int64_t)(x * 1000 - y + last);
    }
    return (int64_t)acc;
}
int64_t fl_33(const void *, void *, intptr_t);
static int64_t ref_fl_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 15); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u64 x = LD(u64, a, i), s = LD(u64, d, k); u64 y = ((u64)(x ^ s)); ST(u64, d, i + 7, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t sh_34(const void *, void *, intptr_t);
static int64_t ref_sh_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float b = LD(float, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        float x = LD(float, a, i); int c = x > b; if (c) o = b; if (c) at = i; b = c ? x : b;
    }
    ST(float, d, 0, b); ST(float, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t sk_35(const void *, void *, intptr_t);
static int64_t ref_sk_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u8 m[4]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 3), j = (intptr_t)((x >> 32) & 3);
        u8 vk = m[k];
        u8 s = (u8)(vk + (u8)x);
        m[j + 0] = s; u8 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t wd_36(const void *, void *, intptr_t);
static int64_t ref_wd_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v2;
    u128 v6 = (u128)v1;
    u128 v7 = (u128)v1;
    u128 v8 = v5 * v6;
    int v9 = (u128)v6 >= (u128)v5;
    u64 v10 = (u64)v9;
    int v11 = (u128)v6 == (u128)((u128)0xffffffffffffffffull << 64 | 0xffffffffffffffffull);
    u64 v12 = (u64)v11;
    u128 v13 = v6 * v8;
    u64 v14 = (u64)v8;
    u128 v15 = (u128)v14;
    int v16 = (u128)v8 != (u128)((u128)0xc8c876664f008cc7ull << 64 | 0x0ull);
    u128 v17 = v16 ? v7 : v8;
    u128 v18 = v17 & v15;
    u128 v19 = v13 ^ v8;
    ST(u128, d, 0, v17);
    ST(u128, d, 1, v18);
    ST(u128, d, 2, v19);
    u64 v20 = v1 ^ v2;
    u64 v21 = v20 ^ v3;
    u64 v22 = v21 ^ v4;
    u64 v23 = v22 ^ v10;
    u64 v24 = v23 ^ v12;
    u64 v25 = v24 ^ v14;
    return (int64_t)v25;
}
int64_t cy_37(const void *, void *, intptr_t);
static int64_t ref_cy_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        double x0 = LD(double, d, ix + 6);
        double x1 = LD(double, a, ix + 0);
        double x2 = CN((double)(x1 + x0));
        ST(double, d, ix + 6, x2);
        double x3 = LD(double, d, ix + 5);
 (void)x0; (void)x1; (void)x2; (void)x3;
    }
    return 0;
}
int64_t cy_38(const void *, void *, intptr_t);
static int64_t ref_cy_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        u64 x0 = LD(u64, d, ix + 4);
        u64 x1 = LD(u64, d, ix + 6);
        u64 x2 = LD(u64, a, ix + 0);
        u64 x3 = (u64)((u64)x2 - (u64)x1);
        u64 x4 = (u64)((u64)x3 + (u64)x0);
        ST(u64, d, ix + 5, x4);
        u64 x5 = (u64)((u64)x4 ^ (u64)x3);
        ST(u64, d, ix + 7, x5);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5;
    }
    return 0;
}
int64_t sh_39(const void *, void *, intptr_t);
static int64_t ref_sh_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double b = LD(double, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        double x = LD(double, a, i); int c = x >= b; if (c) o = b; if (c) at = i; b = c ? x : b;
    }
    ST(double, d, 0, b); ST(double, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t sh_40(const void *, void *, intptr_t);
static int64_t ref_sh_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double b = LD(double, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        double x = LD(double, a, i); int c = x >= b; if (c) o = b; if (c) at = i; b = c ? b : x;
    }
    ST(double, d, 0, b); ST(double, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t fl_41(const void *, void *, intptr_t);
static int64_t ref_fl_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u32 x = LD(u32, a, i), s = LD(u32, d, k); u32 y = ((u32)(x * s)); ST(u32, d, i + 0, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t sk_42(const void *, void *, intptr_t);
static int64_t ref_sk_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u64 m[16]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 15), j = (intptr_t)((x >> 32) & 7);
        u64 vk = m[k];
        u64 s = (u64)(vk + (u64)x);
        m[j + 1] = s; u64 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t cy_43(const void *, void *, intptr_t);
static int64_t ref_cy_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * -1 + 40; w += (u32)n;
        u32 x0 = LD(u32, d, ix + 5);
        u32 x1 = LD(u32, d, ix + 6);
        u32 x2 = (u32)((u64)x1 ^ (u64)x1);
        u32 x3 = (u32)((u64)x2 * (u64)x2);
        u32 x4 = (u32)((u64)x3 * (u64)x3);
        ST(u32, d, ix + 4, x4);
        u32 x5 = (u32)((u64)x4 + (u64)x1);
        u32 x6 = (u32)((u64)x5 * (u64)x2);
        u32 x7 = (u32)((u64)x6 * (u64)x0);
        ST(u32, d, ix + 7, x7);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6; (void)x7;
    }
    return (int64_t)w;
}
int64_t sh_44(const void *, void *, intptr_t);
static int64_t ref_sh_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    int64_t b = LD(int64_t, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t x = LD(int64_t, a, i); int c = x <= b;  if (c) at = i; b = c ? x : b;
    }
    ST(int64_t, d, 0, b); ST(int64_t, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t sk_45(const void *, void *, intptr_t);
static int64_t ref_sk_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u8 m[4]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 3), j = (intptr_t)((x >> 32) & 3);
        u8 vk = m[k];
        u8 s = (u8)(vk + (u8)x);
        m[j + 0] = s; u8 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t cy_46(const void *, void *, intptr_t);
static int64_t ref_cy_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        u64 x0 = LD(u64, d, ix + 2);
        u64 x1 = (u64)((u64)x0 * (u64)x0);
        u64 x2 = (u64)((u64)x1 * (u64)x0);
        u64 x3 = (u64)((u64)x2 + (u64)x2);
        if ((int64_t)x0 < (int64_t)x3)
        ST(u64, d, ix + 1, x3);
        u64 x4 = (u64)((u64)x3 ^ (u64)x0);
        ST(u64, d, ix + 1, x4);
        u64 x5 = (u64)((u64)x4 ^ (u64)x2);
        u64 x6 = (u64)((u64)x5 * (u64)x3);
        u64 x7 = (u64)((u64)x6 * (u64)x2);
        if ((int64_t)x0 < (int64_t)x7)
        ST(u64, d, ix + 2, x7);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6; (void)x7;
    }
    return 0;
}
int64_t wd_47(const void *, void *, intptr_t);
static int64_t ref_wd_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v1;
    u128 v6 = (u128)v3;
    u128 v7 = (u128)v1;
    u128 v8 = v6 & ((u128)0x1ull << 64 | 0x0ull);
    u128 v9 = v8 | v6;
    u128 v10 = v7 >> 1;
    u128 v11 = v6 | v7;
    int v12 = (u128)v7 != (u128)v11;
    u64 v13 = (u64)v12;
    u128 v14 = v9 % (u128)9223372036854775807ull;
    int v15 = (u128)v11 < (u128)v7;
    u128 v16 = v15 ? v14 : v11;
    u128 v17 = v14 / (u128)5538581ull;
    u128 v18 = v11 << 64;
    u64 v19 = (u64)v14;
    u128 v20 = (u128)v19;
    u128 v21 = v16 >> 63;
    u128 v22 = v18 | v7;
    u128 v23 = v18 / (u128)1135016014423ull;
    u128 v24 = v20 | v5;
    ST(u128, d, 0, v22);
    ST(u128, d, 1, v23);
    ST(u128, d, 2, v24);
    u64 v25 = v1 ^ v2;
    u64 v26 = v25 ^ v3;
    u64 v27 = v26 ^ v4;
    u64 v28 = v27 ^ v13;
    u64 v29 = v28 ^ v19;
    return (int64_t)v29;
}
int64_t cy_48(const void *, void *, intptr_t);
static int64_t ref_cy_48(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        float x0 = LD(float, d, ix + 2);
        float x1 = LD(float, d, ix + 2);
        float x2 = LD(float, a, ix + 0);
        float x3 = CN((float)(x2 - x2));
        float x4 = CN((float)(x3 * x0));
        ST(float, d, ix + 1, x4);
        float x5 = CN((float)(x4 - x1));
        ST(float, d, ix + 1, x5);
        float x6 = LD(float, d, ix + 1);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6;
    }
    return (int64_t)w;
}
int64_t dg_49(const void *, void *, intptr_t);
static int64_t ref_dg_49(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 10; cnt++; q = v / 10; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 65535, y = (int32_t)((uint32_t)w >> 16) & 255; acc ^= (u64)(int64_t)(x * 3 - y + last);
    }
    return (int64_t)acc;
}
int64_t sk_50(const void *, void *, intptr_t);
static int64_t ref_sk_50(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u32 m[8]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 7), j = (intptr_t)((x >> 32) & 3);
        u32 vk = m[k];
        u32 s = (u32)(vk + (u32)x);
        m[j + 0] = s; u32 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t sk_51(const void *, void *, intptr_t);
static int64_t ref_sk_51(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u64 m[16]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 15), j = (intptr_t)((x >> 32) & 15);
        u64 vk = m[k];
        u64 s = (u64)(vk + (u64)x);
        m[j + 0] = s; u64 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t wd_52(const void *, void *, intptr_t);
static int64_t ref_wd_52(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)(s128)(int64_t)v2;
    u128 v6 = v5 << 64;
    u128 v7 = (u128)v4;
    u128 v8 = (u128)v1;
    u128 v9 = v8 << 64;
    u128 v10 = v8 >> 64;
    u64 v11 = (u64)v10;
    u128 v12 = (u128)v11;
    u128 v13 = v8 / (u128)3ull;
    u128 v14 = v12 * v6;
    u128 v15 = (u128)v1;
    u128 v16 = v15 << 64;
    u128 v17 = (u128)v1;
    u128 v18 = v16 | v17;
    u128 v19 = v15 >> 64;
    u64 v20 = (u64)v19;
    u128 v21 = (u128)v20;
    u128 v22 = v16 & v19;
    u128 v23 = v18 ^ ((u128)0x8000000000000000ull << 64 | 0x0ull);
    u128 v24 = v19 | v9;
    ST(u128, d, 0, v22);
    ST(u128, d, 1, v23);
    ST(u128, d, 2, v24);
    u64 v25 = v1 ^ v2;
    u64 v26 = v25 ^ v3;
    u64 v27 = v26 ^ v4;
    u64 v28 = v27 ^ v11;
    u64 v29 = v28 ^ v20;
    return (int64_t)v29;
}
int64_t fl_53(const void *, void *, intptr_t);
static int64_t ref_fl_53(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 15); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u32 x = LD(u32, a, i), s = LD(u32, d, k); u32 y = ((u32)(x & s)); ST(u32, d, i + 16, y);
        acc += (u64)y;
    }
    return (int64_t)acc;
}
int64_t sh_54(const void *, void *, intptr_t);
static int64_t ref_sh_54(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    int64_t b = LD(int64_t, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t x = LD(int64_t, a, i); int c = x < b;  if (c) at = i; b = c ? x : b;
    }
    ST(int64_t, d, 0, b); ST(int64_t, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t fl_55(const void *, void *, intptr_t);
static int64_t ref_fl_55(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 3); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u8 x = LD(u8, a, i), s = LD(u8, d, k); u8 y = ((u8)(x ^ s)); ST(u8, d, i + 40, y);
        acc += (u64)y;
    }
    return (int64_t)acc;
}
int64_t sk_56(const void *, void *, intptr_t);
static int64_t ref_sk_56(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u8 m[16]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 15), j = (intptr_t)((x >> 32) & 15);
        u8 vk = m[k];
        u8 s = (u8)(vk + (u8)x);
        m[j + 0] = s; u8 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t dg_57(const void *, void *, intptr_t);
static int64_t ref_dg_57(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 7; cnt++; q = v / 7; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 65535, y = (int32_t)((uint32_t)w >> 16) & 7; acc ^= (u64)(int64_t)(x * 1000 - y + last);
    }
    return (int64_t)acc;
}
int64_t dg_58(const void *, void *, intptr_t);
static int64_t ref_dg_58(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 16; cnt++; q = v / 16; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 255, y = (int32_t)((uint32_t)w >> 16) & 4095; acc ^= (u64)(int64_t)(x * 40000 - y + last);
    }
    return (int64_t)acc;
}
int64_t cy_59(const void *, void *, intptr_t);
static int64_t ref_cy_59(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * -1 + 40; w += (u32)n;
        u64 x0 = LD(u64, d, ix + 5);
        u64 x1 = LD(u64, d, ix + 5);
        u64 x2 = LD(u64, d, ix + 5);
        u64 x3 = LD(u64, a, ix + 0);
        u64 x4 = (u64)((u64)x3 * (u64)x3);
        u64 x5 = (u64)((u64)x4 + (u64)x2);
        ST(u64, d, ix + 3, x5);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5;
    }
    return (int64_t)w;
}
int64_t cy_60(const void *, void *, intptr_t);
static int64_t ref_cy_60(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 3 + 8; w += (u32)n;
        u16 x0 = LD(u16, d, ix + 6);
        u16 x1 = LD(u16, d, ix + 5);
        u16 x2 = LD(u16, d, ix + 6);
        u16 x3 = (u16)((u64)x2 * (u64)x0);
        ST(u16, d, ix + 7, x3);
        u16 x4 = LD(u16, d, ix + 8);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4;
    }
    return 0;
}
int64_t cy_61(const void *, void *, intptr_t);
static int64_t ref_cy_61(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 3 + 8; w += (u32)n;
        u64 x0 = LD(u64, d, ix + -1);
        u64 x1 = LD(u64, a, ix + 0);
        u64 x2 = (u64)((u64)x1 * (u64)x0);
        u64 x3 = (u64)((u64)x2 ^ (u64)x2);
        u64 x4 = (u64)((u64)x3 - (u64)x0);
        ST(u64, d, ix + 3, x4);
        u64 x5 = LD(u64, d, ix + 3);
        u64 x6 = (u64)((u64)x5 ^ (u64)x4);
        ST(u64, d, ix + 3, x6);
        u64 x7 = LD(u64, d, ix + 0);
        u64 x8 = (u64)((u64)x7 + (u64)x5);
        u64 x9 = (u64)((u64)x8 - (u64)x0);
        u64 x10 = (u64)((u64)x9 ^ (u64)x6);
        if ((int64_t)x0 < (int64_t)x10)
        ST(u64, d, ix + 1, x10);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6; (void)x7; (void)x8; (void)x9; (void)x10;
    }
    return 0;
}
int64_t fl_62(const void *, void *, intptr_t);
static int64_t ref_fl_62(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 3); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u32 x = LD(u32, a, i), s = LD(u32, d, k); u32 y = ((u32)(x & s)); ST(u32, d, i + 16, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t fl_63(const void *, void *, intptr_t);
static int64_t ref_fl_63(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u8 x = LD(u8, a, i), s = LD(u8, d, k); u8 y = ((u8)(x ^ s)); ST(u8, d, i + 40, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t dg_64(const void *, void *, intptr_t);
static int64_t ref_dg_64(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 16; cnt++; q = v / 16; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 1023, y = (int32_t)((uint32_t)w >> 16) & 255; acc ^= (u64)(int64_t)(x * 3 - y + last);
    }
    return (int64_t)acc;
}
int64_t sh_65(const void *, void *, intptr_t);
static int64_t ref_sh_65(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    int32_t b = LD(int32_t, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t x = LD(int32_t, a, i); int c = x >= b; if (c) o = b; if (c) at = i; b = c ? x : b;
    }
    ST(int32_t, d, 0, b); ST(int32_t, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t sk_66(const void *, void *, intptr_t);
static int64_t ref_sk_66(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) double m[4]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 3), j = (intptr_t)((x >> 32) & 3);
        double vk = m[k];
        double s = vk + (double)j;
        m[j + 0] = s; double m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)(int64_t)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t fl_67(const void *, void *, intptr_t);
static int64_t ref_fl_67(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 3); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u16 x = LD(u16, a, i), s = LD(u16, d, k); u16 y = ((u16)(x & s)); ST(u16, d, i + 40, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t wd_68(const void *, void *, intptr_t);
static int64_t ref_wd_68(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v2;
    u128 v6 = (u128)v2;
    u128 v7 = (u128)v3;
    u128 v8 = v7 << 64;
    u128 v9 = v8 + v5;
    u128 v10 = v6 << 127;
    u128 v11 = v8 + v5;
    u128 v12 = v10 >> 63;
    ST(u128, d, 0, v10);
    ST(u128, d, 1, v11);
    ST(u128, d, 2, v12);
    u64 v13 = v1 ^ v2;
    u64 v14 = v13 ^ v3;
    u64 v15 = v14 ^ v4;
    return (int64_t)v15;
}
int64_t cy_69(const void *, void *, intptr_t);
static int64_t ref_cy_69(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        u8 x0 = LD(u8, d, ix + 1);
        u8 x1 = LD(u8, d, ix + 1);
        u8 x2 = LD(u8, a, ix + 0);
        u8 x3 = (u8)((u64)x2 - (u64)x0);
        u8 x4 = (u8)((u64)x3 + (u64)x2);
        ST(u8, d, ix + 1, x4);
        u8 x5 = (u8)((u64)x4 - (u64)x0);
        u8 x6 = (u8)((u64)x5 - (u64)x5);
        ST(u8, d, ix + 1, x6);
        u8 x7 = LD(u8, d, ix + 0);
        u8 x8 = (u8)((u64)x7 * (u64)x1);
        u8 x9 = (u8)((u64)x8 * (u64)x5);
        u8 x10 = (u8)((u64)x9 - (u64)x6);
        ST(u8, d, ix + 1, x10);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6; (void)x7; (void)x8; (void)x9; (void)x10;
    }
    return 0;
}
int64_t wd_70(const void *, void *, intptr_t);
static int64_t ref_wd_70(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)(s128)(int64_t)v2;
    u128 v6 = v5 << 64;
    u128 v7 = (u128)v2;
    u128 v8 = (u128)v3;
    u128 v9 = v8 << 64;
    u128 v10 = (u128)v3;
    u128 v11 = v10 << 64;
    u128 v12 = (u128)v2;
    u128 v13 = v11 ^ v12;
    u128 v14 = v10 + v6;
    u128 v15 = v14 << 1;
    u128 v16 = (u128)v1;
    u128 v17 = v16 << 64;
    u128 v18 = (u128)v2;
    u128 v19 = v17 + v18;
    int v20 = (s128)v16 < (s128)((u128)0x0ull << 64 | 0xe8d4a51000ull);
    u128 v21 = v20 ? v19 : v16;
    u128 v22 = (u128)((s128)v19 / (s128)3ll);
    int v23 = (u128)v19 == (u128)v21;
    u64 v24 = (u64)v23;
    u128 v25 = v22 % (u128)4611686018427387904ull;
    u64 v26 = (u64)v25;
    u128 v27 = (u128)v26;
    u128 v28 = v25 ^ v25;
    u128 v29 = (u128)v26;
    u128 v30 = v29 << 64;
    u128 v31 = (u128)v1;
    u128 v32 = v30 ^ v31;
    u128 v33 = v29 << 64;
    u128 v34 = v30 ^ v27;
    u128 v35 = v31 / (u128)9223372036854775783ull;
    ST(u128, d, 0, v33);
    ST(u128, d, 1, v34);
    ST(u128, d, 2, v35);
    u64 v36 = v1 ^ v2;
    u64 v37 = v36 ^ v3;
    u64 v38 = v37 ^ v4;
    u64 v39 = v38 ^ v24;
    u64 v40 = v39 ^ v26;
    return (int64_t)v40;
}
int64_t dg_71(const void *, void *, intptr_t);
static int64_t ref_dg_71(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 3; cnt++; q = v / 3; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 1023, y = (int32_t)((uint32_t)w >> 16) & 255; acc ^= (u64)(int64_t)(x * 3 - y + last);
    }
    return (int64_t)acc;
}
int64_t cy_72(const void *, void *, intptr_t);
static int64_t ref_cy_72(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * -1 + 40; w += (u32)n;
        u32 x0 = LD(u32, d, ix + 6);
        u32 x1 = LD(u32, a, ix + 0);
        u32 x2 = (u32)((u64)x1 + (u64)x0);
        u32 x3 = (u32)((u64)x2 ^ (u64)x0);
        ST(u32, d, ix + 3, x3);
        u32 x4 = (u32)((u64)x3 + (u64)x3);
        ST(u32, d, ix + 4, x4);
        u32 x5 = (u32)((u64)x4 ^ (u64)x0);
        ST(u32, d, ix + 6, x5);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5;
    }
    return (int64_t)w;
}
int64_t wd_73(const void *, void *, intptr_t);
static int64_t ref_wd_73(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v2;
    u128 v6 = v5 << 64;
    u128 v7 = (u128)v2;
    u128 v8 = v7 << 64;
    u128 v9 = (u128)v2;
    u128 v10 = v9 << 64;
    u128 v11 = v7 + v8;
    u64 v12 = (u64)v11;
    u128 v13 = (u128)v12;
    int v14 = (s128)v9 >= (s128)v13;
    u64 v15 = (u64)v14;
    u128 v16 = v9 % (u128)6499ull;
    u128 v17 = v13 >> 64;
    u128 v18 = v11 >> 100;
    u128 v19 = v16 ^ v10;
    u128 v20 = v16 | v19;
    u128 v21 = (u128)v2;
    u128 v22 = v21 << 64;
    u128 v23 = (u128)v15;
    u128 v24 = v22 | v23;
    u128 v25 = v22 | v20;
    int v26 = (u128)v23 == (u128)v16;
    u128 v27 = v26 ? v17 : v23;
    u128 v28 = v23 | ((u128)0x5ull << 64 | 0x9ull);
    u128 v29 = v28 >> 64;
    u64 v30 = (u64)v28;
    u128 v31 = (u128)v30;
    ST(u128, d, 0, v28);
    ST(u128, d, 1, v29);
    ST(u128, d, 2, v31);
    u64 v32 = v1 ^ v2;
    u64 v33 = v32 ^ v3;
    u64 v34 = v33 ^ v4;
    u64 v35 = v34 ^ v12;
    u64 v36 = v35 ^ v15;
    u64 v37 = v36 ^ v30;
    return (int64_t)v37;
}
int64_t dg_74(const void *, void *, intptr_t);
static int64_t ref_dg_74(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 60; cnt++; q = v / 60; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 1023, y = (int32_t)((uint32_t)w >> 16) & 255; acc ^= (u64)(int64_t)(x * 3 - y + last);
    }
    return (int64_t)acc;
}
int64_t fl_75(const void *, void *, intptr_t);
static int64_t ref_fl_75(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { float x = LD(float, a, i), s = LD(float, d, k); float y = CN((float)(x + s)); ST(float, d, i + 7, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t sh_76(const void *, void *, intptr_t);
static int64_t ref_sh_76(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    int64_t b = LD(int64_t, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t x = LD(int64_t, a, i); int c = x < b;  if (c) at = i; b = c ? x : b;
    }
    ST(int64_t, d, 0, b); ST(int64_t, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t wd_77(const void *, void *, intptr_t);
static int64_t ref_wd_77(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v3;
    u128 v6 = v5 << 64;
    u128 v7 = (u128)v2;
    u128 v8 = v7 << 64;
    u128 v9 = (u128)v1;
    u128 v10 = v7 / (u128)9223372036854775783ull;
    u128 v11 = v8 << 64;
    u128 v12 = v10 - v6;
    u128 v13 = v9 | v6;
    ST(u128, d, 0, v11);
    ST(u128, d, 1, v12);
    ST(u128, d, 2, v13);
    u64 v14 = v1 ^ v2;
    u64 v15 = v14 ^ v3;
    u64 v16 = v15 ^ v4;
    return (int64_t)v16;
}
int64_t cy_78(const void *, void *, intptr_t);
static int64_t ref_cy_78(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 3 + 8; w += (u32)n;
        u32 x0 = LD(u32, d, ix + 1);
        u32 x1 = LD(u32, d, ix + 0);
        u32 x2 = LD(u32, d, ix + 1);
        u32 x3 = LD(u32, a, ix + 0);
        u32 x4 = (u32)((u64)x3 * (u64)x3);
        ST(u32, d, ix + 4, x4);
        u32 x5 = (u32)((u64)x4 * (u64)x3);
        u32 x6 = (u32)((u64)x5 + (u64)x2);
        if ((int32_t)x0 < (int32_t)x6)
        ST(u32, d, ix + 4, x6);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6;
    }
    return 0;
}
int64_t sk_79(const void *, void *, intptr_t);
static int64_t ref_sk_79(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) u32 m[16]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 15), j = (intptr_t)((x >> 32) & 15);
        u32 vk = m[k];
        u32 s = (u32)(vk + (u32)x);
        m[j + 0] = s; u32 m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t fl_80(const void *, void *, intptr_t);
static int64_t ref_fl_80(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 3); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u64 x = LD(u64, a, i), s = LD(u64, d, k); u64 y = ((u64)(x ^ s)); ST(u64, d, i + 40, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t wd_81(const void *, void *, intptr_t);
static int64_t ref_wd_81(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v2;
    u128 v6 = (u128)v4;
    u128 v7 = v6 << 64;
    u128 v8 = (u128)v1;
    int v9 = (u128)v8 == (u128)v5;
    u64 v10 = (u64)v9;
    u128 v11 = (u128)((s128)v8 >> 1);
    int v12 = (u128)v5 == (u128)v6;
    u64 v13 = (u64)v12;
    u128 v14 = (u128)((s128)v7 % (s128)641ll);
    u128 v15 = v7 | ((u128)0xffffffffffffffffull << 64 | 0xffffffffffffffffull);
    u128 v16 = v15 - v8;
    u128 v17 = v11 + v7;
    u128 v18 = v15 / (u128)9223372036854775783ull;
    ST(u128, d, 0, v16);
    ST(u128, d, 1, v17);
    ST(u128, d, 2, v18);
    u64 v19 = v1 ^ v2;
    u64 v20 = v19 ^ v3;
    u64 v21 = v20 ^ v4;
    u64 v22 = v21 ^ v10;
    u64 v23 = v22 ^ v13;
    return (int64_t)v23;
}
int64_t cy_82(const void *, void *, intptr_t);
static int64_t ref_cy_82(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 2 + 8; w += (u32)n;
        u64 x0 = LD(u64, d, ix + 2);
        u64 x1 = LD(u64, d, ix + 0);
        u64 x2 = (u64)((u64)x1 * (u64)x1);
        u64 x3 = (u64)((u64)x2 * (u64)x2);
        u64 x4 = (u64)((u64)x3 * (u64)x2);
        ST(u64, d, ix + 3, x4);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4;
    }
    return 0;
}
int64_t cy_83(const void *, void *, intptr_t);
static int64_t ref_cy_83(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 2 + 8; w += (u32)n;
        u64 x0 = LD(u64, d, ix + 6);
        u64 x1 = LD(u64, d, ix + 5);
        u64 x2 = LD(u64, d, ix + 5);
        u64 x3 = LD(u64, a, ix + 0);
        u64 x4 = (u64)((u64)x3 - (u64)x2);
        u64 x5 = (u64)((u64)x4 + (u64)x1);
        u64 x6 = (u64)((u64)x5 - (u64)x3);
        ST(u64, d, ix + 7, x6);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6;
    }
    return 0;
}
int64_t fl_84(const void *, void *, intptr_t);
static int64_t ref_fl_84(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u64 x = LD(u64, a, i), s = LD(u64, d, k); u64 y = ((u64)(x * s)); ST(u64, d, i + 1, y);
        acc += (u64)y;
    }
    return (int64_t)acc;
}
int64_t wd_85(const void *, void *, intptr_t);
static int64_t ref_wd_85(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)v2;
    u128 v6 = (u128)v1;
    u128 v7 = (u128)(s128)(int64_t)v4;
    u128 v8 = v7 << 64;
    u128 v9 = (u128)((s128)v7 / (s128)7ll);
    u128 v10 = v9 >> 64;
    u64 v11 = (u64)v10;
    u128 v12 = (u128)v11;
    u128 v13 = v7 * v9;
    int v14 = (u128)v12 <= (u128)((u128)0x5ull << 64 | 0x9ull);
    u64 v15 = (u64)v14;
    u128 v16 = v12 * v8;
    u128 v17 = (u128)v4;
    u128 v18 = v17 << 64;
    u128 v19 = (u128)v2;
    u128 v20 = v18 | v19;
    int v21 = (u128)v19 == (u128)((u128)0x1ull << 64 | 0x0ull);
    u128 v22 = v21 ? v17 : v19;
    u128 v23 = v18 | v9;
    ST(u128, d, 0, v20);
    ST(u128, d, 1, v22);
    ST(u128, d, 2, v23);
    u64 v24 = v1 ^ v2;
    u64 v25 = v24 ^ v3;
    u64 v26 = v25 ^ v4;
    u64 v27 = v26 ^ v11;
    u64 v28 = v27 ^ v15;
    return (int64_t)v28;
}
int64_t fl_86(const void *, void *, intptr_t);
static int64_t ref_fl_86(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { float x = LD(float, a, i), s = LD(float, d, k); float y = CN((float)(x * s)); ST(float, d, i + 0, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t dg_87(const void *, void *, intptr_t);
static int64_t ref_dg_87(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 2; cnt++; q = v / 2; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 65535, y = (int32_t)((uint32_t)w >> 16) & 7; acc ^= (u64)(int64_t)(x * 1000 - y + last);
    }
    return (int64_t)acc;
}
int64_t sh_88(const void *, void *, intptr_t);
static int64_t ref_sh_88(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float b = LD(float, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        float x = LD(float, a, i); int c = x < b; if (c) o = b; if (c) at = i; b = c ? b : x;
    }
    ST(float, d, 0, b); ST(float, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t wd_89(const void *, void *, intptr_t);
static int64_t ref_wd_89(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u128 v5 = (u128)(s128)(int64_t)v3;
    u128 v6 = (u128)v2;
    u128 v7 = (u128)v4;
    u128 v8 = v5 / (u128)1ull;
    u128 v9 = (u128)v3;
    u128 v10 = v9 << 64;
    u128 v11 = (u128)v3;
    u128 v12 = v10 + v11;
    u128 v13 = v11 >> 64;
    u64 v14 = (u64)v13;
    u128 v15 = (u128)v14;
    u128 v16 = v15 >> 64;
    u64 v17 = (u64)v16;
    u128 v18 = (u128)v17;
    u128 v19 = v12 - ((u128)0x0ull << 64 | 0xe8d4a51000ull);
    u128 v20 = v15 | ((u128)0x524db8be1840c04dull << 64 | 0x0ull);
    int v21 = (u128)v16 > (u128)v5;
    u64 v22 = (u64)v21;
    u128 v23 = (u128)v2;
    u128 v24 = v23 << 64;
    u128 v25 = (u128)v4;
    u128 v26 = v24 + v25;
    u128 v27 = (u128)((s128)v23 % (s128)7ll);
    u128 v28 = v23 * v11;
    int v29 = (s128)v27 > (s128)v25;
    u64 v30 = (u64)v29;
    u128 v31 = v27 >> 64;
    u64 v32 = (u64)v31;
    u128 v33 = (u128)v32;
    u128 v34 = v27 ^ v19;
    u128 v35 = v27 | v25;
    ST(u128, d, 0, v33);
    ST(u128, d, 1, v34);
    ST(u128, d, 2, v35);
    u64 v36 = v1 ^ v2;
    u64 v37 = v36 ^ v3;
    u64 v38 = v37 ^ v4;
    u64 v39 = v38 ^ v14;
    u64 v40 = v39 ^ v17;
    u64 v41 = v40 ^ v22;
    u64 v42 = v41 ^ v30;
    u64 v43 = v42 ^ v32;
    return (int64_t)v43;
}
int64_t sk_90(const void *, void *, intptr_t);
static int64_t ref_sk_90(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    _Alignas(16) double m[4]; memset(m, 0, sizeof m); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i); intptr_t k = (intptr_t)(x & 3), j = (intptr_t)((x >> 32) & 3);
        double vk = m[k];
        double s = vk + (double)j;
        m[j + 0] = s; double m0 = m[0];
        acc = ((acc << 5 | acc >> 59) + (u64)(int64_t)m0) ^ (u64)n;
    }
    memcpy(d, m, sizeof m); return (int64_t)acc;
}
int64_t cy_91(const void *, void *, intptr_t);
static int64_t ref_cy_91(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 2 + 8; w += (u32)n;
        u64 x0 = LD(u64, d, ix + 3);
        u64 x1 = LD(u64, d, ix + 2);
        u64 x2 = LD(u64, d, ix + 1);
        u64 x3 = (u64)((u64)x2 + (u64)x1);
        u64 x4 = (u64)((u64)x3 ^ (u64)x1);
        u64 x5 = (u64)((u64)x4 - (u64)x0);
        ST(u64, d, ix + 3, x5);
        u64 x6 = (u64)((u64)x5 + (u64)x0);
        ST(u64, d, ix + 2, x6);
        u64 x7 = LD(u64, d, ix + 1);
 (void)x0; (void)x1; (void)x2; (void)x3; (void)x4; (void)x5; (void)x6; (void)x7;
    }
    return 0;
}
int64_t sh_92(const void *, void *, intptr_t);
static int64_t ref_sh_92(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float b = LD(float, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        float x = LD(float, a, i); int c = x >= b;  if (c) at = i; b = c ? b : x;
    }
    ST(float, d, 0, b); ST(float, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t cy_93(const void *, void *, intptr_t);
static int64_t ref_cy_93(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        u32 x0 = LD(u32, d, ix + 5);
        u32 x1 = (u32)((u64)x0 + (u64)x0);
        u32 x2 = (u32)((u64)x1 + (u64)x1);
        ST(u32, d, ix + 7, x2);
 (void)x0; (void)x1; (void)x2;
    }
    return (int64_t)w;
}
int64_t cy_94(const void *, void *, intptr_t);
static int64_t ref_cy_94(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 1 + 8; w += (u32)n;
        float x0 = LD(float, d, ix + 0);
        float x1 = LD(float, d, ix + 1);
        float x2 = CN((float)(x1 + x1));
        if (x0 < x2)
        ST(float, d, ix + 0, x2);
 (void)x0; (void)x1; (void)x2;
    }
    return 0;
}
int64_t fl_95(const void *, void *, intptr_t);
static int64_t ref_fl_95(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t k = (intptr_t)(LD(u64, a, 0) & 0); u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) { u64 x = LD(u64, a, i), s = LD(u64, d, k); u64 y = ((u64)(x + s)); ST(u64, d, i + 0, y);
        acc += 1;
    }
    return (int64_t)acc;
}
int64_t dg_96(const void *, void *, intptr_t);
static int64_t ref_dg_96(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 60; cnt++; q = v / 60; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 1023, y = (int32_t)((uint32_t)w >> 16) & 4095; acc ^= (u64)(int64_t)(x * 3 - y + last);
    }
    return (int64_t)acc;
}
int64_t dg_97(const void *, void *, intptr_t);
static int64_t ref_dg_97(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 v0 = LD(u64, a, i), v = v0, q; int32_t cnt = 0, last; do { last = cnt; acc = acc * 31 + v % 60; cnt++; q = v / 60; v = q; } while (q);
        int32_t w = (int32_t)v0, x = w & 1023, y = (int32_t)((uint32_t)w >> 16) & 255; acc ^= (u64)(int64_t)(x * 3 - y + last);
    }
    return (int64_t)acc;
}
int64_t sh_98(const void *, void *, intptr_t);
static int64_t ref_sh_98(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    int32_t b = LD(int32_t, a, 0), o = b; intptr_t at = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t x = LD(int32_t, a, i); int c = x <= b; if (c) o = b; if (c) at = i; b = c ? b : x;
    }
    ST(int32_t, d, 0, b); ST(int32_t, d, 1, o); ST(int64_t, d, 4, at); return (int64_t)at;
}
int64_t cy_99(const void *, void *, intptr_t);
static int64_t ref_cy_99(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 w = 0;
    for (intptr_t i = 0; i < n; i++) {
        intptr_t ix = i * 3 + 8; w += (u32)n;
        double x0 = LD(double, d, ix + 2);
        double x1 = LD(double, a, ix + 0);
        double x2 = CN((double)(x1 - x1));
        double x3 = CN((double)(x2 + x0));
        ST(double, d, ix + 4, x3);
 (void)x0; (void)x1; (void)x2; (void)x3;
    }
    return 0;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"fl_0", fl_0, ref_fl_0},
    {"cy_1", cy_1, ref_cy_1},
    {"cy_2", cy_2, ref_cy_2},
    {"sk_3", sk_3, ref_sk_3},
    {"sk_4", sk_4, ref_sk_4},
    {"sk_5", sk_5, ref_sk_5},
    {"wd_6", wd_6, ref_wd_6},
    {"sk_7", sk_7, ref_sk_7},
    {"cy_8", cy_8, ref_cy_8},
    {"sh_9", sh_9, ref_sh_9},
    {"fl_10", fl_10, ref_fl_10},
    {"cy_11", cy_11, ref_cy_11},
    {"fl_12", fl_12, ref_fl_12},
    {"cy_13", cy_13, ref_cy_13},
    {"cy_14", cy_14, ref_cy_14},
    {"fl_15", fl_15, ref_fl_15},
    {"wd_16", wd_16, ref_wd_16},
    {"dg_17", dg_17, ref_dg_17},
    {"fl_18", fl_18, ref_fl_18},
    {"sk_19", sk_19, ref_sk_19},
    {"wd_20", wd_20, ref_wd_20},
    {"fl_21", fl_21, ref_fl_21},
    {"wd_22", wd_22, ref_wd_22},
    {"dg_23", dg_23, ref_dg_23},
    {"wd_24", wd_24, ref_wd_24},
    {"fl_25", fl_25, ref_fl_25},
    {"wd_26", wd_26, ref_wd_26},
    {"wd_27", wd_27, ref_wd_27},
    {"sk_28", sk_28, ref_sk_28},
    {"dg_29", dg_29, ref_dg_29},
    {"fl_30", fl_30, ref_fl_30},
    {"fl_31", fl_31, ref_fl_31},
    {"dg_32", dg_32, ref_dg_32},
    {"fl_33", fl_33, ref_fl_33},
    {"sh_34", sh_34, ref_sh_34},
    {"sk_35", sk_35, ref_sk_35},
    {"wd_36", wd_36, ref_wd_36},
    {"cy_37", cy_37, ref_cy_37},
    {"cy_38", cy_38, ref_cy_38},
    {"sh_39", sh_39, ref_sh_39},
    {"sh_40", sh_40, ref_sh_40},
    {"fl_41", fl_41, ref_fl_41},
    {"sk_42", sk_42, ref_sk_42},
    {"cy_43", cy_43, ref_cy_43},
    {"sh_44", sh_44, ref_sh_44},
    {"sk_45", sk_45, ref_sk_45},
    {"cy_46", cy_46, ref_cy_46},
    {"wd_47", wd_47, ref_wd_47},
    {"cy_48", cy_48, ref_cy_48},
    {"dg_49", dg_49, ref_dg_49},
    {"sk_50", sk_50, ref_sk_50},
    {"sk_51", sk_51, ref_sk_51},
    {"wd_52", wd_52, ref_wd_52},
    {"fl_53", fl_53, ref_fl_53},
    {"sh_54", sh_54, ref_sh_54},
    {"fl_55", fl_55, ref_fl_55},
    {"sk_56", sk_56, ref_sk_56},
    {"dg_57", dg_57, ref_dg_57},
    {"dg_58", dg_58, ref_dg_58},
    {"cy_59", cy_59, ref_cy_59},
    {"cy_60", cy_60, ref_cy_60},
    {"cy_61", cy_61, ref_cy_61},
    {"fl_62", fl_62, ref_fl_62},
    {"fl_63", fl_63, ref_fl_63},
    {"dg_64", dg_64, ref_dg_64},
    {"sh_65", sh_65, ref_sh_65},
    {"sk_66", sk_66, ref_sk_66},
    {"fl_67", fl_67, ref_fl_67},
    {"wd_68", wd_68, ref_wd_68},
    {"cy_69", cy_69, ref_cy_69},
    {"wd_70", wd_70, ref_wd_70},
    {"dg_71", dg_71, ref_dg_71},
    {"cy_72", cy_72, ref_cy_72},
    {"wd_73", wd_73, ref_wd_73},
    {"dg_74", dg_74, ref_dg_74},
    {"fl_75", fl_75, ref_fl_75},
    {"sh_76", sh_76, ref_sh_76},
    {"wd_77", wd_77, ref_wd_77},
    {"cy_78", cy_78, ref_cy_78},
    {"sk_79", sk_79, ref_sk_79},
    {"fl_80", fl_80, ref_fl_80},
    {"wd_81", wd_81, ref_wd_81},
    {"cy_82", cy_82, ref_cy_82},
    {"cy_83", cy_83, ref_cy_83},
    {"fl_84", fl_84, ref_fl_84},
    {"wd_85", wd_85, ref_wd_85},
    {"fl_86", fl_86, ref_fl_86},
    {"dg_87", dg_87, ref_dg_87},
    {"sh_88", sh_88, ref_sh_88},
    {"wd_89", wd_89, ref_wd_89},
    {"sk_90", sk_90, ref_sk_90},
    {"cy_91", cy_91, ref_cy_91},
    {"sh_92", sh_92, ref_sh_92},
    {"cy_93", cy_93, ref_cy_93},
    {"cy_94", cy_94, ref_cy_94},
    {"fl_95", fl_95, ref_fl_95},
    {"dg_96", dg_96, ref_dg_96},
    {"dg_97", dg_97, ref_dg_97},
    {"sh_98", sh_98, ref_sh_98},
    {"cy_99", cy_99, ref_cy_99},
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
    printf("wide_carry: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
