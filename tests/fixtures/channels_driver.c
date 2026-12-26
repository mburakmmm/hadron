/* Reference functions and checks of channels.hir (generated file). */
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
int64_t il_0(const void *, void *, intptr_t);
static int64_t ref_il_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u8 v1 = LD(u8, a, 3 * i + 0);
    u8 v2 = LD(u8, a, 3 * i + 2);
    u64 v3 = (u64)v1;
    u64 v4 = (u64)v2;
    u64 v5 = (u64)((u64)v3 ^ 63);
    u64 v6 = (u64)((u64)v3 ^ v4);
    u64 v7 = (u64)((u64)v4 ^ 31);
    ST(u64, d, 3 * i + 0, v3);
    ST(u64, d, 3 * i + 1, v4);
    ST(u64, d, 3 * i + 2, v5);
    }
    return 0;
}
int64_t il_1(const void *, void *, intptr_t);
static int64_t ref_il_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u64 v1 = LD(u64, a, 4 * i + 0);
    u64 v2 = LD(u64, a, 4 * i + 1);
    u64 v3 = LD(u64, a, 4 * i + 2);
    u64 v4 = (u64)((u64)v1 << 11);
    u64 v5 = (u64)((u64)v3 * v4);
    u64 v6 = (u64)((u64)v5 - v5);
    ST(u64, d, 3 * i + 0, v5);
    ST(u64, d, 3 * i + 1, v2);
    ST(u64, d, 3 * i + 2, v4);
    }
    return 0;
}
int64_t il_2(const void *, void *, intptr_t);
static int64_t ref_il_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    u32 v1 = LD(u32, d, 3 * i + 5);
    u32 v2 = LD(u32, d, 3 * i + 6);
    u32 v3 = LD(u32, d, 3 * i + 7);
    u32 v4 = (u32)((u64)v3 ^ 31);
    u32 v5 = (u32)((u64)v4 | 31);
    u32 v6 = (u32)((u64)v4 - 63);
    ST(u32, d, 4 * i + 0, v3);
    ST(u32, d, 4 * i + 1, v6);
    ST(u32, d, 4 * i + 2, v1);
    ST(u32, d, 4 * i + 3, v3);
    }
    return 0;
}
int64_t il_3(const void *, void *, intptr_t);
static int64_t ref_il_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    float v1 = LD(float, a, 1 * i + 5);
    double v2 = CN((double)v1);
    double v3 = CN((double)(v2 - v2));
    double v4 = CN((double)(v2 * (double)-2.0));
    double v5 = CN((double)(v2 + v4));
    double v6 = CN((double)(v2 * (double)1.5));
    double v7 = CN((double)(v5 * v6));
    double v8 = CN((double)(v7 + v7));
    ST(double, d, 2 * i + 0, v6);
    ST(double, d, 2 * i + 1, v5);
    }
    return 0;
}
int64_t il_4(const void *, void *, intptr_t);
static int64_t ref_il_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u8 v1 = LD(u8, d, 3 * i + 0);
    u8 v2 = LD(u8, d, 3 * i + 1);
    u8 v3 = LD(u8, d, 3 * i + 2);
    u8 v4 = (u8)((u64)v3 - v1);
    u8 v5 = (u8)((u64)v4 ^ v2);
    u8 v6 = (u8)((u64)v5 ^ 31);
    u8 v7 = (u8)((u64)v1 | 3);
    u8 v8 = (u8)((u64)v3 ^ 63);
    u8 v9 = (u8)((u64)v6 + v8);
    u8 v10 = (u8)((u8)v1 >> 5);
    u8 v11 = (u8)((u64)v5 * v6);
    u8 v12 = (u8)((u64)v6 | v2);
    u8 v13 = (u8)((u64)v8 * v3);
    ST(u8, d, 3 * i + 7, v9);
    ST(u8, d, 3 * i + 8, v9);
    ST(u8, d, 3 * i + 9, v10);
    }
    return 0;
}
int64_t il_5(const void *, void *, intptr_t);
static int64_t ref_il_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u16 v1 = LD(u16, a, 4 * i + 5);
    u16 v2 = LD(u16, a, 4 * i + 6);
    u16 v3 = LD(u16, a, 4 * i + 7);
    u16 v4 = LD(u16, a, 4 * i + 8);
    ST(u16, d, 1 * i + 0, v2);
    }
    return 0;
}
int64_t il_6(const void *, void *, intptr_t);
static int64_t ref_il_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    float v1 = LD(float, a, 1 * i + 1);
    double v2 = CN((double)v1);
    double v3 = CN((double)(v2 - (double)-2.0));
    ST(double, d, 3 * i + 1, v2);
    ST(double, d, 3 * i + 2, v3);
    ST(double, d, 3 * i + 3, v3);
    }
    return 0;
}
int64_t il_7(const void *, void *, intptr_t);
static int64_t ref_il_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, a, 3 * i + 0);
    double v2 = LD(double, a, 3 * i + 1);
    double v3 = LD(double, a, 3 * i + 2);
    double v4 = CN((double)(v2 + (double)0.25));
    ST(double, d, 2 * i + 1, v1);
    ST(double, d, 2 * i + 2, v1);
    }
    return 0;
}
int64_t il_8(const void *, void *, intptr_t);
static int64_t ref_il_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, d, 2 * i + 0);
    double v2 = CN((double)(v1 - v1));
    ST(double, d, 2 * i + 0, v2);
    ST(double, d, 2 * i + 1, v1);
    }
    return 0;
}
int64_t il_9(const void *, void *, intptr_t);
static int64_t ref_il_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    float v1 = LD(float, a, 4 * i + 0);
    float v2 = LD(float, a, 4 * i + 1);
    float v3 = LD(float, a, 4 * i + 2);
    float v4 = LD(float, a, 4 * i + 3);
    float v5 = CN((float)(v3 - v4));
    float v6 = CN((float)(v4 - (float)1.5));
    float v7 = CN((float)(v6 + v4));
    float v8 = CN((float)(v6 * v3));
    float v9 = CN((float)(v3 - v5));
    float v10 = CN((float)(v7 + v3));
    float v11 = CN((float)(v1 * v3));
    float v12 = CN((float)(v8 + v11));
    float v13 = CN((float)(v6 + v8));
    float v14 = CN((float)(v7 * v6));
    ST(float, ((char *)d + 1536), 4 * i + 1, v14);
    ST(float, ((char *)d + 1536), 4 * i + 2, v10);
    ST(float, ((char *)d + 1536), 4 * i + 3, v10);
    ST(float, ((char *)d + 1536), 4 * i + 4, v14);
    }
    return 0;
}
int64_t il_10(const void *, void *, intptr_t);
static int64_t ref_il_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u16 v1 = LD(u16, d, 4 * i + 5);
    u16 v2 = LD(u16, d, 4 * i + 6);
    u16 v3 = LD(u16, d, 4 * i + 7);
    u16 v4 = LD(u16, d, 4 * i + 8);
    u64 v5 = (u64)(int64_t)(int16_t)v1;
    u64 v6 = (u64)(int64_t)(int16_t)v2;
    u64 v7 = (u64)v3;
    u64 v8 = (u64)v4;
    u64 v9 = (u64)((u64)v5 + v7);
    u64 v10 = (u64)((u64)v9 ^ v5);
    u64 v11 = (u64)((u64)v8 | v6);
    u64 v12 = (u64)((u64)v6 + v5);
    u64 v13 = (u64)((u64)v9 + 3);
    u64 v14 = (u64)((u64)v13 >> 63);
    u64 v15 = (u64)((u64)v9 << 13);
    u64 v16 = (u64)((u64)v9 ^ v14);
    u64 v17 = (u64)((u64)v13 - v10);
    u64 v18 = (u64)((u64)v11 >> 52);
    ST(u64, ((char *)d + 1536), 1 * i + 0, v18);
    }
    return 0;
}
int64_t il_11(const void *, void *, intptr_t);
static int64_t ref_il_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    double v1 = LD(double, a, 3 * i + 0 + m);
    double v2 = LD(double, a, 3 * i + 1 + m);
    double v3 = LD(double, a, 3 * i + 2 + m);
    double v4 = CN((double)(v2 - v1));
    double v5 = CN((double)(v2 * v1));
    double v6 = CN((double)(v5 - v2));
    double v7 = CN((double)(v5 * v4));
    double v8 = CN((double)(v6 * v2));
    double v9 = CN((double)(v4 * v6));
    double v10 = CN((double)(v7 * v7));
    double v11 = CN((double)(v2 + v8));
    double v12 = CN((double)(v11 - v5));
    double v13 = CN((double)(v11 - v3));
    ST(double, d, 3 * i + 0 + m, v10);
    ST(double, d, 3 * i + 1 + m, v10);
    ST(double, d, 3 * i + 2 + m, v13);
    }
    return 0;
}
int64_t il_12(const void *, void *, intptr_t);
static int64_t ref_il_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u32 v1 = LD(u32, a, 3 * i + 0);
    u32 v2 = LD(u32, a, 3 * i + 1);
    u32 v3 = LD(u32, a, 3 * i + 2);
    u64 v4 = (u64)v1;
    u64 v5 = (u64)v2;
    u64 v6 = (u64)v3;
    u64 v7 = (u64)((u64)v6 | v6);
    u64 v8 = (u64)((u64)v5 << 54);
    u64 v9 = (u64)((u64)v7 << 20);
    u64 v10 = (u64)((u64)v6 ^ v8);
    u64 v11 = (u64)((u64)v7 & v10);
    u64 v12 = (u64)((u64)v8 << 58);
    ST(u64, d, 3 * i + 3, v7);
    ST(u64, d, 3 * i + 1, v12);
    ST(u64, d, 3 * i + 2, v12);
    }
    return 0;
}
int64_t il_13(const void *, void *, intptr_t);
static int64_t ref_il_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    u32 v1 = LD(u32, a, 4 * i + 1);
    u32 v2 = LD(u32, a, 4 * i + 5);
    u32 v3 = LD(u32, a, 4 * i + 4);
    u32 v4 = LD(u32, a, 4 * i + 0);
    u32 v5 = LD(u32, a, 4 * i + 6);
    u32 v6 = LD(u32, a, 4 * i + 2);
    u32 v7 = LD(u32, a, 4 * i + 7);
    u32 v8 = LD(u32, a, 4 * i + 3);
    u32 v9 = (u32)((u64)v8 | v6);
    u32 v10 = (u32)((u64)v3 ^ 31);
    u32 v11 = (u32)((u64)v3 | 63);
    u32 v12 = (u32)((u64)v7 ^ v4);
    u32 v13 = (u32)((u32)v2 >> 26);
    u32 v14 = (u32)((u64)v8 * v6);
    u32 v15 = (u32)((u64)v7 - v3);
    u32 v16 = (u32)((u64)v1 + 63);
    u32 v17 = (u32)((u64)v13 * 3);
    u32 v18 = (u32)((u32)v2 << 30);
    ST(u32, d, 2 * i + 0, v18);
    }
    return 0;
}
int64_t il_14(const void *, void *, intptr_t);
static int64_t ref_il_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    u8 v1 = LD(u8, a, 3 * i + 0);
    u8 v2 = LD(u8, a, 3 * i + 1);
    u8 v3 = LD(u8, a, 3 * i + 2);
    u8 v4 = (u8)((u64)v1 & v2);
    u8 v5 = (u8)((u64)v4 & v1);
    u8 v6 = (u8)((u8)v3 << 2);
    u8 v7 = (u8)((u64)v1 | v1);
    u8 v8 = (u8)((u64)v5 - 63);
    u8 v9 = (u8)((u64)v1 & v8);
    u8 v10 = (u8)((u64)v1 * v9);
    u8 v11 = (u8)((u8)v5 << 3);
    u8 v12 = (u8)((u64)v3 & v5);
    u8 v13 = (u8)((u64)v2 - v7);
    ST(u8, ((char *)d + 1536), 3 * i + 1, v12);
    ST(u8, ((char *)d + 1536), 3 * i + 2, v11);
    ST(u8, ((char *)d + 1536), 3 * i + 3, v8);
    }
    return 0;
}
int64_t il_15(const void *, void *, intptr_t);
static int64_t ref_il_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u16 v1 = LD(u16, d, 4 * i + 1);
    u16 v2 = LD(u16, d, 4 * i + 3);
    u16 v3 = LD(u16, d, 4 * i + 0);
    u16 v4 = LD(u16, d, 4 * i + 2);
    u16 v5 = (u16)((u64)v3 | v3);
    u16 v6 = (u16)((u64)v1 & 31);
    u16 v7 = (u16)((u64)v3 ^ 31);
    ST(u16, ((char *)d + 1536), 4 * i + 1, v6);
    ST(u16, ((char *)d + 1536), 4 * i + 2, v3);
    ST(u16, ((char *)d + 1536), 4 * i + 3, v5);
    ST(u16, ((char *)d + 1536), 4 * i + 4, v4);
    }
    return 0;
}
int64_t il_16(const void *, void *, intptr_t);
static int64_t ref_il_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u64 v1 = LD(u64, a, 3 * i + 2 + m);
    u64 v2 = LD(u64, a, 3 * i + 0 + m);
    u64 v3 = LD(u64, a, 3 * i + 1 + m);
    u32 v4 = (u32)v1;
    u32 v5 = (u32)v2;
    u32 v6 = (u32)v3;
    ST(u32, ((char *)d + 1536), 3 * i + 2 + m, v4);
    ST(u32, ((char *)d + 1536), 3 * i + 1 + m, v4);
    ST(u32, ((char *)d + 1536), 3 * i + 3 + m, v6);
    }
    return 0;
}
int64_t il_17(const void *, void *, intptr_t);
static int64_t ref_il_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, d, 3 * i + 5);
    double v2 = LD(double, d, 3 * i + 6);
    double v3 = LD(double, d, 3 * i + 7);
    double v4 = LD(double, d, 3 * i + 8);
    double v5 = LD(double, d, 3 * i + 10);
    float v6 = CN((float)v1);
    float v7 = CN((float)v2);
    float v8 = CN((float)v3);
    float v9 = CN((float)v4);
    float v10 = CN((float)v5);
    float v11 = CN((float)(v9 * (float)0.25));
    float v12 = CN((float)(v10 * (float)-2.0));
    float v13 = CN((float)(v12 + v10));
    ST(float, d, 3 * i + 8, v12);
    ST(float, d, 3 * i + 7, v8);
    ST(float, d, 3 * i + 9, v10);
    }
    return 0;
}
int64_t il_18(const void *, void *, intptr_t);
static int64_t ref_il_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    u32 v1 = LD(u32, d, 4 * i + 5);
    u32 v2 = LD(u32, d, 4 * i + 6);
    u32 v3 = LD(u32, d, 4 * i + 7);
    u32 v4 = LD(u32, d, 4 * i + 8);
    ST(u32, ((char *)d + 1536), 3 * i + 7, v3);
    ST(u32, ((char *)d + 1536), 3 * i + 9, v1);
    ST(u32, ((char *)d + 1536), 3 * i + 8, v1);
    }
    return 0;
}
int64_t il_19(const void *, void *, intptr_t);
static int64_t ref_il_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u16 v1 = LD(u16, a, 3 * i + 1);
    u16 v2 = LD(u16, a, 3 * i + 2);
    u16 v3 = LD(u16, a, 3 * i + 3);
    u32 v4 = (u32)(int64_t)(int16_t)v1;
    u32 v5 = (u32)v2;
    u32 v6 = (u32)(int64_t)(int16_t)v3;
    u32 v7 = (u32)((u64)v5 * v6);
    u32 v8 = (u32)((u64)v6 ^ 63);
    u32 v9 = (u32)((u64)v7 - 3);
    u32 v10 = (u32)((u32)v9 >> 25);
    u32 v11 = (u32)((u64)v7 + v9);
    u32 v12 = (u32)((u64)v4 & v7);
    ST(u32, ((char *)d + 1536), 3 * i + 7, v12);
    ST(u32, ((char *)d + 1536), 3 * i + 8, v9);
    ST(u32, ((char *)d + 1536), 3 * i + 9, v8);
    }
    return 0;
}
int64_t il_20(const void *, void *, intptr_t);
static int64_t ref_il_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u64 v1 = LD(u64, d, 2 * i + 5);
    u64 v2 = LD(u64, d, 2 * i + 6);
    u64 v3 = LD(u64, d, 2 * i + 7);
    u64 v4 = (u64)((u64)v2 - v3);
    u64 v5 = (u64)((u64)v3 & 63);
    u64 v6 = (u64)((u64)v3 * 3);
    ST(u64, ((char *)d + 1536), 1 * i + 0, v4);
    }
    return 0;
}
int64_t il_21(const void *, void *, intptr_t);
static int64_t ref_il_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    float v1 = LD(float, a, 4 * i + 10 + m);
    float v2 = LD(float, a, 4 * i + 5 + m);
    float v3 = LD(float, a, 4 * i + 12 + m);
    float v4 = LD(float, a, 4 * i + 8 + m);
    float v5 = LD(float, a, 4 * i + 11 + m);
    float v6 = LD(float, a, 4 * i + 6 + m);
    float v7 = LD(float, a, 4 * i + 9 + m);
    float v8 = LD(float, a, 4 * i + 7 + m);
    float v9 = CN((float)(v2 * v3));
    float v10 = CN((float)(v4 * v2));
    float v11 = CN((float)(v10 + v3));
    ST(float, ((char *)d + 1536), 4 * i + 0 + m, v6);
    ST(float, ((char *)d + 1536), 4 * i + 1 + m, v8);
    ST(float, ((char *)d + 1536), 4 * i + 2 + m, v7);
    ST(float, ((char *)d + 1536), 4 * i + 3 + m, v7);
    }
    return 0;
}
int64_t il_22(const void *, void *, intptr_t);
static int64_t ref_il_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u16 v1 = LD(u16, a, 3 * i + 0);
    u16 v2 = LD(u16, a, 3 * i + 1);
    u16 v3 = LD(u16, a, 3 * i + 2);
    u16 v4 = LD(u16, a, 3 * i + 4);
    u16 v5 = LD(u16, a, 3 * i + 5);
    u64 v6 = (u64)(int64_t)(int16_t)v1;
    u64 v7 = (u64)v2;
    u64 v8 = (u64)v3;
    u64 v9 = (u64)v4;
    u64 v10 = (u64)(int64_t)(int16_t)v5;
    u64 v11 = (u64)((u64)v7 | v6);
    u64 v12 = (u64)((u64)v6 & v8);
    u64 v13 = (u64)((u64)v10 << 37);
    ST(u64, ((char *)d + 1536), 1 * i + 7, v9);
    }
    return 0;
}
int64_t il_23(const void *, void *, intptr_t);
static int64_t ref_il_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    float v1 = LD(float, d, 2 * i + 1);
    float v2 = LD(float, d, 2 * i + 0);
    float v3 = CN((float)(v1 * v2));
    float v4 = CN((float)(v3 - (float)0.25));
    float v5 = CN((float)(v2 * (float)1.5));
    ST(float, d, 2 * i + 0, v3);
    ST(float, d, 2 * i + 1, v3);
    }
    return 0;
}
int64_t il_24(const void *, void *, intptr_t);
static int64_t ref_il_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    double v1 = LD(double, a, 3 * i + 5);
    double v2 = LD(double, a, 3 * i + 6);
    double v3 = LD(double, a, 3 * i + 7);
    double v4 = LD(double, a, 3 * i + 8);
    double v5 = LD(double, a, 3 * i + 10);
    double v6 = CN((double)(v4 - v3));
    double v7 = CN((double)(v5 - (double)1.5));
    double v8 = CN((double)(v6 + v6));
    double v9 = CN((double)(v3 * v6));
    double v10 = CN((double)(v6 + v8));
    double v11 = CN((double)(v4 - v2));
    double v12 = CN((double)(v2 - v1));
    double v13 = CN((double)(v12 * v6));
    double v14 = CN((double)(v10 - v7));
    double v15 = CN((double)(v13 * v14));
    ST(double, d, 1 * i + 0, v14);
    }
    return 0;
}
int64_t il_25(const void *, void *, intptr_t);
static int64_t ref_il_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, a, 4 * i + 1);
    double v2 = LD(double, a, 4 * i + 2);
    double v3 = LD(double, a, 4 * i + 3);
    double v4 = LD(double, a, 4 * i + 4);
    double v5 = LD(double, a, 4 * i + 5);
    double v6 = LD(double, a, 4 * i + 7);
    double v7 = LD(double, a, 4 * i + 8);
    double v8 = CN((double)(v4 + v3));
    double v9 = CN((double)(v7 + (double)-2.0));
    double v10 = CN((double)(v2 - v3));
    double v11 = CN((double)(v9 + v5));
    double v12 = CN((double)(v2 - (double)-2.0));
    double v13 = CN((double)(v12 + v12));
    double v14 = CN((double)(v12 * v7));
    double v15 = CN((double)(v7 - v3));
    double v16 = CN((double)(v4 * v2));
    double v17 = CN((double)(v6 * v13));
    ST(double, d, 1 * i + 7, v17);
    }
    return 0;
}
int64_t il_26(const void *, void *, intptr_t);
static int64_t ref_il_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u64 v1 = LD(u64, d, 4 * i + 1);
    u64 v2 = LD(u64, d, 4 * i + 2);
    u64 v3 = LD(u64, d, 4 * i + 0);
    u64 v4 = LD(u64, d, 4 * i + 3);
    u64 v5 = (u64)((u64)v2 * v2);
    u64 v6 = (u64)((u64)v4 & v5);
    u64 v7 = (u64)((u64)v6 * v4);
    u64 v8 = (u64)((u64)v2 & v3);
    u64 v9 = (u64)((u64)v2 << 17);
    u64 v10 = (u64)((u64)v6 - v7);
    ST(u64, d, 4 * i + 1, v10);
    ST(u64, d, 4 * i + 3, v9);
    ST(u64, d, 4 * i + 2, v8);
    ST(u64, d, 4 * i + 0, v6);
    }
    return 0;
}
int64_t il_27(const void *, void *, intptr_t);
static int64_t ref_il_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u8 v1 = LD(u8, a, 1 * i + 0);
    u8 v2 = (u8)((u8)v1 >> 3);
    ST(u8, d, 3 * i + 3, v2);
    ST(u8, d, 3 * i + 1, v1);
    ST(u8, d, 3 * i + 2, v2);
    }
    return 0;
}
int64_t il_28(const void *, void *, intptr_t);
static int64_t ref_il_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    u16 v1 = LD(u16, a, 1 * i + 0);
    u8 v2 = (u8)v1;
    u8 v3 = (u8)((u64)v2 & 3);
    ST(u8, ((char *)d + 1536), 3 * i + 7, v2);
    ST(u8, ((char *)d + 1536), 3 * i + 8, v2);
    ST(u8, ((char *)d + 1536), 3 * i + 9, v2);
    }
    return 0;
}
int64_t il_29(const void *, void *, intptr_t);
static int64_t ref_il_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u32 v1 = LD(u32, d, 3 * i + 5);
    u32 v2 = LD(u32, d, 3 * i + 6);
    u32 v3 = LD(u32, d, 3 * i + 7);
    u32 v4 = (u32)((u64)v1 ^ 3);
    ST(u32, ((char *)d + 1536), 1 * i + 7, v2);
    }
    return 0;
}
int64_t il_30(const void *, void *, intptr_t);
static int64_t ref_il_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    float v1 = LD(float, a, 3 * i + 5);
    float v2 = LD(float, a, 3 * i + 6);
    ST(float, d, 2 * i + 1, v1);
    ST(float, d, 2 * i + 2, v2);
    }
    return 0;
}
int64_t il_31(const void *, void *, intptr_t);
static int64_t ref_il_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    float v1 = LD(float, d, 4 * i + 5);
    float v2 = LD(float, d, 4 * i + 6);
    float v3 = LD(float, d, 4 * i + 7);
    float v4 = LD(float, d, 4 * i + 8);
    float v5 = CN((float)(v1 * v4));
    float v6 = CN((float)(v2 - v5));
    float v7 = CN((float)(v5 * v3));
    float v8 = CN((float)(v5 * (float)-2.0));
    float v9 = CN((float)(v1 - v2));
    float v10 = CN((float)(v9 * v1));
    ST(float, d, 4 * i + 5, v8);
    ST(float, d, 4 * i + 6, v9);
    ST(float, d, 4 * i + 7, v6);
    ST(float, d, 4 * i + 8, v7);
    }
    return 0;
}
int64_t il_32(const void *, void *, intptr_t);
static int64_t ref_il_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    float v1 = LD(float, a, 3 * i + 0);
    float v2 = LD(float, a, 3 * i + 1);
    float v3 = LD(float, a, 3 * i + 2);
    float v4 = CN((float)(v2 * v2));
    ST(float, d, 3 * i + 0, v3);
    ST(float, d, 3 * i + 1, v4);
    ST(float, d, 3 * i + 2, v1);
    }
    return 0;
}
int64_t il_33(const void *, void *, intptr_t);
static int64_t ref_il_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, a, 1 * i + 0);
    float v2 = CN((float)v1);
    float v3 = CN((float)(v2 - v2));
    float v4 = CN((float)(v2 - v2));
    float v5 = CN((float)(v2 * (float)-2.0));
    ST(float, d, 3 * i + 8, v2);
    ST(float, d, 3 * i + 9, v4);
    ST(float, d, 3 * i + 7, v5);
    }
    return 0;
}
int64_t il_34(const void *, void *, intptr_t);
static int64_t ref_il_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u16 v1 = LD(u16, a, 3 * i + 2 + m);
    u16 v2 = LD(u16, a, 3 * i + 3 + m);
    u16 v3 = LD(u16, a, 3 * i + 4 + m);
    u16 v4 = LD(u16, a, 3 * i + 5 + m);
    u16 v5 = LD(u16, a, 3 * i + 0 + m);
    u16 v6 = LD(u16, a, 3 * i + 1 + m);
    u16 v7 = (u16)((u64)v2 & v4);
    u16 v8 = (u16)((u64)v2 * 63);
    u16 v9 = (u16)((u64)v7 + v8);
    ST(u16, ((char *)d + 1536), 4 * i + 7 + m, v5);
    ST(u16, ((char *)d + 1536), 4 * i + 8 + m, v7);
    ST(u16, ((char *)d + 1536), 4 * i + 9 + m, v8);
    ST(u16, ((char *)d + 1536), 4 * i + 10 + m, v8);
    }
    return 0;
}
int64_t il_35(const void *, void *, intptr_t);
static int64_t ref_il_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u64 v1 = LD(u64, a, 3 * i + 5);
    u64 v2 = LD(u64, a, 3 * i + 6);
    u64 v3 = LD(u64, a, 3 * i + 7);
    ST(u64, d, 4 * i + 9, v3);
    ST(u64, d, 4 * i + 8, v1);
    ST(u64, d, 4 * i + 7, v2);
    ST(u64, d, 4 * i + 10, v1);
    }
    return 0;
}
int64_t il_36(const void *, void *, intptr_t);
static int64_t ref_il_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u8 v1 = LD(u8, a, 3 * i + 0);
    u8 v2 = LD(u8, a, 3 * i + 1);
    u8 v3 = LD(u8, a, 3 * i + 2);
    ST(u8, ((char *)d + 1536), 3 * i + 0, v2);
    ST(u8, ((char *)d + 1536), 3 * i + 1, v1);
    ST(u8, ((char *)d + 1536), 3 * i + 2, v1);
    }
    return 0;
}
int64_t il_37(const void *, void *, intptr_t);
static int64_t ref_il_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u32 v1 = LD(u32, d, 4 * i + 1);
    u32 v2 = LD(u32, d, 4 * i + 2);
    u32 v3 = LD(u32, d, 4 * i + 3);
    u32 v4 = LD(u32, d, 4 * i + 4);
    u32 v5 = (u32)((u64)v2 + v3);
    ST(u32, d, 3 * i + 1, v1);
    ST(u32, d, 3 * i + 2, v3);
    ST(u32, d, 3 * i + 3, v4);
    }
    return 0;
}
int64_t il_38(const void *, void *, intptr_t);
static int64_t ref_il_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u32 v1 = LD(u32, d, 4 * i + 0);
    u32 v2 = LD(u32, d, 4 * i + 1);
    u32 v3 = LD(u32, d, 4 * i + 2);
    u32 v4 = LD(u32, d, 4 * i + 3);
    u32 v5 = LD(u32, d, 4 * i + 4);
    u32 v6 = LD(u32, d, 4 * i + 5);
    u32 v7 = LD(u32, d, 4 * i + 6);
    ST(u32, d, 1 * i + 0, v7);
    }
    return 0;
}
int64_t il_39(const void *, void *, intptr_t);
static int64_t ref_il_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    float v1 = LD(float, a, 3 * i + 1);
    float v2 = LD(float, a, 3 * i + 2);
    float v3 = LD(float, a, 3 * i + 3);
    double v4 = CN((double)v1);
    double v5 = CN((double)v2);
    double v6 = CN((double)v3);
    ST(double, ((char *)d + 1536), 3 * i + 0, v4);
    ST(double, ((char *)d + 1536), 3 * i + 2, v4);
    ST(double, ((char *)d + 1536), 3 * i + 1, v6);
    }
    return 0;
}
int64_t il_40(const void *, void *, intptr_t);
static int64_t ref_il_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    float v1 = LD(float, d, 2 * i + 0 + m);
    float v2 = LD(float, d, 2 * i + 1 + m);
    float v3 = CN((float)(v1 + v1));
    float v4 = CN((float)(v1 + (float)-2.0));
    float v5 = CN((float)(v1 * v1));
    ST(float, d, 2 * i + 0 + m, v2);
    ST(float, d, 2 * i + 1 + m, v3);
    }
    return 0;
}
int64_t il_41(const void *, void *, intptr_t);
static int64_t ref_il_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, a, 4 * i + 1);
    double v2 = LD(double, a, 4 * i + 3);
    double v3 = LD(double, a, 4 * i + 2);
    double v4 = CN((double)(v2 - v2));
    double v5 = CN((double)(v4 - v1));
    double v6 = CN((double)(v3 * (double)-2.0));
    ST(double, d, 4 * i + 0, v1);
    ST(double, d, 4 * i + 1, v3);
    ST(double, d, 4 * i + 2, v6);
    ST(double, d, 4 * i + 3, v3);
    }
    return 0;
}
int64_t il_42(const void *, void *, intptr_t);
static int64_t ref_il_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, a, 3 * i + 0);
    double v2 = LD(double, a, 3 * i + 2);
    double v3 = LD(double, a, 3 * i + 1);
    float v4 = CN((float)v1);
    float v5 = CN((float)v2);
    float v6 = CN((float)v3);
    float v7 = CN((float)(v5 * v6));
    float v8 = CN((float)(v6 - (float)1.5));
    float v9 = CN((float)(v6 + v8));
    float v10 = CN((float)(v5 - v6));
    float v11 = CN((float)(v6 - (float)-2.0));
    float v12 = CN((float)(v4 + (float)1.5));
    float v13 = CN((float)(v9 + v12));
    float v14 = CN((float)(v7 * v5));
    float v15 = CN((float)(v12 * v13));
    float v16 = CN((float)(v11 + v13));
    ST(float, d, 3 * i + 2, v12);
    ST(float, d, 3 * i + 3, v12);
    ST(float, d, 3 * i + 1, v12);
    }
    return 0;
}
int64_t il_43(const void *, void *, intptr_t);
static int64_t ref_il_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    double v1 = LD(double, a, 3 * i + 0);
    double v2 = LD(double, a, 3 * i + 1);
    double v3 = LD(double, a, 3 * i + 2);
    float v4 = CN((float)v1);
    float v5 = CN((float)v2);
    float v6 = CN((float)v3);
    ST(float, d, 1 * i + 0, v4);
    }
    return 0;
}
int64_t il_44(const void *, void *, intptr_t);
static int64_t ref_il_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, a, 1 * i + 5);
    float v2 = CN((float)v1);
    ST(float, d, 4 * i + 1, v2);
    ST(float, d, 4 * i + 2, v2);
    ST(float, d, 4 * i + 3, v2);
    ST(float, d, 4 * i + 4, v2);
    }
    return 0;
}
int64_t il_45(const void *, void *, intptr_t);
static int64_t ref_il_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    u16 v1 = LD(u16, a, 3 * i + 0);
    u16 v2 = LD(u16, a, 3 * i + 1);
    u16 v3 = LD(u16, a, 3 * i + 2);
    u32 v4 = (u32)(int64_t)(int16_t)v1;
    u32 v5 = (u32)v2;
    u32 v6 = (u32)(int64_t)(int16_t)v3;
    ST(u32, d, 1 * i + 7, v4);
    }
    return 0;
}
int64_t il_46(const void *, void *, intptr_t);
static int64_t ref_il_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u8 v1 = LD(u8, d, 4 * i + 0);
    u8 v2 = LD(u8, d, 4 * i + 1);
    u8 v3 = LD(u8, d, 4 * i + 2);
    u8 v4 = LD(u8, d, 4 * i + 3);
    ST(u8, d, 4 * i + 0, v4);
    ST(u8, d, 4 * i + 1, v3);
    ST(u8, d, 4 * i + 2, v3);
    ST(u8, d, 4 * i + 3, v4);
    }
    return 0;
}
int64_t il_47(const void *, void *, intptr_t);
static int64_t ref_il_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 3; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    u64 v1 = LD(u64, a, 1 * i + 0 + m);
    u64 v2 = (u64)((u64)v1 | 3);
    ST(u64, ((char *)d + 1536), 3 * i + 7 + m, v1);
    ST(u64, ((char *)d + 1536), 3 * i + 9 + m, v2);
    ST(u64, ((char *)d + 1536), 3 * i + 8 + m, v2);
    }
    return 0;
}
int64_t il_48(const void *, void *, intptr_t);
static int64_t ref_il_48(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 2; (void)m;
    for (intptr_t i = 2; i < dd - 1; i++) {
    u16 v1 = LD(u16, a, 2 * i + 1 + m);
    u16 v2 = LD(u16, a, 2 * i + 0 + m);
    u32 v3 = (u32)(int64_t)(int16_t)v1;
    u32 v4 = (u32)(int64_t)(int16_t)v2;
    u32 v5 = (u32)((u64)v3 * v4);
    u32 v6 = (u32)((u32)v3 >> 13);
    u32 v7 = (u32)((u64)v6 | 3);
    u32 v8 = (u32)((u64)v7 ^ v4);
    u32 v9 = (u32)((u32)v5 << 20);
    u32 v10 = (u32)((u32)v4 >> 22);
    u32 v11 = (u32)((u64)v6 & v10);
    u32 v12 = (u32)((u64)v9 ^ v3);
    u32 v13 = (u32)((u64)v8 ^ 63);
    u32 v14 = (u32)((u32)v10 >> 5);
    ST(u32, d, 4 * i + 0 + m, v14);
    ST(u32, d, 4 * i + 1 + m, v9);
    ST(u32, d, 4 * i + 2 + m, v11);
    ST(u32, d, 4 * i + 3 + m, v11);
    }
    return 0;
}
int64_t il_49(const void *, void *, intptr_t);
static int64_t ref_il_49(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t m = n & 3, dd = n / 1; (void)m;
    for (intptr_t i = 0; i < dd - 1; i++) {
    double v1 = LD(double, d, 3 * i + 2 + m);
    double v2 = LD(double, d, 3 * i + 1 + m);
    double v3 = LD(double, d, 3 * i + 0 + m);
    double v4 = CN((double)(v2 * v3));
    double v5 = CN((double)(v3 * v4));
    double v6 = CN((double)(v5 * (double)1.5));
    ST(double, d, 3 * i + 0 + m, v1);
    ST(double, d, 3 * i + 1 + m, v3);
    ST(double, d, 3 * i + 2 + m, v4);
    }
    return 0;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"il_0", il_0, ref_il_0},
    {"il_1", il_1, ref_il_1},
    {"il_2", il_2, ref_il_2},
    {"il_3", il_3, ref_il_3},
    {"il_4", il_4, ref_il_4},
    {"il_5", il_5, ref_il_5},
    {"il_6", il_6, ref_il_6},
    {"il_7", il_7, ref_il_7},
    {"il_8", il_8, ref_il_8},
    {"il_9", il_9, ref_il_9},
    {"il_10", il_10, ref_il_10},
    {"il_11", il_11, ref_il_11},
    {"il_12", il_12, ref_il_12},
    {"il_13", il_13, ref_il_13},
    {"il_14", il_14, ref_il_14},
    {"il_15", il_15, ref_il_15},
    {"il_16", il_16, ref_il_16},
    {"il_17", il_17, ref_il_17},
    {"il_18", il_18, ref_il_18},
    {"il_19", il_19, ref_il_19},
    {"il_20", il_20, ref_il_20},
    {"il_21", il_21, ref_il_21},
    {"il_22", il_22, ref_il_22},
    {"il_23", il_23, ref_il_23},
    {"il_24", il_24, ref_il_24},
    {"il_25", il_25, ref_il_25},
    {"il_26", il_26, ref_il_26},
    {"il_27", il_27, ref_il_27},
    {"il_28", il_28, ref_il_28},
    {"il_29", il_29, ref_il_29},
    {"il_30", il_30, ref_il_30},
    {"il_31", il_31, ref_il_31},
    {"il_32", il_32, ref_il_32},
    {"il_33", il_33, ref_il_33},
    {"il_34", il_34, ref_il_34},
    {"il_35", il_35, ref_il_35},
    {"il_36", il_36, ref_il_36},
    {"il_37", il_37, ref_il_37},
    {"il_38", il_38, ref_il_38},
    {"il_39", il_39, ref_il_39},
    {"il_40", il_40, ref_il_40},
    {"il_41", il_41, ref_il_41},
    {"il_42", il_42, ref_il_42},
    {"il_43", il_43, ref_il_43},
    {"il_44", il_44, ref_il_44},
    {"il_45", il_45, ref_il_45},
    {"il_46", il_46, ref_il_46},
    {"il_47", il_47, ref_il_47},
    {"il_48", il_48, ref_il_48},
    {"il_49", il_49, ref_il_49},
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
    printf("channels: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
