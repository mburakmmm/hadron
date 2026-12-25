/* Reference functions and checks of mask_tree.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
static inline float BF32(u32 v) { float r; memcpy(&r, &v, 4); return r; }
static inline double BF64(u64 v) { double r; memcpy(&r, &v, 8); return r; }
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
int64_t wt_0(const void *, void *, intptr_t);
static int64_t ref_wt_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 l0 = LD(u32, a, i + 0);
        int m0 = (int32_t)l0 >= (int32_t)(u32)97;
        int m1 = (int32_t)l0 == (int32_t)(u32)122;
        int m2 = m1 | m0;
        u32 v0 = m1 ? l0 : (u32)0;
        s = (u32)(s + v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_1(const void *, void *, intptr_t);
static int64_t ref_wt_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float s = 0; for (intptr_t i = 0; i < n; i++) {
        float l0 = LD(float, a, i + 0);
        int m0 = l0 != l0;
        int m1 = l0 == l0;
        int m2 = m0 & m0;
        int m3 = m1 & m2;
        float v0 = m3 ? l0 : (float)l0;
        ST(float, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_2(const void *, void *, intptr_t);
static int64_t ref_wt_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double s = 0; for (intptr_t i = 0; i < n; i++) {
        double l0 = LD(double, a, i + 0);
        double l1 = LD(double, a, i + 3);
        double l2 = LD(double, a, i + 0);
        int m0 = l2 <= 0;
        int m1 = l1 >= l2;
        int m2 = m0 & m1;
        int m3 = m2 | m0;
        int m4 = m3 & m2;
        double v0 = m4 ? l1 : (double)l2;
        double v1 = m3 ? l2 : (double)l0;
        ST(double, d, i, v1);
    }
    (void)s; return 0;
}
int64_t wt_3(const void *, void *, intptr_t);
static int64_t ref_wt_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 0; for (intptr_t i = 0; i < n; i++) {
        u64 l0 = LD(u64, a, i + 0);
        u64 l1 = LD(u64, a, i + 0);
        int m0 = (int64_t)l1 < (int64_t)(u64)3;
        int m1 = (int64_t)l0 == (int64_t)(u64)3;
        int m2 = (int64_t)l1 > (int64_t)(u64)122;
        int m3 = l0 >= (u64)3;
        int m4 = m3 & m2;
        u64 v0 = m4 ? l0 : (u64)32;
        u64 v1 = m3 ? l1 : (u64)32;
        if (m0) s = (u64)(s + v1);
        ST(u64, d, i, v1);
    }
    return (int64_t)(u64)s;
}
int64_t wt_4(const void *, void *, intptr_t);
static int64_t ref_wt_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 0);
        int m0 = l0 > (u8)3;
        int m1 = (int8_t)l1 >= (int8_t)(u8)l1;
        int m2 = (int8_t)l1 >= (int8_t)(u8)122;
        int m3 = m1 | m2;
        int m4 = m1 & m1;
        u8 v0 = m4 ? l0 : (u8)l0;
        u8 v1 = m0 ? v0 : (u8)l1;
        if (m2) s = (u8)(s + v1);
    }
    return (int64_t)(u64)s;
}
int64_t wt_5(const void *, void *, intptr_t);
static int64_t ref_wt_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 0; for (intptr_t i = 0; i < n; i++) {
        u64 l0 = LD(u64, a, i + 0);
        u64 l1 = LD(u64, a, i + 0);
        int m0 = (int64_t)l0 == (int64_t)(u64)l0;
        int m1 = (int64_t)l0 >= (int64_t)(u64)3;
        int m2 = (int64_t)l1 <= (int64_t)(u64)30;
        int m3 = (int64_t)l0 > (int64_t)(u64)l1;
        int m4 = m3 | m2;
        u64 v0 = m3 ? l0 : (u64)l1;
        u64 v1 = m3 ? l0 : (u64)l1;
        ST(u64, d, i, v1);
    }
    return (int64_t)(u64)s;
}
int64_t wt_6(const void *, void *, intptr_t);
static int64_t ref_wt_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 0);
        int m0 = l1 == (u8)l0;
        int m1 = (int8_t)l1 == (int8_t)(u8)100;
        int m2 = m0 | m1;
        u8 v0 = m1 ? l0 : (u8)0;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_7(const void *, void *, intptr_t);
static int64_t ref_wt_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 l0 = LD(u32, a, i + 0);
        u32 l1 = LD(u32, a, i + 0);
        u32 l2 = LD(u32, a, i + 0);
        int m0 = (int32_t)l1 == (int32_t)(u32)l0;
        int m1 = l0 >= (u32)0;
        int m2 = m1 | m0;
        int m3 = !m0;
        u32 v0 = m3 ? l0 : (u32)l0;
        s = (u32)(s + v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_8(const void *, void *, intptr_t);
static int64_t ref_wt_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 0; for (intptr_t i = 0; i < n; i++) {
        u64 l0 = LD(u64, a, i + 0);
        u64 l1 = LD(u64, a, i + 1);
        int m0 = (int64_t)l1 != (int64_t)(u64)l0;
        int m1 = (int64_t)l1 >= (int64_t)(u64)30;
        int m2 = (int64_t)l1 != (int64_t)(u64)122;
        int m3 = l1 > (u64)3;
        int m4 = m1 & m3;
        u64 v0 = m3 ? l1 : (u64)0;
        ST(u64, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_9(const void *, void *, intptr_t);
static int64_t ref_wt_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 0; for (intptr_t i = 0; i < n; i++) {
        u64 l0 = LD(u64, a, i + 0);
        int m0 = (int64_t)l0 == (int64_t)(u64)l0;
        int m1 = l0 == (u64)0;
        int m2 = (int64_t)l0 < (int64_t)(u64)100;
        int m3 = m0 & m1;
        u64 v0 = m3 ? l0 : (u64)l0;
        u64 v1 = m3 ? v0 : (u64)0;
        if (m3) s = (u64)(s + v1);
    }
    return (int64_t)(u64)s;
}
int64_t wt_10(const void *, void *, intptr_t);
static int64_t ref_wt_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 0);
        int m0 = (int8_t)l0 < (int8_t)(u8)3;
        int m1 = l0 == (u8)l0;
        int m2 = (int8_t)l0 < (int8_t)(u8)l1;
        int m3 = m0 | m1;
        int m4 = m3 & m1;
        u8 v0 = m4 ? l0 : (u8)0;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_11(const void *, void *, intptr_t);
static int64_t ref_wt_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 s = 0; for (intptr_t i = 0; i < n; i++) {
        u16 l0 = LD(u16, a, i + 0);
        u16 l1 = LD(u16, a, i + 3);
        u16 l2 = LD(u16, a, i + 3);
        int m0 = (int16_t)l2 > (int16_t)(u16)l0;
        int m1 = (int16_t)l2 != (int16_t)(u16)l2;
        int m2 = (int16_t)l0 < (int16_t)(u16)l0;
        int m3 = m0 & m0;
        int m4 = m2 | m2;
        u16 v0 = m3 ? l2 : (u16)0;
        u16 v1 = m1 ? l2 : (u16)1;
        ST(u16, d, i, v1);
    }
    return (int64_t)(u64)s;
}
int64_t wt_12(const void *, void *, intptr_t);
static int64_t ref_wt_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 0; for (intptr_t i = 0; i < n; i++) {
        u64 l0 = LD(u64, a, i + 0);
        u64 l1 = LD(u64, a, i + 1);
        int m0 = (int64_t)l0 >= (int64_t)(u64)122;
        int m1 = l0 == (u64)100;
        int m2 = m0 & m1;
        u64 v0 = m2 ? l1 : (u64)0;
        if (m2) s = (u64)(s + v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_13(const void *, void *, intptr_t);
static int64_t ref_wt_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u8, a, i + 0);
        u32 x1 = LD(u8, a, i + 0);
        u32 x2 = LD(u8, a, i + 0);
        int m0 = (int32_t)x0 < (int32_t)(u32)0;
        int m1 = (int32_t)x1 == (int32_t)(u32)97;
        int m2 = m0 | m1;
        u32 v0 = m1 ? x2 : (u32)32;
        s = (u32)(s + v0);
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_14(const void *, void *, intptr_t);
static int64_t ref_wt_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 s = 0; for (intptr_t i = 0; i < n; i++) {
        u16 l0 = LD(u16, a, i + 0);
        u16 l1 = LD(u16, a, i + 3);
        u16 l2 = LD(u16, a, i + 3);
        int m0 = l1 <= (u16)122;
        int m1 = (int16_t)l0 == (int16_t)(u16)122;
        int m2 = m0 | m0;
        int m3 = m1 | m1;
        u16 v0 = m2 ? l2 : (u16)l0;
        u16 v1 = m2 ? v0 : (u16)0;
        ST(u16, d, i, v1);
    }
    return (int64_t)(u64)s;
}
int64_t wt_15(const void *, void *, intptr_t);
static int64_t ref_wt_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 0);
        u8 l2 = LD(u8, a, i + 3);
        int m0 = (int8_t)l1 > (int8_t)(u8)122;
        int m1 = (int8_t)l2 <= (int8_t)(u8)l1;
        int m2 = l2 < (u8)30;
        int m3 = m0 & m1;
        int m4 = m2 | m2;
        int m5 = m3 | m2;
        u8 v0 = m5 ? l0 : (u8)1;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_16(const void *, void *, intptr_t);
static int64_t ref_wt_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float s = 0; for (intptr_t i = 0; i < n; i++) {
        float l0 = LD(float, a, i + 0);
        float l1 = LD(float, a, i + 1);
        int m0 = l0 >= l1;
        int m1 = l0 >= l1;
        int m2 = l0 < 0;
        int m3 = m0 | m0;
        int m4 = !m2;
        float v0 = m4 ? l1 : (float)l0;
        ST(float, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_17(const void *, void *, intptr_t);
static int64_t ref_wt_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 0; for (intptr_t i = 0; i < n; i++) {
        u64 l0 = LD(u64, a, i + 0);
        int m0 = l0 != (u64)97;
        int m1 = (int64_t)l0 >= (int64_t)(u64)3;
        int m2 = (int64_t)l0 != (int64_t)(u64)122;
        int m3 = l0 > (u64)97;
        int m4 = m2 | m2;
        int m5 = !m3;
        int m6 = m3 & m1;
        u64 v0 = m5 ? l0 : (u64)1;
        ST(u64, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_18(const void *, void *, intptr_t);
static int64_t ref_wt_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 s = 0; for (intptr_t i = 0; i < n; i++) {
        u16 l0 = LD(u16, a, i + 0);
        u16 l1 = LD(u16, a, i + 3);
        u16 l2 = LD(u16, a, i + 3);
        int m0 = l1 <= (u16)97;
        int m1 = (int16_t)l1 != (int16_t)(u16)100;
        int m2 = m0 & m1;
        u16 v0 = m2 ? l1 : (u16)l1;
        ST(u16, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_19(const void *, void *, intptr_t);
static int64_t ref_wt_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double s = 0; for (intptr_t i = 0; i < n; i++) {
        double l0 = LD(double, a, i + 0);
        double l1 = LD(double, a, i + 3);
        double l2 = LD(double, a, i + 0);
        int m0 = l1 >= l2;
        int m1 = l0 > 0;
        int m2 = !m1;
        double v0 = m1 ? l0 : (double)l0;
        double v1 = m0 ? l0 : (double)l2;
        ST(double, d, i, v1);
    }
    (void)s; return 0;
}
int64_t wt_20(const void *, void *, intptr_t);
static int64_t ref_wt_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 0; for (intptr_t i = 0; i < n; i++) {
        u64 l0 = LD(u64, a, i + 0);
        int m0 = l0 == (u64)3;
        int m1 = (int64_t)l0 < (int64_t)(u64)l0;
        int m2 = !m0;
        int m3 = m2 | m0;
        u64 v0 = m3 ? l0 : (u64)32;
        ST(u64, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_21(const void *, void *, intptr_t);
static int64_t ref_wt_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float s = 0; for (intptr_t i = 0; i < n; i++) {
        float l0 = LD(float, a, i + 0);
        float l1 = LD(float, a, i + 3);
        int m0 = l1 <= l1;
        int m1 = l0 <= l0;
        int m2 = m0 & m1;
        float v0 = m1 ? l1 : (float)l0;
        ST(float, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_22(const void *, void *, intptr_t);
static int64_t ref_wt_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u16, a, i + 0);
        u32 x1 = LD(u16, a, i + 3);
        u32 x2 = LD(u16, a, i + 0);
        int m0 = (int32_t)x1 > (int32_t)(u32)30;
        int m1 = (int32_t)x0 < (int32_t)(u32)122;
        int m2 = m0 | m0;
        int m3 = m0 & m2;
        u32 v0 = m3 ? x0 : (u32)x1;
        u32 v1 = m2 ? x2 : (u32)0;
        ST(u16, d, i, v1);
    }
    return (int64_t)(u64)s;
}
int64_t wt_23(const void *, void *, intptr_t);
static int64_t ref_wt_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u8, a, i + 0);
        u32 x1 = LD(u8, a, i + 1);
        u32 x2 = LD(u8, a, i + 1);
        int m0 = (int32_t)x0 != (int32_t)(u32)30;
        int m1 = x0 <= (u32)122;
        int m2 = x1 != (u32)0;
        int m3 = (int32_t)x1 < (int32_t)(u32)x0;
        int m4 = m2 & m0;
        int m5 = m4 & m2;
        u32 v0 = m5 ? x0 : (u32)x2;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_24(const void *, void *, intptr_t);
static int64_t ref_wt_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float s = 0; for (intptr_t i = 0; i < n; i++) {
        float l0 = LD(float, a, i + 0);
        float l1 = LD(float, a, i + 3);
        float l2 = LD(float, a, i + 1);
        int m0 = l1 >= 0;
        int m1 = l2 != l1;
        int m2 = l2 <= l0;
        int m3 = l1 == 0;
        int m4 = m1 & m1;
        float v0 = m3 ? l2 : (float)l0;
        ST(float, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_25(const void *, void *, intptr_t);
static int64_t ref_wt_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u16, a, i + 0);
        u32 x1 = LD(u16, a, i + 0);
        int m0 = x0 >= (u32)x1;
        int m1 = (int32_t)x0 > (int32_t)(u32)122;
        int m2 = m0 | m1;
        u32 v0 = m2 ? x1 : (u32)1;
        ST(u16, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_26(const void *, void *, intptr_t);
static int64_t ref_wt_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 s = 0; for (intptr_t i = 0; i < n; i++) {
        u16 l0 = LD(u16, a, i + 0);
        u16 l1 = LD(u16, a, i + 1);
        int m0 = (int16_t)l1 > (int16_t)(u16)100;
        int m1 = (int16_t)l0 < (int16_t)(u16)100;
        int m2 = m1 | m0;
        u16 v0 = m1 ? l0 : (u16)0;
        if (m0) s = (u16)(s + v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_27(const void *, void *, intptr_t);
static int64_t ref_wt_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 l0 = LD(u32, a, i + 0);
        u32 l1 = LD(u32, a, i + 0);
        int m0 = (int32_t)l1 > (int32_t)(u32)l1;
        int m1 = l0 < (u32)3;
        int m2 = m0 | m0;
        u32 v0 = m2 ? l1 : (u32)32;
        ST(u32, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_28(const void *, void *, intptr_t);
static int64_t ref_wt_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 3);
        int m0 = (int8_t)l1 < (int8_t)(u8)3;
        int m1 = l1 < (u8)l1;
        int m2 = l1 >= (u8)0;
        int m3 = !m1;
        int m4 = m2 | m2;
        int m5 = m2 | m1;
        u8 v0 = m4 ? l0 : (u8)1;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_29(const void *, void *, intptr_t);
static int64_t ref_wt_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double s = 0; for (intptr_t i = 0; i < n; i++) {
        double l0 = LD(double, a, i + 0);
        int m0 = l0 > 0;
        int m1 = l0 <= 0;
        int m2 = m0 & m0;
        int m3 = m2 | m0;
        int m4 = m1 | m1;
        double v0 = m4 ? l0 : (double)l0;
        ST(double, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_30(const void *, void *, intptr_t);
static int64_t ref_wt_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float s = 0; for (intptr_t i = 0; i < n; i++) {
        float l0 = LD(float, a, i + 0);
        float l1 = LD(float, a, i + 0);
        int m0 = l1 >= l0;
        int m1 = l1 <= l1;
        int m2 = m1 & m1;
        int m3 = m0 | m0;
        int m4 = m2 & m3;
        float v0 = m4 ? l1 : (float)l0;
        ST(float, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_31(const void *, void *, intptr_t);
static int64_t ref_wt_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 0);
        u8 l2 = LD(u8, a, i + 0);
        int m0 = l0 <= (u8)0;
        int m1 = l2 != (u8)100;
        int m2 = !m0;
        u8 v0 = m2 ? l1 : (u8)l0;
        if (m0) s = (u8)(s + v0);
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_32(const void *, void *, intptr_t);
static int64_t ref_wt_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x0 = (u32)(int32_t)(int16_t)LD(u16, a, i + 0);
        u32 x1 = (u32)(int32_t)(int16_t)LD(u16, a, i + 3);
        int m0 = (int32_t)x1 <= (int32_t)(u32)30;
        int m1 = (int32_t)x0 != (int32_t)(u32)100;
        int m2 = m0 & m1;
        int m3 = !m1;
        u32 v0 = m2 ? x1 : (u32)x1;
        u32 v1 = m3 ? x1 : (u32)1;
        ST(u16, d, i, v1);
    }
    return (int64_t)(u64)s;
}
int64_t wt_33(const void *, void *, intptr_t);
static int64_t ref_wt_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 s = 0; for (intptr_t i = 0; i < n; i++) {
        u16 l0 = LD(u16, a, i + 0);
        u16 l1 = LD(u16, a, i + 1);
        int m0 = (int16_t)l1 != (int16_t)(u16)97;
        int m1 = (int16_t)l1 == (int16_t)(u16)30;
        int m2 = (int16_t)l0 < (int16_t)(u16)3;
        int m3 = m2 | m0;
        u16 v0 = m3 ? l0 : (u16)32;
        ST(u16, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_34(const void *, void *, intptr_t);
static int64_t ref_wt_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float s = 0; for (intptr_t i = 0; i < n; i++) {
        float l0 = LD(float, a, i + 0);
        int m0 = l0 <= l0;
        int m1 = l0 == l0;
        int m2 = m1 | m0;
        int m3 = m0 & m0;
        int m4 = m1 & m3;
        float v0 = m3 ? l0 : (float)l0;
        ST(float, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_35(const void *, void *, intptr_t);
static int64_t ref_wt_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float s = 0; for (intptr_t i = 0; i < n; i++) {
        float l0 = LD(float, a, i + 0);
        float l1 = LD(float, a, i + 0);
        float l2 = LD(float, a, i + 1);
        int m0 = l1 < l2;
        int m1 = l2 != l1;
        int m2 = m1 | m0;
        int m3 = m1 | m0;
        int m4 = m1 & m2;
        float v0 = m3 ? l0 : (float)l1;
        ST(float, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_36(const void *, void *, intptr_t);
static int64_t ref_wt_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 l0 = LD(u32, a, i + 0);
        u32 l1 = LD(u32, a, i + 1);
        int m0 = (int32_t)l0 > (int32_t)(u32)122;
        int m1 = l0 != (u32)30;
        int m2 = m1 | m1;
        int m3 = m2 | m2;
        u32 v0 = m2 ? l1 : (u32)l0;
        ST(u32, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_37(const void *, void *, intptr_t);
static int64_t ref_wt_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 0; for (intptr_t i = 0; i < n; i++) {
        u64 l0 = LD(u64, a, i + 0);
        int m0 = l0 <= (u64)l0;
        int m1 = l0 > (u64)122;
        int m2 = m0 | m1;
        u64 v0 = m1 ? l0 : (u64)0;
        s = (u64)(s + v0);
        ST(u64, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_38(const void *, void *, intptr_t);
static int64_t ref_wt_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 3);
        int m0 = (int8_t)l0 != (int8_t)(u8)30;
        int m1 = (int8_t)l1 <= (int8_t)(u8)122;
        int m2 = !m1;
        int m3 = m0 | m1;
        u8 v0 = m3 ? l0 : (u8)0;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_39(const void *, void *, intptr_t);
static int64_t ref_wt_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 0);
        u8 l2 = LD(u8, a, i + 0);
        int m0 = (int8_t)l0 <= (int8_t)(u8)100;
        int m1 = (int8_t)l0 == (int8_t)(u8)l1;
        int m2 = (int8_t)l1 > (int8_t)(u8)122;
        int m3 = m0 | m2;
        u8 v0 = m3 ? l2 : (u8)l2;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_40(const void *, void *, intptr_t);
static int64_t ref_wt_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double s = 0; for (intptr_t i = 0; i < n; i++) {
        double l0 = LD(double, a, i + 0);
        double l1 = LD(double, a, i + 0);
        double l2 = LD(double, a, i + 1);
        int m0 = l1 >= l1;
        int m1 = l2 >= l0;
        int m2 = !m0;
        double v0 = m2 ? l2 : (double)l0;
        ST(double, d, i, v0);
    }
    (void)s; return 0;
}
int64_t wt_41(const void *, void *, intptr_t);
static int64_t ref_wt_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x0 = (u32)(int32_t)(int16_t)LD(u16, a, i + 0);
        u32 x1 = (u32)(int32_t)(int16_t)LD(u16, a, i + 0);
        int m0 = (int32_t)x1 == (int32_t)(u32)122;
        int m1 = x0 > (u32)3;
        int m2 = x0 <= (u32)122;
        int m3 = m2 & m0;
        u32 v0 = m3 ? x0 : (u32)x0;
        ST(u16, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_42(const void *, void *, intptr_t);
static int64_t ref_wt_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 s = 0; for (intptr_t i = 0; i < n; i++) {
        u8 l0 = LD(u8, a, i + 0);
        u8 l1 = LD(u8, a, i + 3);
        int m0 = l0 >= (u8)1;
        int m1 = (int8_t)l1 < (int8_t)(u8)30;
        int m2 = l0 >= (u8)122;
        int m3 = l1 != (u8)l0;
        int m4 = m3 | m0;
        u8 v0 = m4 ? 0 : (u8)l1;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_43(const void *, void *, intptr_t);
static int64_t ref_wt_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double s = 0; for (intptr_t i = 0; i < n; i++) {
        double l0 = LD(double, a, i + 0);
        double l1 = LD(double, a, i + 3);
        int m0 = l1 == l0;
        int m1 = l0 < 0;
        int m2 = l1 < 0;
        int m3 = l0 != l0;
        int m4 = m1 | m3;
        double v0 = m3 ? l1 : (double)l0;
        double v1 = m2 ? v0 : (double)l1;
        ST(double, d, i, v1);
    }
    (void)s; return 0;
}
int64_t wt_44(const void *, void *, intptr_t);
static int64_t ref_wt_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x0 = (u32)(int32_t)(int8_t)LD(u8, a, i + 0);
        u32 x1 = (u32)(int32_t)(int8_t)LD(u8, a, i + 0);
        int m0 = (int32_t)x1 >= (int32_t)(u32)30;
        int m1 = (int32_t)x1 < (int32_t)(u32)x1;
        int m2 = (int32_t)x0 >= (int32_t)(u32)100;
        int m3 = m2 | m0;
        u32 v0 = m2 ? x0 : (u32)x1;
        s = (u32)(s + v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_45(const void *, void *, intptr_t);
static int64_t ref_wt_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 l0 = LD(u32, a, i + 0);
        u32 l1 = LD(u32, a, i + 1);
        u32 l2 = LD(u32, a, i + 0);
        int m0 = (int32_t)l2 != (int32_t)(u32)1;
        int m1 = l1 != (u32)122;
        int m2 = (int32_t)l1 >= (int32_t)(u32)0;
        int m3 = m1 & m1;
        int m4 = m3 & m2;
        u32 v0 = m4 ? l2 : (u32)0;
        ST(u32, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_46(const void *, void *, intptr_t);
static int64_t ref_wt_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 s = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x0 = LD(u8, a, i + 0);
        u32 x1 = LD(u8, a, i + 3);
        int m0 = x0 >= (u32)122;
        int m1 = (int32_t)x0 > (int32_t)(u32)0;
        int m2 = (int32_t)x1 == (int32_t)(u32)100;
        int m3 = m2 | m0;
        u32 v0 = m3 ? x0 : (u32)0;
        ST(u8, d, i, v0);
    }
    return (int64_t)(u64)s;
}
int64_t wt_47(const void *, void *, intptr_t);
static int64_t ref_wt_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double s = 0; for (intptr_t i = 0; i < n; i++) {
        double l0 = LD(double, a, i + 0);
        double l1 = LD(double, a, i + 3);
        int m0 = l1 != 0;
        int m1 = l1 < l0;
        int m2 = l1 == 0;
        int m3 = m2 & m1;
        double v0 = m2 ? l1 : (double)l0;
        double v1 = m2 ? l1 : (double)l1;
        ST(double, d, i, v1);
    }
    (void)s; return 0;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"wt_0", wt_0, ref_wt_0},
    {"wt_1", wt_1, ref_wt_1},
    {"wt_2", wt_2, ref_wt_2},
    {"wt_3", wt_3, ref_wt_3},
    {"wt_4", wt_4, ref_wt_4},
    {"wt_5", wt_5, ref_wt_5},
    {"wt_6", wt_6, ref_wt_6},
    {"wt_7", wt_7, ref_wt_7},
    {"wt_8", wt_8, ref_wt_8},
    {"wt_9", wt_9, ref_wt_9},
    {"wt_10", wt_10, ref_wt_10},
    {"wt_11", wt_11, ref_wt_11},
    {"wt_12", wt_12, ref_wt_12},
    {"wt_13", wt_13, ref_wt_13},
    {"wt_14", wt_14, ref_wt_14},
    {"wt_15", wt_15, ref_wt_15},
    {"wt_16", wt_16, ref_wt_16},
    {"wt_17", wt_17, ref_wt_17},
    {"wt_18", wt_18, ref_wt_18},
    {"wt_19", wt_19, ref_wt_19},
    {"wt_20", wt_20, ref_wt_20},
    {"wt_21", wt_21, ref_wt_21},
    {"wt_22", wt_22, ref_wt_22},
    {"wt_23", wt_23, ref_wt_23},
    {"wt_24", wt_24, ref_wt_24},
    {"wt_25", wt_25, ref_wt_25},
    {"wt_26", wt_26, ref_wt_26},
    {"wt_27", wt_27, ref_wt_27},
    {"wt_28", wt_28, ref_wt_28},
    {"wt_29", wt_29, ref_wt_29},
    {"wt_30", wt_30, ref_wt_30},
    {"wt_31", wt_31, ref_wt_31},
    {"wt_32", wt_32, ref_wt_32},
    {"wt_33", wt_33, ref_wt_33},
    {"wt_34", wt_34, ref_wt_34},
    {"wt_35", wt_35, ref_wt_35},
    {"wt_36", wt_36, ref_wt_36},
    {"wt_37", wt_37, ref_wt_37},
    {"wt_38", wt_38, ref_wt_38},
    {"wt_39", wt_39, ref_wt_39},
    {"wt_40", wt_40, ref_wt_40},
    {"wt_41", wt_41, ref_wt_41},
    {"wt_42", wt_42, ref_wt_42},
    {"wt_43", wt_43, ref_wt_43},
    {"wt_44", wt_44, ref_wt_44},
    {"wt_45", wt_45, ref_wt_45},
    {"wt_46", wt_46, ref_wt_46},
    {"wt_47", wt_47, ref_wt_47},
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
    printf("mask_tree: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
