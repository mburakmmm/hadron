/* Reference functions and checks of tests_last.hir (generated file). */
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
int64_t tl_0(const void *, void *, intptr_t);
static int64_t ref_tl_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 0; i1 < n; i1 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 3) & 63);
    for (intptr_t i3 = 0; i3 < 0; i3 += 3) {
    m = MM(float, LD(float, a, i3 & 63), m, 0, 0);
    for (intptr_t i5 = 7; i5 > 0; i5 += -2) {
    m = MM(float, m, LD(float, a, i5 & 63), 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i5 + 0) & 63);
    if ((s & 31) == 5) break;
    }
    m = MM(float, LD(float, a, i3 & 63), m, 1, 1);
    if ((s & 31) == 5) break;
    }
    m = MM(float, LD(float, a, i1 & 63), m, 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i1 + 2) & 63);
    m = MM(float, LD(float, a, i1 & 63), m, 0, 1);
    ST(float, d, i1 & 63, m);
    for (u64 w12 = s & 255; w12 != 0; w12 >>= 1) {
    m = MM(float, LD(float, a, i1 & 63), m, 1, 0);
    ST(float, d, i1 & 63, m);
    }
    ST(u64, d, i1 & 63, s);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_1(const void *, void *, intptr_t);
static int64_t ref_tl_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 0; i1 != 10; i1 += 1) {
    ST(u64, d, i1 & 63, s);
    if ((s & 1) == 0) {
    m = MM(double, LD(double, a, i1 & 63), m, 0, 1);
    }
    for (intptr_t i5 = 0; i5 >= 1; i5 += -1) {
    m = MM(double, LD(double, a, i5 & 63), m, 1, 0);
    ST(double, d, i5 & 63, m);
    for (intptr_t i7 = 1; i7 >= 1; i7 += -1) {
    m = MM(double, LD(double, a, i7 & 63), m, 0, 1);
    }
    s = s * 1000003 ^ LD(u64, a, (i5 + 1) & 63);
    }
    if ((s & 31) == 5) break;
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_2(const void *, void *, intptr_t);
static int64_t ref_tl_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = n; i1 > 0; i1 += -2) {
    m = MM(double, m, m, 0, 1);
    m = MM(double, LD(double, a, i1 & 63), m, 0, 0);
    for (intptr_t i4 = 7; i4 >= 1; i4 += -1) {
    ST(u64, d, i4 & 63, s);
    for (intptr_t i6 = 0; i6 != 0; i6 += 1) {
    ST(u64, d, i6 & 63, s);
    if ((s & 31) == 5) break;
    }
    for (intptr_t i8 = 1; i8 > 0; i8 += -3) {
    m = MM(double, LD(double, a, i8 & 63), m, 0, 0);
    m = MM(double, m, LD(double, a, i8 & 63), 1, 1);
    ST(double, d, i8 & 63, m);
    }
    if ((s & 31) == 5) break;
    }
    for (intptr_t i11 = 1; i11 > 0; i11 += -2) {
    ST(u64, d, i11 & 63, s);
    ST(u64, d, i11 & 63, s);
    for (intptr_t i14 = 1; i14 > 0; i14 += -2) {
    m = MM(double, LD(double, a, i14 & 63), m, 1, 0);
    m = MM(double, m, LD(double, a, i14 & 63), 1, 0);
    }
    }
    m = MM(double, m, LD(double, a, i1 & 63), 0, 1);
    }
    for (intptr_t i18 = 0; i18 != n; i18 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i18 + 0) & 63);
    m = MM(double, LD(double, a, i18 & 63), m, 0, 1);
    ST(double, d, i18 & 63, m);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t wl_3(const void *, void *, intptr_t);
static int64_t ref_wl_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        double v1 = LD(double, a, i + 0);
        double v2 = LD(double, a, i + 100);
        int m3 = v1 == v2;
        double v4 = m3 ? v1 : v2;
        int m5 = v2 <= v2;
        double v6 = m3 ? v2 : v1;
        int m7 = v2 > v1;
        double v8 = m7 ? v1 : v2;
        int m9 = v8 > v6;
        double v10 = m7 ? v1 : v8;
        ST(double, d, i, v10);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_4(const void *, void *, intptr_t);
static int64_t ref_tl_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = n; i1 > 0; i1 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 3) & 63);
    m = MM(double, m, m, 0, 0);
    if ((s & 7) == 0) {
    m = MM(double, LD(double, a, i1 & 63), m, 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i1 + 3) & 63);
    m = MM(double, LD(double, a, i1 & 63), m, 0, 0);
    ST(double, d, i1 & 63, m);
    }
    m = MM(double, LD(double, a, i1 & 63), m, 0, 1);
    for (intptr_t i9 = 0; i9 < n; i9 += 1) {
    m = MM(double, LD(double, a, i9 & 63), m, 0, 0);
    for (intptr_t i11 = 1; i11 <= 4; i11 += 1) {
    m = MM(double, LD(double, a, i11 & 63), m, 1, 0);
    ST(u64, d, i11 & 63, s);
    s = s * 1000003 ^ LD(u64, a, (i11 + 1) & 63);
    }
    for (intptr_t i15 = 0; i15 < 7; i15 += 3) {
    s = s * 1000003 ^ LD(u64, a, (i15 + 2) & 63);
    m = MM(double, m, m, 1, 0);
    m = MM(double, LD(double, a, i15 & 63), m, 0, 1);
    }
    m = MM(double, m, LD(double, a, i9 & 63), 1, 1);
    if ((s & 31) == 5) break;
    }
    ST(u64, d, i1 & 63, s);
    m = MM(double, m, LD(double, a, i1 & 63), 1, 1);
    m = MM(double, m, LD(double, a, i1 & 63), 0, 0);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t wl_5(const void *, void *, intptr_t);
static int64_t ref_wl_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        u32 v3 = LD(u32, a, i + 200);
        int m4 = (int32_t)v1 > (int32_t)5;
        u32 v5 = m4 ? v1 : v1;
        ST(u32, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_6(const void *, void *, intptr_t);
static int64_t ref_tl_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 1; i1 <= n; i1 += 3) {
    m = MM(double, m, LD(double, a, i1 & 63), 0, 0);
    ST(double, d, i1 & 63, m);
    if ((s & 31) == 5) break;
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_7(const void *, void *, intptr_t);
static int64_t ref_tl_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 4; i1 > 0; i1 += -1) {
    ST(u64, d, i1 & 63, s);
    m = MM(float, LD(float, a, i1 & 63), m, 0, 1);
    ST(float, d, i1 & 63, m);
    for (u64 w4 = s & 255; w4 != 0; w4 >>= 1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    }
    m = MM(float, m, LD(float, a, i1 & 63), 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i1 + 2) & 63);
    }
    for (intptr_t i8 = 0; i8 != n; i8 += 1) {
    m = MM(float, m, m, 1, 0);
    ST(float, d, i8 & 63, m);
    if ((s & 7) == 0) {
    ST(u64, d, i8 & 63, s);
    s = s * 1000003 ^ LD(u64, a, (i8 + 1) & 63);
    ST(u64, d, i8 & 63, s);
    }
    m = MM(float, m, m, 0, 1);
    for (intptr_t i15 = 0; i15 != n; i15 += 1) {
    ST(u64, d, i15 & 63, s);
    m = MM(float, LD(float, a, i15 & 63), m, 0, 1);
    s = s * 1000003 ^ LD(u64, a, (i15 + 1) & 63);
    for (intptr_t i19 = 0; i19 < 4; i19 += 2) {
    s = s * 1000003 ^ LD(u64, a, (i19 + 2) & 63);
    s = s * 1000003 ^ LD(u64, a, (i19 + 1) & 63);
    }
    s = s * 1000003 ^ LD(u64, a, (i15 + 2) & 63);
    m = MM(float, m, LD(float, a, i15 & 63), 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i15 + 0) & 63);
    }
    m = MM(float, m, LD(float, a, i8 & 63), 0, 1);
    ST(float, d, i8 & 63, m);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_8(const void *, void *, intptr_t);
static int64_t ref_tl_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 4; i1 >= 1; i1 += -1) {
    m = MM(double, LD(double, a, i1 & 63), m, 1, 1);
    for (u64 w3 = s & 255; w3 != 0; w3 >>= 1) {
    m = MM(double, m, LD(double, a, i1 & 63), 1, 0);
    ST(double, d, i1 & 63, m);
    }
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t wl_9(const void *, void *, intptr_t);
static int64_t ref_wl_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        double v1 = LD(double, a, i + 0);
        double v2 = LD(double, a, i + 100);
        double v3 = LD(double, a, i + 200);
        int m4 = v3 != v1;
        double v5 = m4 ? v1 : v2;
        ST(double, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_10(const void *, void *, intptr_t);
static int64_t ref_tl_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 1; i1 <= n; i1 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    s = s * 1000003 ^ LD(u64, a, (i1 + 3) & 63);
    for (u64 w4 = s & 255; w4 != 0; w4 >>= 1) {
    m = MM(float, LD(float, a, i1 & 63), m, 0, 1);
    }
    for (intptr_t i6 = 4; i6 > 0; i6 += -2) {
    s = s * 1000003 ^ LD(u64, a, (i6 + 0) & 63);
    for (intptr_t i8 = 0; i8 < 7; i8 += 1) {
    m = MM(float, m, m, 0, 0);
    s = s * 1000003 ^ LD(u64, a, (i8 + 0) & 63);
    ST(u64, d, i8 & 63, s);
    }
    s = s * 1000003 ^ LD(u64, a, (i6 + 3) & 63);
    ST(u64, d, i6 & 63, s);
    m = MM(float, m, LD(float, a, i6 & 63), 1, 0);
    ST(float, d, i6 & 63, m);
    if ((s & 2) == 0) {
    s = s * 1000003 ^ LD(u64, a, (i6 + 2) & 63);
    ST(u64, d, i6 & 63, s);
    }
    }
    if ((s & 31) == 5) break;
    }
    for (intptr_t i18 = n; i18 >= 1; i18 += -1) {
    m = MM(float, m, LD(float, a, i18 & 63), 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i18 + 2) & 63);
    s = s * 1000003 ^ LD(u64, a, (i18 + 2) & 63);
    for (intptr_t i22 = n; i22 > 0; i22 += -1) {
    ST(u64, d, i22 & 63, s);
    m = MM(float, m, m, 0, 1);
    ST(u64, d, i22 & 63, s);
    for (intptr_t i26 = 0; i26 != 1; i26 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i26 + 2) & 63);
    m = MM(float, LD(float, a, i26 & 63), m, 1, 1);
    }
    if ((s & 31) == 5) break;
    }
    for (intptr_t i29 = 0; i29 < n; i29 += 1) {
    m = MM(float, m, LD(float, a, i29 & 63), 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i29 + 2) & 63);
    for (intptr_t i32 = 7; i32 > 0; i32 += -2) {
    m = MM(float, m, LD(float, a, i32 & 63), 0, 0);
    }
    ST(u64, d, i29 & 63, s);
    m = MM(float, LD(float, a, i29 & 63), m, 1, 0);
    ST(float, d, i29 & 63, m);
    }
    s = s * 1000003 ^ LD(u64, a, (i18 + 2) & 63);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_11(const void *, void *, intptr_t);
static int64_t ref_tl_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 7; i1 >= 1; i1 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    m = MM(float, m, LD(float, a, i1 & 63), 0, 1);
    for (intptr_t i4 = 7; i4 > 0; i4 += -3) {
    m = MM(float, m, LD(float, a, i4 & 63), 0, 0);
    m = MM(float, m, m, 1, 1);
    }
    }
    for (intptr_t i7 = 1; i7 >= 1; i7 += -1) {
    m = MM(float, m, m, 0, 0);
    for (intptr_t i9 = 0; i9 < n; i9 += 1) {
    ST(u64, d, i9 & 63, s);
    m = MM(float, LD(float, a, i9 & 63), m, 1, 1);
    ST(float, d, i9 & 63, m);
    }
    m = MM(float, LD(float, a, i7 & 63), m, 1, 0);
    ST(float, d, i7 & 63, m);
    for (intptr_t i13 = 4; i13 >= 1; i13 += -1) {
    m = MM(float, m, LD(float, a, i13 & 63), 1, 0);
    m = MM(float, m, LD(float, a, i13 & 63), 0, 0);
    m = MM(float, m, LD(float, a, i13 & 63), 1, 1);
    ST(float, d, i13 & 63, m);
    for (u64 w17 = s & 255; w17 != 0; w17 >>= 1) {
    m = MM(float, LD(float, a, i13 & 63), m, 0, 1);
    }
    m = MM(float, m, LD(float, a, i13 & 63), 0, 0);
    for (intptr_t i20 = 7; i20 > 0; i20 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i20 + 3) & 63);
    m = MM(float, LD(float, a, i20 & 63), m, 1, 0);
    }
    }
    ST(u64, d, i7 & 63, s);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_12(const void *, void *, intptr_t);
static int64_t ref_tl_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 4; i1 >= 1; i1 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    for (intptr_t i3 = n; i3 >= 1; i3 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i3 + 2) & 63);
    for (u64 w5 = s & 255; w5 != 0; w5 >>= 1) {
    m = MM(float, m, LD(float, a, i3 & 63), 1, 0);
    }
    s = s * 1000003 ^ LD(u64, a, (i3 + 3) & 63);
    s = s * 1000003 ^ LD(u64, a, (i3 + 3) & 63);
    s = s * 1000003 ^ LD(u64, a, (i3 + 2) & 63);
    if ((s & 2) == 0) {
    m = MM(float, LD(float, a, i3 & 63), m, 1, 0);
    }
    m = MM(float, m, LD(float, a, i3 & 63), 0, 0);
    if ((s & 31) == 5) break;
    }
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    s = s * 1000003 ^ LD(u64, a, (i1 + 2) & 63);
    for (u64 w15 = s & 255; w15 != 0; w15 >>= 1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    }
    ST(u64, d, i1 & 63, s);
    m = MM(float, m, m, 0, 1);
    s = s * 1000003 ^ LD(u64, a, (i1 + 3) & 63);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_13(const void *, void *, intptr_t);
static int64_t ref_tl_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = n; i1 > 0; i1 += -2) {
    m = MM(float, LD(float, a, i1 & 63), m, 1, 1);
    ST(float, d, i1 & 63, m);
    }
    for (intptr_t i3 = 1; i3 >= 1; i3 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i3 + 0) & 63);
    for (intptr_t i5 = n; i5 >= 1; i5 += -1) {
    m = MM(float, LD(float, a, i5 & 63), m, 0, 0);
    ST(float, d, i5 & 63, m);
    for (intptr_t i7 = 0; i7 != 4; i7 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i7 + 2) & 63);
    }
    }
    s = s * 1000003 ^ LD(u64, a, (i3 + 1) & 63);
    m = MM(float, LD(float, a, i3 & 63), m, 1, 0);
    ST(float, d, i3 & 63, m);
    m = MM(float, m, LD(float, a, i3 & 63), 0, 0);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t wl_14(const void *, void *, intptr_t);
static int64_t ref_wl_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        int m3 = (int32_t)v1 < (int32_t)127;
        u32 v4 = m3 ? v1 : v1;
        int m5 = v2 < v4;
        u32 v6 = m3 ? v4 : v4;
        int m7 = v2 > 0;
        u32 v8 = m5 ? v4 : v2;
        ST(u32, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_15(const void *, void *, intptr_t);
static int64_t ref_tl_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 0; i1 != n; i1 += 1) {
    m = MM(double, m, LD(double, a, i1 & 63), 0, 0);
    m = MM(double, LD(double, a, i1 & 63), m, 1, 0);
    ST(double, d, i1 & 63, m);
    s = s * 1000003 ^ LD(u64, a, (i1 + 2) & 63);
    for (u64 w5 = s & 255; w5 != 0; w5 >>= 1) {
    m = MM(double, m, LD(double, a, i1 & 63), 0, 0);
    m = MM(double, m, LD(double, a, i1 & 63), 1, 1);
    }
    if ((s & 2) == 0) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    m = MM(double, m, LD(double, a, i1 & 63), 1, 0);
    m = MM(double, LD(double, a, i1 & 63), m, 0, 1);
    ST(double, d, i1 & 63, m);
    }
    m = MM(double, m, LD(double, a, i1 & 63), 1, 1);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_16(const void *, void *, intptr_t);
static int64_t ref_tl_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 0; i1 != n; i1 += 1) {
    m = MM(float, m, LD(float, a, i1 & 63), 1, 0);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t wl_17(const void *, void *, intptr_t);
static int64_t ref_wl_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        int m3 = (int32_t)v1 >= (int32_t)v1;
        u32 v4 = m3 ? v1 : v1;
        u32 v5 = v4 - v4;
        int m6 = v2 > 1;
        u32 v7 = m3 ? v1 : v4;
        u32 v8 = v7 ^ v5;
        int m9 = v7 < v8;
        u32 v10 = m9 ? v4 : v5;
        int m11 = (int32_t)v7 < (int32_t)v5;
        u32 v12 = m11 ? v5 : v10;
        ST(u32, d, i, v12);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_18(const void *, void *, intptr_t);
static int64_t ref_tl_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 0; i1 < n; i1 += 1) {
    m = MM(double, m, LD(double, a, i1 & 63), 0, 0);
    ST(double, d, i1 & 63, m);
    ST(u64, d, i1 & 63, s);
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t wl_19(const void *, void *, intptr_t);
static int64_t ref_wl_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        float v1 = LD(float, a, i + 0);
        float v2 = LD(float, a, i + 100);
        int m3 = v1 > v1;
        float v4 = m3 ? v1 : v1;
        ST(float, d, i, v4);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_20(const void *, void *, intptr_t);
static int64_t ref_tl_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 0; i1 != n; i1 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 3) & 63);
    s = s * 1000003 ^ LD(u64, a, (i1 + 2) & 63);
    m = MM(float, m, LD(float, a, i1 & 63), 1, 0);
    ST(float, d, i1 & 63, m);
    for (intptr_t i5 = 0; i5 != n; i5 += 1) {
    m = MM(float, LD(float, a, i5 & 63), m, 0, 0);
    for (intptr_t i7 = 1; i7 <= 4; i7 += 1) {
    m = MM(float, m, LD(float, a, i7 & 63), 0, 1);
    m = MM(float, m, LD(float, a, i7 & 63), 0, 1);
    ST(float, d, i7 & 63, m);
    s = s * 1000003 ^ LD(u64, a, (i7 + 0) & 63);
    }
    s = s * 1000003 ^ LD(u64, a, (i5 + 2) & 63);
    m = MM(float, m, LD(float, a, i5 & 63), 0, 0);
    ST(float, d, i5 & 63, m);
    if ((s & 2) == 0) {
    ST(u64, d, i5 & 63, s);
    s = s * 1000003 ^ LD(u64, a, (i5 + 1) & 63);
    }
    }
    s = s * 1000003 ^ LD(u64, a, (i1 + 2) & 63);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_21(const void *, void *, intptr_t);
static int64_t ref_tl_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 0; i1 != n; i1 += 1) {
    m = MM(float, m, LD(float, a, i1 & 63), 1, 1);
    ST(float, d, i1 & 63, m);
    if ((s & 2) == 0) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    }
    }
    for (intptr_t i5 = 0; i5 != 4; i5 += 1) {
    m = MM(float, LD(float, a, i5 & 63), m, 1, 1);
    m = MM(float, m, m, 1, 0);
    ST(float, d, i5 & 63, m);
    if ((s & 31) == 5) break;
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t wl_22(const void *, void *, intptr_t);
static int64_t ref_wl_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 v1 = LD(u16, a, i + 0);
        u16 v2 = LD(u16, a, i + 100);
        int m3 = (int16_t)v1 < (int16_t)v1;
        u16 v4 = m3 ? v1 : v2;
        int m5 = v1 < 0;
        u16 v6 = m5 ? v1 : v1;
        ST(u16, d, i, v6);
    }
    return (int64_t)(u64)acc;
}
int64_t wl_23(const void *, void *, intptr_t);
static int64_t ref_wl_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 v1 = LD(u8, a, i + 0);
        u8 v2 = LD(u8, a, i + 100);
        u8 v3 = LD(u8, a, i + 200);
        int m4 = v1 < 0;
        u8 v5 = m4 ? v3 : v3;
        int m6 = v3 < v1;
        u8 v7 = m6 ? v3 : v1;
        acc += v7;
        ST(u8, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_24(const void *, void *, intptr_t);
static int64_t ref_tl_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 1; i1 > 0; i1 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    m = MM(float, LD(float, a, i1 & 63), m, 1, 1);
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    for (u64 w5 = s & 255; w5 != 0; w5 >>= 1) {
    m = MM(float, LD(float, a, i1 & 63), m, 0, 1);
    }
    for (intptr_t i7 = n; i7 > 0; i7 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i7 + 1) & 63);
    if ((s & 31) == 5) break;
    }
    m = MM(float, m, LD(float, a, i1 & 63), 0, 0);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_25(const void *, void *, intptr_t);
static int64_t ref_tl_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = n; i1 > 0; i1 += -1) {
    m = MM(double, LD(double, a, i1 & 63), m, 0, 1);
    ST(double, d, i1 & 63, m);
    for (intptr_t i3 = 0; i3 != n; i3 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i3 + 2) & 63);
    ST(u64, d, i3 & 63, s);
    for (u64 w6 = s & 255; w6 != 0; w6 >>= 1) {
    m = MM(double, m, LD(double, a, i3 & 63), 0, 0);
    }
    m = MM(double, LD(double, a, i3 & 63), m, 1, 0);
    for (intptr_t i9 = 0; i9 != 7; i9 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i9 + 3) & 63);
    }
    ST(u64, d, i3 & 63, s);
    }
    if ((s & 31) == 5) break;
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_26(const void *, void *, intptr_t);
static int64_t ref_tl_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = n; i1 > 0; i1 += -1) {
    m = MM(float, LD(float, a, i1 & 63), m, 0, 0);
    for (u64 w3 = s & 255; w3 != 0; w3 >>= 1) {
    m = MM(float, m, LD(float, a, i1 & 63), 0, 0);
    }
    m = MM(float, m, m, 1, 0);
    ST(float, d, i1 & 63, m);
    for (intptr_t i6 = 1; i6 <= n; i6 += 1) {
    m = MM(float, m, LD(float, a, i6 & 63), 0, 1);
    m = MM(float, m, LD(float, a, i6 & 63), 1, 0);
    ST(u64, d, i6 & 63, s);
    for (intptr_t i10 = 0; i10 != 10; i10 += 1) {
    m = MM(float, m, LD(float, a, i10 & 63), 0, 1);
    if ((s & 31) == 5) break;
    }
    s = s * 1000003 ^ LD(u64, a, (i6 + 0) & 63);
    }
    ST(u64, d, i1 & 63, s);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_27(const void *, void *, intptr_t);
static int64_t ref_tl_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = n; i1 > 0; i1 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 3) & 63);
    ST(u64, d, i1 & 63, s);
    m = MM(double, LD(double, a, i1 & 63), m, 1, 0);
    for (intptr_t i5 = 0; i5 != 0; i5 += 1) {
    m = MM(double, LD(double, a, i5 & 63), m, 1, 1);
    m = MM(double, LD(double, a, i5 & 63), m, 1, 0);
    m = MM(double, m, LD(double, a, i5 & 63), 0, 1);
    for (intptr_t i9 = 4; i9 >= 1; i9 += -1) {
    m = MM(double, LD(double, a, i9 & 63), m, 1, 1);
    }
    for (intptr_t i11 = 0; i11 < 7; i11 += 3) {
    m = MM(double, LD(double, a, i11 & 63), m, 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i11 + 2) & 63);
    if ((s & 31) == 5) break;
    }
    m = MM(double, LD(double, a, i5 & 63), m, 1, 1);
    m = MM(double, m, LD(double, a, i5 & 63), 0, 1);
    s = s * 1000003 ^ LD(u64, a, (i5 + 1) & 63);
    }
    m = MM(double, LD(double, a, i1 & 63), m, 0, 1);
    ST(double, d, i1 & 63, m);
    for (intptr_t i18 = 0; i18 < n; i18 += 1) {
    m = MM(double, m, LD(double, a, i18 & 63), 0, 0);
    ST(u64, d, i18 & 63, s);
    for (u64 w21 = s & 255; w21 != 0; w21 >>= 1) {
    m = MM(double, m, LD(double, a, i18 & 63), 1, 0);
    m = MM(double, LD(double, a, i18 & 63), m, 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i18 + 1) & 63);
    }
    m = MM(double, LD(double, a, i18 & 63), m, 0, 1);
    m = MM(double, m, LD(double, a, i18 & 63), 1, 1);
    s = s * 1000003 ^ LD(u64, a, (i18 + 3) & 63);
    }
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_28(const void *, void *, intptr_t);
static int64_t ref_tl_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 0; i1 != 1; i1 += 1) {
    m = MM(double, LD(double, a, i1 & 63), m, 0, 0);
    ST(u64, d, i1 & 63, s);
    ST(u64, d, i1 & 63, s);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_29(const void *, void *, intptr_t);
static int64_t ref_tl_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 1; i1 <= n; i1 += 2) {
    m = MM(double, LD(double, a, i1 & 63), m, 0, 1);
    for (intptr_t i3 = n; i3 >= 1; i3 += -1) {
    m = MM(double, LD(double, a, i3 & 63), m, 0, 0);
    for (intptr_t i5 = 7; i5 > 0; i5 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i5 + 1) & 63);
    if ((s & 31) == 5) break;
    }
    m = MM(double, LD(double, a, i3 & 63), m, 1, 0);
    ST(double, d, i3 & 63, m);
    }
    if ((s & 31) == 5) break;
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_30(const void *, void *, intptr_t);
static int64_t ref_tl_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 4; i1 >= 1; i1 += -1) {
    ST(u64, d, i1 & 63, s);
    m = MM(float, LD(float, a, i1 & 63), m, 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    for (u64 w5 = s & 255; w5 != 0; w5 >>= 1) {
    m = MM(float, LD(float, a, i1 & 63), m, 1, 1);
    ST(float, d, i1 & 63, m);
    }
    m = MM(float, m, LD(float, a, i1 & 63), 0, 1);
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    s = s * 1000003 ^ LD(u64, a, (i1 + 2) & 63);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t tl_31(const void *, void *, intptr_t);
static int64_t ref_tl_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 0; i1 != n; i1 += 1) {
    ST(u64, d, i1 & 63, s);
    m = MM(double, m, LD(double, a, i1 & 63), 0, 0);
    for (intptr_t i4 = 0; i4 < 7; i4 += 1) {
    m = MM(double, m, LD(double, a, i4 & 63), 0, 0);
    ST(double, d, i4 & 63, m);
    if ((s & 7) == 0) {
    m = MM(double, LD(double, a, i4 & 63), m, 1, 1);
    }
    for (intptr_t i8 = 0; i8 < 0; i8 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i8 + 1) & 63);
    }
    }
    ST(u64, d, i1 & 63, s);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_32(const void *, void *, intptr_t);
static int64_t ref_tl_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 0; i1 != n; i1 += 1) {
    m = MM(double, LD(double, a, i1 & 63), m, 0, 0);
    if ((s & 31) == 5) break;
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t wl_33(const void *, void *, intptr_t);
static int64_t ref_wl_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u64 v1 = LD(u64, a, i + 0);
        u64 v2 = LD(u64, a, i + 100);
        u64 v3 = LD(u64, a, i + 200);
        int m4 = v1 <= v1;
        u64 v5 = m4 ? v2 : v3;
        u64 v6 = v5 ^ v5;
        int m7 = (int64_t)v3 < (int64_t)v3;
        u64 v8 = m4 ? v1 : v1;
        int m9 = (int64_t)v3 > (int64_t)0;
        u64 v10 = m9 ? v3 : v3;
        int m11 = v6 > v5;
        u64 v12 = m9 ? v3 : v3;
        ST(u64, d, i, v12);
    }
    return (int64_t)(u64)acc;
}
int64_t wl_34(const void *, void *, intptr_t);
static int64_t ref_wl_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        float v1 = LD(float, a, i + 0);
        float v2 = LD(float, a, i + 100);
        float v3 = LD(float, a, i + 200);
        int m4 = v3 < v1;
        float v5 = m4 ? v3 : v3;
        ST(float, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_35(const void *, void *, intptr_t);
static int64_t ref_tl_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 0; i1 != 7; i1 += 1) {
    m = MM(double, m, LD(double, a, i1 & 63), 1, 0);
    m = MM(double, LD(double, a, i1 & 63), m, 1, 0);
    m = MM(double, m, m, 1, 1);
    for (intptr_t i5 = 0; i5 < 10; i5 += 2) {
    m = MM(double, LD(double, a, i5 & 63), m, 0, 1);
    for (intptr_t i7 = 7; i7 >= 1; i7 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i7 + 1) & 63);
    m = MM(double, m, LD(double, a, i7 & 63), 0, 0);
    ST(double, d, i7 & 63, m);
    if ((s & 31) == 5) break;
    }
    if ((s & 31) == 5) break;
    }
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    m = MM(double, LD(double, a, i1 & 63), m, 1, 1);
    ST(double, d, i1 & 63, m);
    m = MM(double, m, LD(double, a, i1 & 63), 1, 0);
    ST(double, d, i1 & 63, m);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t wl_36(const void *, void *, intptr_t);
static int64_t ref_wl_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        int m3 = v1 >= v2;
        u32 v4 = m3 ? v2 : v1;
        int m5 = v2 > v4;
        u32 v6 = m3 ? v1 : v1;
        u32 v7 = v6 ^ v4;
        int m8 = v6 <= v6;
        u32 v9 = m5 ? v6 : v4;
        acc = (int32_t)v9 < (int32_t)acc ? v9 : acc;
        ST(u32, d, i, v9);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_37(const void *, void *, intptr_t);
static int64_t ref_tl_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 1; i1 <= n; i1 += 1) {
    m = MM(double, m, LD(double, a, i1 & 63), 1, 0);
    m = MM(double, LD(double, a, i1 & 63), m, 1, 1);
    ST(u64, d, i1 & 63, s);
    for (u64 w5 = s & 255; w5 != 0; w5 >>= 1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    m = MM(double, m, LD(double, a, i1 & 63), 0, 0);
    }
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t wl_38(const void *, void *, intptr_t);
static int64_t ref_wl_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        int m3 = v1 < 1;
        u32 v4 = m3 ? v1 : v1;
        u32 v5 = v4 - v1;
        int m6 = (int32_t)v4 >= (int32_t)5;
        u32 v7 = m6 ? v1 : v1;
        u32 v8 = v7 ^ v5;
        int m9 = (int32_t)v4 <= (int32_t)0;
        u32 v10 = m6 ? v4 : v4;
        int m11 = v5 > 100;
        u32 v12 = m9 ? v5 : v2;
        ST(u32, d, i, v12);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_39(const void *, void *, intptr_t);
static int64_t ref_tl_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 1; i1 > 0; i1 += -1) {
    ST(u64, d, i1 & 63, s);
    s = s * 1000003 ^ LD(u64, a, (i1 + 3) & 63);
    }
    for (intptr_t i4 = n; i4 >= 1; i4 += -1) {
    m = MM(double, m, LD(double, a, i4 & 63), 0, 1);
    ST(double, d, i4 & 63, m);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t wl_40(const void *, void *, intptr_t);
static int64_t ref_wl_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u64 v1 = LD(u64, a, i + 0);
        u64 v2 = LD(u64, a, i + 100);
        int m3 = v1 <= v2;
        u64 v4 = m3 ? v2 : v2;
        int m5 = (int64_t)v2 > (int64_t)100;
        u64 v6 = m3 ? v4 : v1;
        int m7 = v2 < 1;
        u64 v8 = m7 ? v4 : v2;
        int m9 = v2 < v8;
        u64 v10 = m7 ? v4 : v2;
        acc = (int64_t)v10 > (int64_t)acc ? v10 : acc;
        ST(u64, d, i, v10);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_41(const void *, void *, intptr_t);
static int64_t ref_tl_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = n; i1 >= 1; i1 += -1) {
    m = MM(float, LD(float, a, i1 & 63), m, 1, 0);
    ST(float, d, i1 & 63, m);
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t wl_42(const void *, void *, intptr_t);
static int64_t ref_wl_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        double v1 = LD(double, a, i + 0);
        double v2 = LD(double, a, i + 100);
        double v3 = LD(double, a, i + 200);
        int m4 = v1 != v1;
        double v5 = m4 ? v1 : v1;
        int m6 = v1 < v5;
        double v7 = m6 ? v5 : v1;
        ST(double, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t tl_43(const void *, void *, intptr_t);
static int64_t ref_tl_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = n; i1 > 0; i1 += -2) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 2) & 63);
    m = MM(double, m, LD(double, a, i1 & 63), 0, 0);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_44(const void *, void *, intptr_t);
static int64_t ref_tl_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 4; i1 >= 1; i1 += -1) {
    m = MM(double, LD(double, a, i1 & 63), m, 0, 0);
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    for (intptr_t i5 = 0; i5 != n; i5 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i5 + 3) & 63);
    if ((s & 1) == 0) {
    ST(u64, d, i5 & 63, s);
    m = MM(double, m, LD(double, a, i5 & 63), 0, 0);
    }
    }
    }
    for (intptr_t i10 = 0; i10 < n; i10 += 3) {
    s = s * 1000003 ^ LD(u64, a, (i10 + 3) & 63);
    for (intptr_t i12 = 0; i12 < n; i12 += 3) {
    m = MM(double, LD(double, a, i12 & 63), m, 0, 0);
    for (u64 w14 = s & 255; w14 != 0; w14 >>= 1) {
    m = MM(double, LD(double, a, i12 & 63), m, 0, 1);
    s = s * 1000003 ^ LD(u64, a, (i12 + 1) & 63);
    ST(u64, d, i12 & 63, s);
    }
    }
    m = MM(double, m, LD(double, a, i10 & 63), 0, 0);
    s = s * 1000003 ^ LD(u64, a, (i10 + 3) & 63);
    s = s * 1000003 ^ LD(u64, a, (i10 + 0) & 63);
    for (intptr_t i21 = 7; i21 >= 1; i21 += -1) {
    s = s * 1000003 ^ LD(u64, a, (i21 + 2) & 63);
    if ((s & 1) == 0) {
    s = s * 1000003 ^ LD(u64, a, (i21 + 0) & 63);
    }
    s = s * 1000003 ^ LD(u64, a, (i21 + 2) & 63);
    }
    m = MM(double, m, LD(double, a, i10 & 63), 0, 1);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_45(const void *, void *, intptr_t);
static int64_t ref_tl_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    double m = 1;
    s = LD(u64, a, 0); m = LD(double, a, 0);
    for (intptr_t i1 = 1; i1 <= 4; i1 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    m = MM(double, LD(double, a, i1 & 63), m, 0, 1);
    if ((s & 1) == 0) {
    m = MM(double, LD(double, a, i1 & 63), m, 0, 1);
    s = s * 1000003 ^ LD(u64, a, (i1 + 1) & 63);
    }
    m = MM(double, m, m, 1, 1);
    }
    ST(double, d, 0, m);
    return (int64_t)s;
}
int64_t tl_46(const void *, void *, intptr_t);
static int64_t ref_tl_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1;
    float m = 1;
    s = LD(u64, a, 0); m = LD(float, a, 0);
    for (intptr_t i1 = 0; i1 != n; i1 += 1) {
    s = s * 1000003 ^ LD(u64, a, (i1 + 0) & 63);
    for (intptr_t i3 = 1; i3 <= 7; i3 += 2) {
    m = MM(float, LD(float, a, i3 & 63), m, 0, 0);
    m = MM(float, m, LD(float, a, i3 & 63), 1, 0);
    s = s * 1000003 ^ LD(u64, a, (i3 + 1) & 63);
    for (u64 w7 = s & 255; w7 != 0; w7 >>= 1) {
    m = MM(float, m, LD(float, a, i3 & 63), 1, 1);
    }
    }
    }
    ST(float, d, 0, m);
    return (int64_t)s;
}
int64_t wl_47(const void *, void *, intptr_t);
static int64_t ref_wl_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        double v1 = LD(double, a, i + 0);
        double v2 = LD(double, a, i + 100);
        int m3 = v2 <= v1;
        double v4 = m3 ? v2 : v1;
        ST(double, d, i, v4);
    }
    return (int64_t)(u64)acc;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"tl_0", tl_0, ref_tl_0},
    {"tl_1", tl_1, ref_tl_1},
    {"tl_2", tl_2, ref_tl_2},
    {"wl_3", wl_3, ref_wl_3},
    {"tl_4", tl_4, ref_tl_4},
    {"wl_5", wl_5, ref_wl_5},
    {"tl_6", tl_6, ref_tl_6},
    {"tl_7", tl_7, ref_tl_7},
    {"tl_8", tl_8, ref_tl_8},
    {"wl_9", wl_9, ref_wl_9},
    {"tl_10", tl_10, ref_tl_10},
    {"tl_11", tl_11, ref_tl_11},
    {"tl_12", tl_12, ref_tl_12},
    {"tl_13", tl_13, ref_tl_13},
    {"wl_14", wl_14, ref_wl_14},
    {"tl_15", tl_15, ref_tl_15},
    {"tl_16", tl_16, ref_tl_16},
    {"wl_17", wl_17, ref_wl_17},
    {"tl_18", tl_18, ref_tl_18},
    {"wl_19", wl_19, ref_wl_19},
    {"tl_20", tl_20, ref_tl_20},
    {"tl_21", tl_21, ref_tl_21},
    {"wl_22", wl_22, ref_wl_22},
    {"wl_23", wl_23, ref_wl_23},
    {"tl_24", tl_24, ref_tl_24},
    {"tl_25", tl_25, ref_tl_25},
    {"tl_26", tl_26, ref_tl_26},
    {"tl_27", tl_27, ref_tl_27},
    {"tl_28", tl_28, ref_tl_28},
    {"tl_29", tl_29, ref_tl_29},
    {"tl_30", tl_30, ref_tl_30},
    {"tl_31", tl_31, ref_tl_31},
    {"tl_32", tl_32, ref_tl_32},
    {"wl_33", wl_33, ref_wl_33},
    {"wl_34", wl_34, ref_wl_34},
    {"tl_35", tl_35, ref_tl_35},
    {"wl_36", wl_36, ref_wl_36},
    {"tl_37", tl_37, ref_tl_37},
    {"wl_38", wl_38, ref_wl_38},
    {"tl_39", tl_39, ref_tl_39},
    {"wl_40", wl_40, ref_wl_40},
    {"tl_41", tl_41, ref_tl_41},
    {"wl_42", wl_42, ref_wl_42},
    {"tl_43", tl_43, ref_tl_43},
    {"tl_44", tl_44, ref_tl_44},
    {"tl_45", tl_45, ref_tl_45},
    {"tl_46", tl_46, ref_tl_46},
    {"wl_47", wl_47, ref_wl_47},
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
    printf("tests_last: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
