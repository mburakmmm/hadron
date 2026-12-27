/* Reference functions and checks of nan_chains.hir (generated file). */
/* Some versions of clang decide compares next to a NaN wrongly when they optimise. */
#pragma clang optimize off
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
int64_t nnc_0(const void *, void *, intptr_t);
static int64_t ref_nnc_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)-1.0;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)-1.0;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((float)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = -k1[l];
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(v2[l] * v2[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((float)(v3[l] + k1[l]));
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v3[l] + v4[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v5[l] / v2[l]));
        float v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((float)(v6[l] - v6[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v5[l]);
        float n0[1]; memcpy(n0, v7, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_1(const void *, void *, intptr_t);
static int64_t ref_nnc_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)2.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)-1.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v1[l] + v1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] * v3[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = -v4[l];
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] * v4[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v6[l]);
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v5[l] / v4[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v6[l] + v7[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v8[l]);
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v8[l] * v7[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v7[l] + v9[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v3[l]);
        double n0[1]; memcpy(n0, v8, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_2(const void *, void *, intptr_t);
static int64_t ref_nnc_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)3.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.5;
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] - v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = v2[l] > v1[l] ? v2[l] : v1[l];
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
    }
    return 0;
}
int64_t nnc_3(const void *, void *, intptr_t);
static int64_t ref_nnc_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)3.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)-1.0;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double l20[1]; for (int l = 0; l < 1; l++) l20[l] = LD(double, a, 150 + l);
    double l21[1]; for (int l = 0; l < 1; l++) l21[l] = LD(double, a, 151 + l);
    double l22[1]; for (int l = 0; l < 1; l++) l22[l] = LD(double, a, 152 + l);
    double l23[1]; for (int l = 0; l < 1; l++) l23[l] = LD(double, a, 153 + l);
    double l24[1]; for (int l = 0; l < 1; l++) l24[l] = LD(double, a, 154 + l);
    double l25[1]; for (int l = 0; l < 1; l++) l25[l] = LD(double, a, 155 + l);
    double l26[1]; for (int l = 0; l < 1; l++) l26[l] = LD(double, a, 156 + l);
    double l27[1]; for (int l = 0; l < 1; l++) l27[l] = LD(double, a, 157 + l);
    double l28[1]; for (int l = 0; l < 1; l++) l28[l] = LD(double, a, 158 + l);
    double l29[1]; for (int l = 0; l < 1; l++) l29[l] = LD(double, a, 159 + l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((double)(v1[l] * k1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = v1[l] > k1[l] ? v1[l] : k0[l];
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v1[l] - v1[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] + l0[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v6[l] + l1[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] + l4[l]));
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v8[l] + l5[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v9[l] + l7[l]));
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v10[l] + l8[l]));
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l9[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l10[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l11[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l12[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l13[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l15[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l17[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l18[l]));
        double v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((double)(v19[l] + l19[l]));
        double v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((double)(v20[l] + l20[l]));
        double v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((double)(v21[l] + l21[l]));
        double v23[1]; for (int l = 0; l < 1; l++) v23[l] = CN((double)(v22[l] + l22[l]));
        double v24[1]; for (int l = 0; l < 1; l++) v24[l] = CN((double)(v23[l] + l24[l]));
        double v25[1]; for (int l = 0; l < 1; l++) v25[l] = CN((double)(v24[l] + l25[l]));
        double v26[1]; for (int l = 0; l < 1; l++) v26[l] = CN((double)(v25[l] + l26[l]));
        double v27[1]; for (int l = 0; l < 1; l++) v27[l] = CN((double)(v26[l] + l27[l]));
        double v28[1]; for (int l = 0; l < 1; l++) v28[l] = CN((double)(v27[l] + l28[l]));
        double v29[1]; for (int l = 0; l < 1; l++) v29[l] = CN((double)(v28[l] + l29[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v15[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v21[l]);
    }
    return 0;
}
int64_t nnc_4(const void *, void *, intptr_t);
static int64_t ref_nnc_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)1.0e30;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] / v1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] * v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v4[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v3[l]);
        double n0[1]; memcpy(n0, v3, sizeof n0);
        double n1[1]; memcpy(n1, v3, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    for (int l = 0; l < 1; l++) ST(double, d, 788 + l, c1[l]);
    return 0;
}
int64_t nnc_5(const void *, void *, intptr_t);
static int64_t ref_nnc_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)2.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.0;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((double)(k0[l] * k0[l]));
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v1[l] - k1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] * v2[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] + v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v5[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v4[l] * v2[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v4[l] + v4[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] - v3[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v8[l]);
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v8[l] + l2[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v9[l] + l3[l]));
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v10[l] + l6[l]));
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l7[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l8[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l9[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l10[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l11[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l12[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l13[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v10[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 520 + l, v16[l]);
        double n0[1]; memcpy(n0, v16, sizeof n0);
        double n1[1]; memcpy(n1, v17, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_6(const void *, void *, intptr_t);
static int64_t ref_nnc_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)2.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = k0[l] == v1[l] ? k0[l] : k0[l];
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(k1[l] + k0[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v1[l] / k0[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v4[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v5[l]);
        double n0[1]; memcpy(n0, v4, sizeof n0);
        double n1[1]; memcpy(n1, v4, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_7(const void *, void *, intptr_t);
static int64_t ref_nnc_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[2]; for (int l = 0; l < 2; l++) k0[l] = (double)3.0;
    double k1[2]; for (int l = 0; l < 2; l++) k1[l] = (double)0.5;
    for (intptr_t i = 0; i < n; i += 2) {
        double v1[2]; for (int l = 0; l < 2; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[2]; for (int l = 0; l < 2; l++) v2[l] = LD(double, a, i + 2 + l);
        for (int l = 0; l < 2; l++) ST(double, d, i + 0 + l, k1[l]);
        double v3[2]; for (int l = 0; l < 2; l++) v3[l] = CN((double)(v1[l] * k1[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 130 + l, v3[l]);
        double v4[2]; for (int l = 0; l < 2; l++) v4[l] = CN((double)(v3[l] / v2[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 260 + l, v3[l]);
        double v5[2]; for (int l = 0; l < 2; l++) v5[l] = CN((double)(v2[l] * v4[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 390 + l, v3[l]);
        double v6[2]; for (int l = 0; l < 2; l++) v6[l] = CN((double)(v5[l] - v5[l]));
        double v7[2]; for (int l = 0; l < 2; l++) v7[l] = CN((double)(v6[l] * v2[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 520 + l, v5[l]);
        for (int l = 0; l < 2; l++) ST(double, d, i + 650 + l, v7[l]);
    }
    return 0;
}
int64_t nnc_8(const void *, void *, intptr_t);
static int64_t ref_nnc_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)0.0;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)-1.0;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(float, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(k1[l] * k0[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((float)(v1[l] + v2[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v3[l]);
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v4[l] + v4[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v3[l] - v1[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v4[l]);
        float n0[1]; memcpy(n0, v6, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_9(const void *, void *, intptr_t);
static int64_t ref_nnc_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[4]; for (int l = 0; l < 4; l++) k0[l] = (float)0.0;
    float k1[4]; for (int l = 0; l < 4; l++) k1[l] = (float)1.0e30;
    float c0[4]; for (int l = 0; l < 4; l++) c0[l] = LD(float, d, l);
    float c1[4]; for (int l = 0; l < 4; l++) c1[l] = CN((float)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 4) {
        float v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(float, a, i + 4 + l);
        float v3[4]; for (int l = 0; l < 4; l++) v3[l] = CN((float)(v1[l] * v2[l]));
        float v4[4]; for (int l = 0; l < 4; l++) v4[l] = CN((float)(v3[l] * k1[l]));
        float v5[4]; for (int l = 0; l < 4; l++) v5[l] = CN((float)(v2[l] * v3[l]));
        for (int l = 0; l < 4; l++) ST(float, d, i + 0 + l, v5[l]);
        for (int l = 0; l < 4; l++) ST(float, d, i + 130 + l, v3[l]);
        float n0[4]; memcpy(n0, v3, sizeof n0);
        float n1[4]; memcpy(n1, v3, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    return 0;
}
int64_t nnc_10(const void *, void *, intptr_t);
static int64_t ref_nnc_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[2]; for (int l = 0; l < 2; l++) k0[l] = (double)0.0;
    double k1[2]; for (int l = 0; l < 2; l++) k1[l] = (double)1.0e30;
    double c0[2]; for (int l = 0; l < 2; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 2) {
        double v1[2]; for (int l = 0; l < 2; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[2]; for (int l = 0; l < 2; l++) v2[l] = CN((double)(k1[l] - k1[l]));
        double v3[2]; for (int l = 0; l < 2; l++) v3[l] = CN((double)(v1[l] + v1[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 0 + l, v2[l]);
        for (int l = 0; l < 2; l++) ST(double, d, i + 130 + l, v2[l]);
        for (int l = 0; l < 2; l++) ST(double, d, i + 260 + l, v3[l]);
        double n0[2]; memcpy(n0, v2, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_11(const void *, void *, intptr_t);
static int64_t ref_nnc_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)3.0;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)0.0;
    float l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(float, a, 130 + l);
    float l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(float, a, 131 + l);
    float l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(float, a, 132 + l);
    float l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(float, a, 133 + l);
    float l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(float, a, 134 + l);
    float l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(float, a, 135 + l);
    float l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(float, a, 136 + l);
    float l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(float, a, 137 + l);
    float l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(float, a, 138 + l);
    float l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(float, a, 139 + l);
    float l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(float, a, 140 + l);
    float l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(float, a, 141 + l);
    float l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(float, a, 142 + l);
    float l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(float, a, 143 + l);
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((float)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(v1[l] * k0[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((float)(v3[l] + k0[l]));
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = -v2[l];
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v4[l] - v1[l]));
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = v6[l] > v4[l] ? v6[l] : v4[l];
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v3[l]);
        float v9[1]; for (int l = 0; l < 1; l++) v9[l] = -v5[l];
        float v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((float)(v9[l] + l2[l]));
        float v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((float)(v10[l] + l3[l]));
        float v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((float)(v11[l] + l4[l]));
        float v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((float)(v12[l] + l5[l]));
        float v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((float)(v13[l] + l6[l]));
        float v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((float)(v14[l] + l7[l]));
        float v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((float)(v15[l] + l8[l]));
        float v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((float)(v16[l] + l9[l]));
        float v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((float)(v17[l] + l10[l]));
        float v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((float)(v18[l] + l11[l]));
        float v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((float)(v19[l] + l12[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v16[l]);
        float n0[1]; memcpy(n0, v19, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_12(const void *, void *, intptr_t);
static int64_t ref_nnc_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)1.0e30;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.5;
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] + v1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] * k1[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = -v2[l];
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v4[l] + v3[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v4[l] * v4[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v4[l]);
    }
    return 0;
}
int64_t nnc_13(const void *, void *, intptr_t);
static int64_t ref_nnc_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.5;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)2.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((double)(k1[l] * k1[l]));
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v1[l] + v1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = -v1[l];
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] * v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v2[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v5[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 520 + l, v3[l]);
        double n0[1]; memcpy(n0, v3, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_14(const void *, void *, intptr_t);
static int64_t ref_nnc_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[4]; for (int l = 0; l < 4; l++) k0[l] = (float)0.0;
    float k1[4]; for (int l = 0; l < 4; l++) k1[l] = (float)3.0;
    float c0[4]; for (int l = 0; l < 4; l++) c0[l] = LD(float, d, l);
    for (intptr_t i = 0; i < n; i += 4) {
        float v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(float, a, i + 0 + l);
        for (int l = 0; l < 4; l++) ST(float, d, i + 0 + l, v1[l]);
        float v2[4]; for (int l = 0; l < 4; l++) v2[l] = CN((float)(k0[l] * v1[l]));
        for (int l = 0; l < 4; l++) ST(float, d, i + 130 + l, v2[l]);
        for (int l = 0; l < 4; l++) ST(float, d, i + 260 + l, v2[l]);
        float v3[4]; for (int l = 0; l < 4; l++) v3[l] = CN((float)(v1[l] - k0[l]));
        for (int l = 0; l < 4; l++) ST(float, d, i + 390 + l, v3[l]);
        for (int l = 0; l < 4; l++) ST(float, d, i + 520 + l, v2[l]);
        float n0[4]; memcpy(n0, v3, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_15(const void *, void *, intptr_t);
static int64_t ref_nnc_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v2[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, k1[l]);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] - k1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] + k0[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = v4[l] == k1[l] ? v4[l] : v2[l];
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v3[l] + v1[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] * v3[l]));
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v7[l] / v8[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v8[l] - v8[l]));
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v8[l] * v8[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v9[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v7[l]);
        double n0[1]; memcpy(n0, v9, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_16(const void *, void *, intptr_t);
static int64_t ref_nnc_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)0.5;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)3.0;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((float)(k0[l] + k0[l]));
    float c1[1]; for (int l = 0; l < 1; l++) c1[l] = LD(float, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((float)(v1[l] + c1[l]));
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(v2[l] / c1[l]));
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = v3[l] < v2[l] ? v3[l] : v1[l];
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v5[l] / v3[l]));
        float v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((float)(v3[l] + v2[l]));
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((float)(v6[l] + v7[l]));
        float v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((float)(v8[l] / v7[l]));
        float v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((float)(v8[l] / v8[l]));
        float v12[1]; for (int l = 0; l < 1; l++) v12[l] = v8[l] > v7[l] ? v8[l] : v7[l];
        float v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((float)(v10[l] * v9[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v7[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v3[l]);
        float n0[1]; memcpy(n0, v9, sizeof n0);
        float n1[1]; memcpy(n1, v9, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_17(const void *, void *, intptr_t);
static int64_t ref_nnc_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)1.0e30;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] - c0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] / k0[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] * v3[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v4[l]);
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] * v2[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v4[l] - v6[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] / v4[l]));
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v7[l] - v7[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = -v7[l];
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = -v8[l];
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l0[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l1[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l2[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l3[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l4[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l5[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l6[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l7[l]));
        double v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((double)(v19[l] + l8[l]));
        double v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((double)(v20[l] + l9[l]));
        double v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((double)(v21[l] + l10[l]));
        double v23[1]; for (int l = 0; l < 1; l++) v23[l] = CN((double)(v22[l] + l12[l]));
        double v24[1]; for (int l = 0; l < 1; l++) v24[l] = CN((double)(v23[l] + l13[l]));
        double v25[1]; for (int l = 0; l < 1; l++) v25[l] = CN((double)(v24[l] + l15[l]));
        double v26[1]; for (int l = 0; l < 1; l++) v26[l] = CN((double)(v25[l] + l16[l]));
        double v27[1]; for (int l = 0; l < 1; l++) v27[l] = CN((double)(v26[l] + l17[l]));
        double v28[1]; for (int l = 0; l < 1; l++) v28[l] = CN((double)(v27[l] + l19[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v16[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v19[l]);
        double n0[1]; memcpy(n0, v26, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_18(const void *, void *, intptr_t);
static int64_t ref_nnc_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.5;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)-1.0;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double l20[1]; for (int l = 0; l < 1; l++) l20[l] = LD(double, a, 150 + l);
    double l21[1]; for (int l = 0; l < 1; l++) l21[l] = LD(double, a, 151 + l);
    double l22[1]; for (int l = 0; l < 1; l++) l22[l] = LD(double, a, 152 + l);
    double l23[1]; for (int l = 0; l < 1; l++) l23[l] = LD(double, a, 153 + l);
    double l24[1]; for (int l = 0; l < 1; l++) l24[l] = LD(double, a, 154 + l);
    double l25[1]; for (int l = 0; l < 1; l++) l25[l] = LD(double, a, 155 + l);
    double l26[1]; for (int l = 0; l < 1; l++) l26[l] = LD(double, a, 156 + l);
    double l27[1]; for (int l = 0; l < 1; l++) l27[l] = LD(double, a, 157 + l);
    double l28[1]; for (int l = 0; l < 1; l++) l28[l] = LD(double, a, 158 + l);
    double l29[1]; for (int l = 0; l < 1; l++) l29[l] = LD(double, a, 159 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = k1[l] < v1[l] ? k1[l] : v2[l];
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] + k1[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v2[l] - v2[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = -v5[l];
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v5[l] - v2[l]));
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v8[l] + v4[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v9[l] + v9[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v10[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v8[l]);
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = v10[l] == v7[l] ? v10[l] : v9[l];
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l0[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l1[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l3[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l5[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l6[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l7[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l8[l]));
        double v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((double)(v19[l] + l9[l]));
        double v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((double)(v20[l] + l10[l]));
        double v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((double)(v21[l] + l11[l]));
        double v23[1]; for (int l = 0; l < 1; l++) v23[l] = CN((double)(v22[l] + l12[l]));
        double v24[1]; for (int l = 0; l < 1; l++) v24[l] = CN((double)(v23[l] + l13[l]));
        double v25[1]; for (int l = 0; l < 1; l++) v25[l] = CN((double)(v24[l] + l14[l]));
        double v26[1]; for (int l = 0; l < 1; l++) v26[l] = CN((double)(v25[l] + l16[l]));
        double v27[1]; for (int l = 0; l < 1; l++) v27[l] = CN((double)(v26[l] + l17[l]));
        double v28[1]; for (int l = 0; l < 1; l++) v28[l] = CN((double)(v27[l] + l18[l]));
        double v29[1]; for (int l = 0; l < 1; l++) v29[l] = CN((double)(v28[l] + l19[l]));
        double v30[1]; for (int l = 0; l < 1; l++) v30[l] = CN((double)(v29[l] + l20[l]));
        double v31[1]; for (int l = 0; l < 1; l++) v31[l] = CN((double)(v30[l] + l21[l]));
        double v32[1]; for (int l = 0; l < 1; l++) v32[l] = CN((double)(v31[l] + l22[l]));
        double v33[1]; for (int l = 0; l < 1; l++) v33[l] = CN((double)(v32[l] + l23[l]));
        double v34[1]; for (int l = 0; l < 1; l++) v34[l] = CN((double)(v33[l] + l24[l]));
        double v35[1]; for (int l = 0; l < 1; l++) v35[l] = CN((double)(v34[l] + l27[l]));
        double v36[1]; for (int l = 0; l < 1; l++) v36[l] = CN((double)(v35[l] + l28[l]));
        double v37[1]; for (int l = 0; l < 1; l++) v37[l] = CN((double)(v36[l] + l29[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v8[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v15[l]);
        double n0[1]; memcpy(n0, v36, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_19(const void *, void *, intptr_t);
static int64_t ref_nnc_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.5;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, k1[l]);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v1[l] * k1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] + v3[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v3[l] / v4[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] + v2[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = v5[l] < v4[l] ? v5[l] : v5[l];
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v6[l] / v4[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v9[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v5[l]);
        double n0[1]; memcpy(n0, v9, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_20(const void *, void *, intptr_t);
static int64_t ref_nnc_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)1.0e30;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)2.0;
    float l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(float, a, 130 + l);
    float l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(float, a, 131 + l);
    float l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(float, a, 132 + l);
    float l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(float, a, 133 + l);
    float l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(float, a, 134 + l);
    float l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(float, a, 135 + l);
    float l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(float, a, 136 + l);
    float l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(float, a, 137 + l);
    float l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(float, a, 138 + l);
    float l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(float, a, 139 + l);
    float l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(float, a, 140 + l);
    float l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(float, a, 141 + l);
    float l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(float, a, 142 + l);
    float l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(float, a, 143 + l);
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((float)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(v1[l] * c0[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v3[l]);
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = v2[l] == k0[l] ? v2[l] : v2[l];
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v3[l]);
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v2[l] - v3[l]));
        float v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((float)(v6[l] * v3[l]));
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((float)(v7[l] * v7[l]));
        float v10[1]; for (int l = 0; l < 1; l++) v10[l] = v6[l] == v6[l] ? v6[l] : v6[l];
        float v11[1]; for (int l = 0; l < 1; l++) v11[l] = -v7[l];
        float v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((float)(v11[l] + v7[l]));
        float v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((float)(v12[l] + l0[l]));
        float v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((float)(v13[l] + l1[l]));
        float v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((float)(v14[l] + l2[l]));
        float v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((float)(v15[l] + l3[l]));
        float v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((float)(v16[l] + l4[l]));
        float v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((float)(v17[l] + l6[l]));
        float v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((float)(v18[l] + l7[l]));
        float v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((float)(v19[l] + l8[l]));
        float v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((float)(v20[l] + l9[l]));
        float v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((float)(v21[l] + l10[l]));
        float v23[1]; for (int l = 0; l < 1; l++) v23[l] = CN((float)(v22[l] + l11[l]));
        float v24[1]; for (int l = 0; l < 1; l++) v24[l] = CN((float)(v23[l] + l12[l]));
        float v25[1]; for (int l = 0; l < 1; l++) v25[l] = CN((float)(v24[l] + l13[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v14[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 390 + l, v21[l]);
        float n0[1]; memcpy(n0, v25, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_21(const void *, void *, intptr_t);
static int64_t ref_nnc_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)3.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v1[l] - v1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] * v1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v2[l] - v3[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v4[l] * v5[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v6[l]);
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v6[l] / v3[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v5[l] + v6[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 520 + l, v8[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 650 + l, v3[l]);
    }
    return 0;
}
int64_t nnc_22(const void *, void *, intptr_t);
static int64_t ref_nnc_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[2]; for (int l = 0; l < 2; l++) k0[l] = (double)-1.0;
    double k1[2]; for (int l = 0; l < 2; l++) k1[l] = (double)-1.0;
    for (intptr_t i = 0; i < n; i += 2) {
        double v1[2]; for (int l = 0; l < 2; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[2]; for (int l = 0; l < 2; l++) v2[l] = LD(double, a, i + 2 + l);
        double v3[2]; for (int l = 0; l < 2; l++) v3[l] = CN((double)(k1[l] + k1[l]));
        double v4[2]; for (int l = 0; l < 2; l++) v4[l] = CN((double)(v1[l] - k0[l]));
        double v5[2]; for (int l = 0; l < 2; l++) v5[l] = CN((double)(v2[l] * v1[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 0 + l, v3[l]);
        for (int l = 0; l < 2; l++) ST(double, d, i + 130 + l, v4[l]);
    }
    return 0;
}
int64_t nnc_23(const void *, void *, intptr_t);
static int64_t ref_nnc_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)3.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)2.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, k1[l]);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] - k1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] - v1[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v2[l] * v1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v4[l]);
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v4[l] * v5[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v5[l] - v3[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] + v6[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = v7[l] < v8[l] ? v7[l] : v7[l];
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v7[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 520 + l, v6[l]);
        double n0[1]; memcpy(n0, v6, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_24(const void *, void *, intptr_t);
static int64_t ref_nnc_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)-1.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((double)(v1[l] * c0[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v2[l]);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] * c0[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v2[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v3[l]);
        double n0[1]; memcpy(n0, v2, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_25(const void *, void *, intptr_t);
static int64_t ref_nnc_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)1.0e30;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v1[l]);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v1[l] + k1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] * k0[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] + l0[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] + l1[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v6[l] + l2[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] + l4[l]));
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v8[l] + l5[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v9[l] + l6[l]));
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v10[l] + l8[l]));
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l10[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l11[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l12[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l13[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l14[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l15[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l16[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l17[l]));
        double v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((double)(v19[l] + l18[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v16[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v3[l]);
        double n0[1]; memcpy(n0, v20, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_26(const void *, void *, intptr_t);
static int64_t ref_nnc_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)1.0e30;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.5;
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] / k0[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = v3[l] == k1[l] ? v3[l] : k1[l];
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v2[l] * v3[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = v6[l] < v1[l] ? v6[l] : v5[l];
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v5[l] + v5[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v9[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v6[l]);
    }
    return 0;
}
int64_t nnc_27(const void *, void *, intptr_t);
static int64_t ref_nnc_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)2.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)2.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] - k0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] - v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v4[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v3[l]);
        double n0[1]; memcpy(n0, v4, sizeof n0);
        double n1[1]; memcpy(n1, v3, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_28(const void *, void *, intptr_t);
static int64_t ref_nnc_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)-1.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] * k0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] / v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v4[l]);
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] / v4[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = v4[l] > v2[l] ? v4[l] : v2[l];
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v4[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v3[l]);
        double n0[1]; memcpy(n0, v4, sizeof n0);
        double n1[1]; memcpy(n1, v4, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    return 0;
}
int64_t nnc_29(const void *, void *, intptr_t);
static int64_t ref_nnc_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)0.5;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)2.0;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((float)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = v2[l] < v1[l] ? v2[l] : v2[l];
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v4[l] * k1[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v4[l] - v1[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v5[l]);
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = v5[l] == v1[l] ? v5[l] : v5[l];
        float v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((float)(v5[l] / v4[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v9[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v9[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 390 + l, v6[l]);
        float n0[1]; memcpy(n0, v6, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_30(const void *, void *, intptr_t);
static int64_t ref_nnc_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)2.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)1.0e30;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v1[l] + c0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v1[l] - v3[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] + v4[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v3[l] * v4[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v5[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v4[l]);
        double n0[1]; memcpy(n0, v5, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_31(const void *, void *, intptr_t);
static int64_t ref_nnc_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.5;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] + k0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v1[l] * k1[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] / v1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v5[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
        double n0[1]; memcpy(n0, v3, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_32(const void *, void *, intptr_t);
static int64_t ref_nnc_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] - k0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] / k1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v4[l]);
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] - v2[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] / v5[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v5[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 520 + l, v4[l]);
        double n0[1]; memcpy(n0, v5, sizeof n0);
        double n1[1]; memcpy(n1, v6, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_33(const void *, void *, intptr_t);
static int64_t ref_nnc_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)0.5;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)2.0;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(float, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((float)(k1[l] * c0[l]));
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(v1[l] - v1[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((float)(v3[l] * k1[l]));
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v4[l] + k1[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v3[l] - v1[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v4[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v6[l]);
        float n0[1]; memcpy(n0, v4, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_34(const void *, void *, intptr_t);
static int64_t ref_nnc_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)-1.0;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)0.5;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(float, d, l);
    float c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((float)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, k1[l]);
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(k1[l] + k0[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = -v2[l];
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v2[l] / v4[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v3[l] - v2[l]));
        float v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((float)(v5[l] * v5[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v5[l]);
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((float)(v6[l] - v4[l]));
        float v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((float)(v8[l] * v7[l]));
        float v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((float)(v8[l] - v6[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v8[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 390 + l, v5[l]);
        float n0[1]; memcpy(n0, v9, sizeof n0);
        float n1[1]; memcpy(n1, v10, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    for (int l = 0; l < 1; l++) ST(float, d, 788 + l, c1[l]);
    return 0;
}
int64_t nnc_35(const void *, void *, intptr_t);
static int64_t ref_nnc_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[2]; for (int l = 0; l < 2; l++) k0[l] = (double)0.0;
    double k1[2]; for (int l = 0; l < 2; l++) k1[l] = (double)3.0;
    double c0[2]; for (int l = 0; l < 2; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 2) {
        double v1[2]; for (int l = 0; l < 2; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[2]; for (int l = 0; l < 2; l++) v2[l] = -k1[l];
        double v3[2]; for (int l = 0; l < 2; l++) v3[l] = CN((double)(v2[l] + v1[l]));
        double v4[2]; for (int l = 0; l < 2; l++) v4[l] = -v3[l];
        double v5[2]; for (int l = 0; l < 2; l++) v5[l] = CN((double)(v4[l] * v3[l]));
        double v6[2]; for (int l = 0; l < 2; l++) v6[l] = CN((double)(v4[l] * v1[l]));
        double v7[2]; for (int l = 0; l < 2; l++) v7[l] = -v6[l];
        double v8[2]; for (int l = 0; l < 2; l++) v8[l] = CN((double)(v7[l] * v6[l]));
        double v9[2]; for (int l = 0; l < 2; l++) v9[l] = CN((double)(v8[l] - v7[l]));
        double v10[2]; for (int l = 0; l < 2; l++) v10[l] = CN((double)(v9[l] * v7[l]));
        double v11[2]; for (int l = 0; l < 2; l++) v11[l] = CN((double)(v8[l] - v10[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 0 + l, v10[l]);
        for (int l = 0; l < 2; l++) ST(double, d, i + 130 + l, v6[l]);
        double n0[2]; memcpy(n0, v11, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_36(const void *, void *, intptr_t);
static int64_t ref_nnc_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)2.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] * k0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = -v2[l];
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v2[l] - v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v5[l]);
        double n0[1]; memcpy(n0, v3, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_37(const void *, void *, intptr_t);
static int64_t ref_nnc_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.5;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)1.0e30;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double l20[1]; for (int l = 0; l < 1; l++) l20[l] = LD(double, a, 150 + l);
    double l21[1]; for (int l = 0; l < 1; l++) l21[l] = LD(double, a, 151 + l);
    double l22[1]; for (int l = 0; l < 1; l++) l22[l] = LD(double, a, 152 + l);
    double l23[1]; for (int l = 0; l < 1; l++) l23[l] = LD(double, a, 153 + l);
    double l24[1]; for (int l = 0; l < 1; l++) l24[l] = LD(double, a, 154 + l);
    double l25[1]; for (int l = 0; l < 1; l++) l25[l] = LD(double, a, 155 + l);
    double l26[1]; for (int l = 0; l < 1; l++) l26[l] = LD(double, a, 156 + l);
    double l27[1]; for (int l = 0; l < 1; l++) l27[l] = LD(double, a, 157 + l);
    double l28[1]; for (int l = 0; l < 1; l++) l28[l] = LD(double, a, 158 + l);
    double l29[1]; for (int l = 0; l < 1; l++) l29[l] = LD(double, a, 159 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((double)(k1[l] - c1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = v2[l] > v1[l] ? v2[l] : v2[l];
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] * k0[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] + v2[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = v4[l] > v6[l] ? v4[l] : v5[l];
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v5[l] - v8[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v6[l] * v5[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v9[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v6[l]);
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v9[l] + v10[l]));
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l1[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l2[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l3[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l4[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l5[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l6[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l7[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l8[l]));
        double v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((double)(v19[l] + l9[l]));
        double v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((double)(v20[l] + l11[l]));
        double v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((double)(v21[l] + l12[l]));
        double v23[1]; for (int l = 0; l < 1; l++) v23[l] = CN((double)(v22[l] + l13[l]));
        double v24[1]; for (int l = 0; l < 1; l++) v24[l] = CN((double)(v23[l] + l14[l]));
        double v25[1]; for (int l = 0; l < 1; l++) v25[l] = CN((double)(v24[l] + l15[l]));
        double v26[1]; for (int l = 0; l < 1; l++) v26[l] = CN((double)(v25[l] + l16[l]));
        double v27[1]; for (int l = 0; l < 1; l++) v27[l] = CN((double)(v26[l] + l19[l]));
        double v28[1]; for (int l = 0; l < 1; l++) v28[l] = CN((double)(v27[l] + l20[l]));
        double v29[1]; for (int l = 0; l < 1; l++) v29[l] = CN((double)(v28[l] + l21[l]));
        double v30[1]; for (int l = 0; l < 1; l++) v30[l] = CN((double)(v29[l] + l22[l]));
        double v31[1]; for (int l = 0; l < 1; l++) v31[l] = CN((double)(v30[l] + l23[l]));
        double v32[1]; for (int l = 0; l < 1; l++) v32[l] = CN((double)(v31[l] + l24[l]));
        double v33[1]; for (int l = 0; l < 1; l++) v33[l] = CN((double)(v32[l] + l25[l]));
        double v34[1]; for (int l = 0; l < 1; l++) v34[l] = CN((double)(v33[l] + l26[l]));
        double v35[1]; for (int l = 0; l < 1; l++) v35[l] = CN((double)(v34[l] + l27[l]));
        double v36[1]; for (int l = 0; l < 1; l++) v36[l] = CN((double)(v35[l] + l28[l]));
        double v37[1]; for (int l = 0; l < 1; l++) v37[l] = CN((double)(v36[l] + l29[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v15[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v31[l]);
        double n0[1]; memcpy(n0, v35, sizeof n0);
        double n1[1]; memcpy(n1, v37, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_38(const void *, void *, intptr_t);
static int64_t ref_nnc_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)3.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)-1.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, k0[l]);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((double)(k1[l] - k0[l]));
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] - v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v2[l]);
        double n0[1]; memcpy(n0, v3, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_39(const void *, void *, intptr_t);
static int64_t ref_nnc_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)1.0e30;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)-1.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] - k0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = -v3[l];
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v2[l] + v1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v5[l]);
        double n0[1]; memcpy(n0, v3, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_40(const void *, void *, intptr_t);
static int64_t ref_nnc_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)3.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)-1.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((double)(k1[l] + k0[l]));
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] + v2[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] - v3[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v3[l] - v1[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v4[l] - v1[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v6[l] - v4[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v5[l] * v3[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v8[l]);
        double n0[1]; memcpy(n0, v6, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_41(const void *, void *, intptr_t);
static int64_t ref_nnc_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.5;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)-1.0;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v1[l] + v2[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v2[l] + v1[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v3[l] * v2[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v3[l] + v4[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = -v6[l];
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v6[l] * v4[l]));
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v8[l] + v7[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v9[l] + v5[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v8[l]);
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v9[l] + v9[l]));
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l0[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l1[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l2[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l3[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l4[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l5[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l6[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l7[l]));
        double v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((double)(v19[l] + l9[l]));
        double v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((double)(v20[l] + l10[l]));
        double v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((double)(v21[l] + l11[l]));
        double v23[1]; for (int l = 0; l < 1; l++) v23[l] = CN((double)(v22[l] + l12[l]));
        double v24[1]; for (int l = 0; l < 1; l++) v24[l] = CN((double)(v23[l] + l13[l]));
        double v25[1]; for (int l = 0; l < 1; l++) v25[l] = CN((double)(v24[l] + l15[l]));
        double v26[1]; for (int l = 0; l < 1; l++) v26[l] = CN((double)(v25[l] + l16[l]));
        double v27[1]; for (int l = 0; l < 1; l++) v27[l] = CN((double)(v26[l] + l17[l]));
        double v28[1]; for (int l = 0; l < 1; l++) v28[l] = CN((double)(v27[l] + l18[l]));
        double v29[1]; for (int l = 0; l < 1; l++) v29[l] = CN((double)(v28[l] + l19[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v28[l]);
        double n0[1]; memcpy(n0, v29, sizeof n0);
        double n1[1]; memcpy(n1, v27, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    for (int l = 0; l < 1; l++) ST(double, d, 788 + l, c1[l]);
    return 0;
}
int64_t nnc_42(const void *, void *, intptr_t);
static int64_t ref_nnc_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)1.0e30;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)0.0;
    float l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(float, a, 130 + l);
    float l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(float, a, 131 + l);
    float l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(float, a, 132 + l);
    float l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(float, a, 133 + l);
    float l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(float, a, 134 + l);
    float l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(float, a, 135 + l);
    float l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(float, a, 136 + l);
    float l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(float, a, 137 + l);
    float l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(float, a, 138 + l);
    float l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(float, a, 139 + l);
    float l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(float, a, 140 + l);
    float l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(float, a, 141 + l);
    float l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(float, a, 142 + l);
    float l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(float, a, 143 + l);
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v1[l]);
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(k1[l] + k0[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((float)(v2[l] + k1[l]));
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v4[l] - k1[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v5[l] * v5[l]));
        float v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((float)(v4[l] / v2[l]));
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((float)(v5[l] * v3[l]));
        float v10[1]; for (int l = 0; l < 1; l++) v10[l] = v7[l] < v4[l] ? v7[l] : v8[l];
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v7[l]);
        float v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((float)(v7[l] / v10[l]));
        float v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((float)(v11[l] + l0[l]));
        float v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((float)(v12[l] + l1[l]));
        float v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((float)(v13[l] + l2[l]));
        float v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((float)(v14[l] + l3[l]));
        float v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((float)(v15[l] + l4[l]));
        float v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((float)(v16[l] + l5[l]));
        float v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((float)(v17[l] + l6[l]));
        float v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((float)(v18[l] + l7[l]));
        float v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((float)(v19[l] + l8[l]));
        float v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((float)(v20[l] + l10[l]));
        float v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((float)(v21[l] + l11[l]));
        float v23[1]; for (int l = 0; l < 1; l++) v23[l] = CN((float)(v22[l] + l12[l]));
        float v24[1]; for (int l = 0; l < 1; l++) v24[l] = CN((float)(v23[l] + l13[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v21[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 390 + l, v6[l]);
    }
    return 0;
}
int64_t nnc_43(const void *, void *, intptr_t);
static int64_t ref_nnc_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)3.0;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)0.0;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(float, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(k1[l] - v1[l]));
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = v3[l] < v1[l] ? v3[l] : v1[l];
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v2[l] + v1[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v3[l]);
        float n0[1]; memcpy(n0, v3, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_44(const void *, void *, intptr_t);
static int64_t ref_nnc_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)1.0e30;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)-1.0;
    float l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(float, a, 130 + l);
    float l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(float, a, 131 + l);
    float l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(float, a, 132 + l);
    float l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(float, a, 133 + l);
    float l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(float, a, 134 + l);
    float l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(float, a, 135 + l);
    float l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(float, a, 136 + l);
    float l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(float, a, 137 + l);
    float l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(float, a, 138 + l);
    float l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(float, a, 139 + l);
    float l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(float, a, 140 + l);
    float l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(float, a, 141 + l);
    float l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(float, a, 142 + l);
    float l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(float, a, 143 + l);
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(float, d, l);
    float c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((float)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, k0[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, k1[l]);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((float)(k1[l] - k1[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = v1[l] == c1[l] ? v1[l] : v1[l];
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v4[l] * v1[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v2[l] - v5[l]));
        float v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((float)(v4[l] + v6[l]));
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((float)(v7[l] + l1[l]));
        float v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((float)(v8[l] + l2[l]));
        float v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((float)(v9[l] + l3[l]));
        float v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((float)(v10[l] + l5[l]));
        float v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((float)(v11[l] + l6[l]));
        float v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((float)(v12[l] + l7[l]));
        float v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((float)(v13[l] + l8[l]));
        float v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((float)(v14[l] + l9[l]));
        float v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((float)(v15[l] + l10[l]));
        float v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((float)(v16[l] + l11[l]));
        float v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((float)(v17[l] + l12[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v9[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 390 + l, v17[l]);
        float n0[1]; memcpy(n0, v16, sizeof n0);
        float n1[1]; memcpy(n1, v16, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    for (int l = 0; l < 1; l++) ST(float, d, 788 + l, c1[l]);
    return 0;
}
int64_t nnc_45(const void *, void *, intptr_t);
static int64_t ref_nnc_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[2]; for (int l = 0; l < 2; l++) k0[l] = (double)1.0e30;
    double k1[2]; for (int l = 0; l < 2; l++) k1[l] = (double)2.0;
    double c0[2]; for (int l = 0; l < 2; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 2) {
        double v1[2]; for (int l = 0; l < 2; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[2]; for (int l = 0; l < 2; l++) v2[l] = LD(double, a, i + 2 + l);
        for (int l = 0; l < 2; l++) ST(double, d, i + 0 + l, v2[l]);
        double v3[2]; for (int l = 0; l < 2; l++) v3[l] = -v1[l];
        double v4[2]; for (int l = 0; l < 2; l++) v4[l] = CN((double)(v1[l] * k0[l]));
        double v5[2]; for (int l = 0; l < 2; l++) v5[l] = -v2[l];
        for (int l = 0; l < 2; l++) ST(double, d, i + 130 + l, v4[l]);
        double v6[2]; for (int l = 0; l < 2; l++) v6[l] = CN((double)(v3[l] - v2[l]));
        double v7[2]; for (int l = 0; l < 2; l++) v7[l] = CN((double)(v5[l] - v6[l]));
        double v8[2]; for (int l = 0; l < 2; l++) v8[l] = CN((double)(v5[l] / v5[l]));
        double v9[2]; for (int l = 0; l < 2; l++) v9[l] = CN((double)(v6[l] / v5[l]));
        double v10[2]; for (int l = 0; l < 2; l++) v10[l] = CN((double)(v9[l] + v6[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 260 + l, v4[l]);
        for (int l = 0; l < 2; l++) ST(double, d, i + 390 + l, v6[l]);
        double n0[2]; memcpy(n0, v9, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 2; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_46(const void *, void *, intptr_t);
static int64_t ref_nnc_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)2.0;
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] + v1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v3[l]);
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] * v2[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = v2[l] == v4[l] ? v2[l] : v3[l];
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v6[l] / v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v4[l]);
    }
    return 0;
}
int64_t nnc_47(const void *, void *, intptr_t);
static int64_t ref_nnc_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)2.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, k1[l]);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(k1[l] * v1[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v1[l] / v2[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v3[l] * k1[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v4[l] * v4[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v4[l]);
        double n0[1]; memcpy(n0, v4, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_48(const void *, void *, intptr_t);
static int64_t ref_nnc_48(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[4]; for (int l = 0; l < 4; l++) k0[l] = (float)2.0;
    float k1[4]; for (int l = 0; l < 4; l++) k1[l] = (float)0.0;
    float c0[4]; for (int l = 0; l < 4; l++) c0[l] = CN((float)(k0[l] + k0[l]));
    float c1[4]; for (int l = 0; l < 4; l++) c1[l] = CN((float)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 4) {
        float v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(float, a, i + 4 + l);
        float v3[4]; for (int l = 0; l < 4; l++) v3[l] = CN((float)(v2[l] + c1[l]));
        float v4[4]; for (int l = 0; l < 4; l++) v4[l] = CN((float)(v3[l] + k1[l]));
        float v5[4]; for (int l = 0; l < 4; l++) v5[l] = CN((float)(v3[l] - v3[l]));
        float v6[4]; for (int l = 0; l < 4; l++) v6[l] = CN((float)(v3[l] * v1[l]));
        float v7[4]; for (int l = 0; l < 4; l++) v7[l] = CN((float)(v5[l] + v5[l]));
        float v8[4]; for (int l = 0; l < 4; l++) v8[l] = CN((float)(v7[l] - v6[l]));
        float v9[4]; for (int l = 0; l < 4; l++) v9[l] = CN((float)(v6[l] / v5[l]));
        for (int l = 0; l < 4; l++) ST(float, d, i + 0 + l, v8[l]);
        for (int l = 0; l < 4; l++) ST(float, d, i + 130 + l, v5[l]);
        float n0[4]; memcpy(n0, v7, sizeof n0);
        float n1[4]; memcpy(n1, v9, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 4; l++) ST(float, d, 788 + l, c1[l]);
    return 0;
}
int64_t nnc_49(const void *, void *, intptr_t);
static int64_t ref_nnc_49(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.5;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.0;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, k1[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, k1[l]);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = -k1[l];
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] + l0[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] + l1[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] + l2[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v6[l] + l3[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] + l4[l]));
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v8[l] + l5[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v9[l] + l6[l]));
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v10[l] + l7[l]));
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l8[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l9[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l11[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l12[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l13[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l16[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l17[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l19[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v16[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v6[l]);
        double n0[1]; memcpy(n0, v18, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_50(const void *, void *, intptr_t);
static int64_t ref_nnc_50(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)2.0;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)0.0;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(float, d, l);
    float c1[1]; for (int l = 0; l < 1; l++) c1[l] = LD(float, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = CN((float)(k0[l] - k1[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = k1[l] < k1[l] ? k1[l] : v2[l];
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = -v4[l];
        float v7[1]; for (int l = 0; l < 1; l++) v7[l] = v2[l] > v1[l] ? v2[l] : v1[l];
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((float)(v7[l] + v1[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v8[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v2[l]);
        float n0[1]; memcpy(n0, v2, sizeof n0);
        float n1[1]; memcpy(n1, v8, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    return 0;
}
int64_t nnc_51(const void *, void *, intptr_t);
static int64_t ref_nnc_51(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)-1.0;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)0.0;
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v2[l]);
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(v2[l] + v2[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((float)(v2[l] + k1[l]));
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v4[l] * v2[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((float)(v4[l] - v3[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v4[l]);
    }
    return 0;
}
int64_t nnc_52(const void *, void *, intptr_t);
static int64_t ref_nnc_52(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)3.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)2.0;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] * k0[l]));
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v1[l] / v3[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v3[l] + k1[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = v4[l] > v1[l] ? v4[l] : v5[l];
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] * v7[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v8[l]);
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v5[l] + v7[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v9[l] + l0[l]));
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v10[l] + l1[l]));
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l2[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l3[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l4[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l7[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l10[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l11[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l12[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l13[l]));
        double v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((double)(v19[l] + l16[l]));
        double v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((double)(v20[l] + l17[l]));
        double v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((double)(v21[l] + l18[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v13[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v14[l]);
        double n0[1]; memcpy(n0, v22, sizeof n0);
        double n1[1]; memcpy(n1, v22, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    for (int l = 0; l < 1; l++) ST(double, d, 788 + l, c1[l]);
    return 0;
}
int64_t nnc_53(const void *, void *, intptr_t);
static int64_t ref_nnc_53(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)-1.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.5;
    double l0[1]; for (int l = 0; l < 1; l++) l0[l] = LD(double, a, 130 + l);
    double l1[1]; for (int l = 0; l < 1; l++) l1[l] = LD(double, a, 131 + l);
    double l2[1]; for (int l = 0; l < 1; l++) l2[l] = LD(double, a, 132 + l);
    double l3[1]; for (int l = 0; l < 1; l++) l3[l] = LD(double, a, 133 + l);
    double l4[1]; for (int l = 0; l < 1; l++) l4[l] = LD(double, a, 134 + l);
    double l5[1]; for (int l = 0; l < 1; l++) l5[l] = LD(double, a, 135 + l);
    double l6[1]; for (int l = 0; l < 1; l++) l6[l] = LD(double, a, 136 + l);
    double l7[1]; for (int l = 0; l < 1; l++) l7[l] = LD(double, a, 137 + l);
    double l8[1]; for (int l = 0; l < 1; l++) l8[l] = LD(double, a, 138 + l);
    double l9[1]; for (int l = 0; l < 1; l++) l9[l] = LD(double, a, 139 + l);
    double l10[1]; for (int l = 0; l < 1; l++) l10[l] = LD(double, a, 140 + l);
    double l11[1]; for (int l = 0; l < 1; l++) l11[l] = LD(double, a, 141 + l);
    double l12[1]; for (int l = 0; l < 1; l++) l12[l] = LD(double, a, 142 + l);
    double l13[1]; for (int l = 0; l < 1; l++) l13[l] = LD(double, a, 143 + l);
    double l14[1]; for (int l = 0; l < 1; l++) l14[l] = LD(double, a, 144 + l);
    double l15[1]; for (int l = 0; l < 1; l++) l15[l] = LD(double, a, 145 + l);
    double l16[1]; for (int l = 0; l < 1; l++) l16[l] = LD(double, a, 146 + l);
    double l17[1]; for (int l = 0; l < 1; l++) l17[l] = LD(double, a, 147 + l);
    double l18[1]; for (int l = 0; l < 1; l++) l18[l] = LD(double, a, 148 + l);
    double l19[1]; for (int l = 0; l < 1; l++) l19[l] = LD(double, a, 149 + l);
    double l20[1]; for (int l = 0; l < 1; l++) l20[l] = LD(double, a, 150 + l);
    double l21[1]; for (int l = 0; l < 1; l++) l21[l] = LD(double, a, 151 + l);
    double l22[1]; for (int l = 0; l < 1; l++) l22[l] = LD(double, a, 152 + l);
    double l23[1]; for (int l = 0; l < 1; l++) l23[l] = LD(double, a, 153 + l);
    double l24[1]; for (int l = 0; l < 1; l++) l24[l] = LD(double, a, 154 + l);
    double l25[1]; for (int l = 0; l < 1; l++) l25[l] = LD(double, a, 155 + l);
    double l26[1]; for (int l = 0; l < 1; l++) l26[l] = LD(double, a, 156 + l);
    double l27[1]; for (int l = 0; l < 1; l++) l27[l] = LD(double, a, 157 + l);
    double l28[1]; for (int l = 0; l < 1; l++) l28[l] = LD(double, a, 158 + l);
    double l29[1]; for (int l = 0; l < 1; l++) l29[l] = LD(double, a, 159 + l);
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    double c1[1]; for (int l = 0; l < 1; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = k0[l] == c1[l] ? k0[l] : k1[l];
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, k1[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, k1[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v1[l]);
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((double)(v3[l] * k0[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v4[l] + k0[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v3[l] / v1[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 390 + l, v5[l]);
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v5[l] * v5[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v6[l] - v3[l]));
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v8[l] + l0[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((double)(v9[l] + l2[l]));
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((double)(v10[l] + l3[l]));
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v11[l] + l5[l]));
        double v13[1]; for (int l = 0; l < 1; l++) v13[l] = CN((double)(v12[l] + l6[l]));
        double v14[1]; for (int l = 0; l < 1; l++) v14[l] = CN((double)(v13[l] + l7[l]));
        double v15[1]; for (int l = 0; l < 1; l++) v15[l] = CN((double)(v14[l] + l9[l]));
        double v16[1]; for (int l = 0; l < 1; l++) v16[l] = CN((double)(v15[l] + l10[l]));
        double v17[1]; for (int l = 0; l < 1; l++) v17[l] = CN((double)(v16[l] + l11[l]));
        double v18[1]; for (int l = 0; l < 1; l++) v18[l] = CN((double)(v17[l] + l12[l]));
        double v19[1]; for (int l = 0; l < 1; l++) v19[l] = CN((double)(v18[l] + l13[l]));
        double v20[1]; for (int l = 0; l < 1; l++) v20[l] = CN((double)(v19[l] + l14[l]));
        double v21[1]; for (int l = 0; l < 1; l++) v21[l] = CN((double)(v20[l] + l15[l]));
        double v22[1]; for (int l = 0; l < 1; l++) v22[l] = CN((double)(v21[l] + l16[l]));
        double v23[1]; for (int l = 0; l < 1; l++) v23[l] = CN((double)(v22[l] + l19[l]));
        double v24[1]; for (int l = 0; l < 1; l++) v24[l] = CN((double)(v23[l] + l20[l]));
        double v25[1]; for (int l = 0; l < 1; l++) v25[l] = CN((double)(v24[l] + l21[l]));
        double v26[1]; for (int l = 0; l < 1; l++) v26[l] = CN((double)(v25[l] + l22[l]));
        double v27[1]; for (int l = 0; l < 1; l++) v27[l] = CN((double)(v26[l] + l23[l]));
        double v28[1]; for (int l = 0; l < 1; l++) v28[l] = CN((double)(v27[l] + l24[l]));
        double v29[1]; for (int l = 0; l < 1; l++) v29[l] = CN((double)(v28[l] + l25[l]));
        double v30[1]; for (int l = 0; l < 1; l++) v30[l] = CN((double)(v29[l] + l26[l]));
        double v31[1]; for (int l = 0; l < 1; l++) v31[l] = CN((double)(v30[l] + l27[l]));
        double v32[1]; for (int l = 0; l < 1; l++) v32[l] = CN((double)(v31[l] + l28[l]));
        double v33[1]; for (int l = 0; l < 1; l++) v33[l] = CN((double)(v32[l] + l29[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 520 + l, v26[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 650 + l, v5[l]);
        double n0[1]; memcpy(n0, v32, sizeof n0);
        double n1[1]; memcpy(n1, v32, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 788 + l, c1[l]);
    return 0;
}
int64_t nnc_54(const void *, void *, intptr_t);
static int64_t ref_nnc_54(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[2]; for (int l = 0; l < 2; l++) k0[l] = (double)3.0;
    double k1[2]; for (int l = 0; l < 2; l++) k1[l] = (double)2.0;
    double l0[2]; for (int l = 0; l < 2; l++) l0[l] = LD(double, a, 130 + l);
    double l1[2]; for (int l = 0; l < 2; l++) l1[l] = LD(double, a, 132 + l);
    double l2[2]; for (int l = 0; l < 2; l++) l2[l] = LD(double, a, 134 + l);
    double l3[2]; for (int l = 0; l < 2; l++) l3[l] = LD(double, a, 136 + l);
    double l4[2]; for (int l = 0; l < 2; l++) l4[l] = LD(double, a, 138 + l);
    double l5[2]; for (int l = 0; l < 2; l++) l5[l] = LD(double, a, 140 + l);
    double l6[2]; for (int l = 0; l < 2; l++) l6[l] = LD(double, a, 142 + l);
    double l7[2]; for (int l = 0; l < 2; l++) l7[l] = LD(double, a, 144 + l);
    double l8[2]; for (int l = 0; l < 2; l++) l8[l] = LD(double, a, 146 + l);
    double l9[2]; for (int l = 0; l < 2; l++) l9[l] = LD(double, a, 148 + l);
    double l10[2]; for (int l = 0; l < 2; l++) l10[l] = LD(double, a, 150 + l);
    double l11[2]; for (int l = 0; l < 2; l++) l11[l] = LD(double, a, 152 + l);
    double l12[2]; for (int l = 0; l < 2; l++) l12[l] = LD(double, a, 154 + l);
    double l13[2]; for (int l = 0; l < 2; l++) l13[l] = LD(double, a, 156 + l);
    double l14[2]; for (int l = 0; l < 2; l++) l14[l] = LD(double, a, 158 + l);
    double l15[2]; for (int l = 0; l < 2; l++) l15[l] = LD(double, a, 160 + l);
    double l16[2]; for (int l = 0; l < 2; l++) l16[l] = LD(double, a, 162 + l);
    double l17[2]; for (int l = 0; l < 2; l++) l17[l] = LD(double, a, 164 + l);
    double l18[2]; for (int l = 0; l < 2; l++) l18[l] = LD(double, a, 166 + l);
    double l19[2]; for (int l = 0; l < 2; l++) l19[l] = LD(double, a, 168 + l);
    double c0[2]; for (int l = 0; l < 2; l++) c0[l] = LD(double, d, l);
    double c1[2]; for (int l = 0; l < 2; l++) c1[l] = CN((double)(k0[l] + k1[l]));
    for (intptr_t i = 0; i < n; i += 2) {
        double v1[2]; for (int l = 0; l < 2; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[2]; for (int l = 0; l < 2; l++) v2[l] = LD(double, a, i + 2 + l);
        double v3[2]; for (int l = 0; l < 2; l++) v3[l] = CN((double)(v2[l] - v2[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 0 + l, v3[l]);
        double v4[2]; for (int l = 0; l < 2; l++) v4[l] = -v1[l];
        double v5[2]; for (int l = 0; l < 2; l++) v5[l] = CN((double)(v4[l] - v2[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 130 + l, v5[l]);
        double v6[2]; for (int l = 0; l < 2; l++) v6[l] = CN((double)(v3[l] * v4[l]));
        double v7[2]; for (int l = 0; l < 2; l++) v7[l] = CN((double)(v6[l] + v5[l]));
        double v8[2]; for (int l = 0; l < 2; l++) v8[l] = CN((double)(v7[l] + l0[l]));
        double v9[2]; for (int l = 0; l < 2; l++) v9[l] = CN((double)(v8[l] + l2[l]));
        double v10[2]; for (int l = 0; l < 2; l++) v10[l] = CN((double)(v9[l] + l3[l]));
        double v11[2]; for (int l = 0; l < 2; l++) v11[l] = CN((double)(v10[l] + l4[l]));
        double v12[2]; for (int l = 0; l < 2; l++) v12[l] = CN((double)(v11[l] + l5[l]));
        double v13[2]; for (int l = 0; l < 2; l++) v13[l] = CN((double)(v12[l] + l8[l]));
        double v14[2]; for (int l = 0; l < 2; l++) v14[l] = CN((double)(v13[l] + l10[l]));
        double v15[2]; for (int l = 0; l < 2; l++) v15[l] = CN((double)(v14[l] + l11[l]));
        double v16[2]; for (int l = 0; l < 2; l++) v16[l] = CN((double)(v15[l] + l12[l]));
        double v17[2]; for (int l = 0; l < 2; l++) v17[l] = CN((double)(v16[l] + l13[l]));
        double v18[2]; for (int l = 0; l < 2; l++) v18[l] = CN((double)(v17[l] + l14[l]));
        double v19[2]; for (int l = 0; l < 2; l++) v19[l] = CN((double)(v18[l] + l15[l]));
        double v20[2]; for (int l = 0; l < 2; l++) v20[l] = CN((double)(v19[l] + l16[l]));
        double v21[2]; for (int l = 0; l < 2; l++) v21[l] = CN((double)(v20[l] + l17[l]));
        double v22[2]; for (int l = 0; l < 2; l++) v22[l] = CN((double)(v21[l] + l18[l]));
        double v23[2]; for (int l = 0; l < 2; l++) v23[l] = CN((double)(v22[l] + l19[l]));
        for (int l = 0; l < 2; l++) ST(double, d, i + 260 + l, v13[l]);
        for (int l = 0; l < 2; l++) ST(double, d, i + 390 + l, v14[l]);
        double n0[2]; memcpy(n0, v21, sizeof n0);
        double n1[2]; memcpy(n1, v23, sizeof n1);
        memcpy(c0, n0, sizeof c0);
        memcpy(c1, n1, sizeof c1);
    }
    for (int l = 0; l < 2; l++) ST(double, d, 788 + l, c1[l]);
    return 0;
}
int64_t nnc_55(const void *, void *, intptr_t);
static int64_t ref_nnc_55(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[1]; for (int l = 0; l < 1; l++) k0[l] = (float)2.0;
    float k1[1]; for (int l = 0; l < 1; l++) k1[l] = (float)3.0;
    float c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((float)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        float v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(float, a, i + 1 + l);
        float v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((float)(k1[l] / k1[l]));
        float v4[1]; for (int l = 0; l < 1; l++) v4[l] = CN((float)(v1[l] / v2[l]));
        float v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((float)(v2[l] + k1[l]));
        float v6[1]; for (int l = 0; l < 1; l++) v6[l] = -v5[l];
        float v8[1]; for (int l = 0; l < 1; l++) v8[l] = v5[l] < v5[l] ? v5[l] : v4[l];
        float v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((float)(v8[l] / v3[l]));
        float v10[1]; for (int l = 0; l < 1; l++) v10[l] = CN((float)(v8[l] * v6[l]));
        float v11[1]; for (int l = 0; l < 1; l++) v11[l] = CN((float)(v8[l] + v10[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 0 + l, v11[l]);
        float v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((float)(v9[l] - v9[l]));
        for (int l = 0; l < 1; l++) ST(float, d, i + 130 + l, v11[l]);
        for (int l = 0; l < 1; l++) ST(float, d, i + 260 + l, v12[l]);
        float n0[1]; memcpy(n0, v11, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_56(const void *, void *, intptr_t);
static int64_t ref_nnc_56(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.5;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.0;
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = v1[l] > k0[l] ? v1[l] : v2[l];
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v2[l] * v4[l]));
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] - v4[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v5[l] / v6[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v7[l] * v2[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v7[l]);
        double v9[1]; for (int l = 0; l < 1; l++) v9[l] = CN((double)(v6[l] - v5[l]));
        double v10[1]; for (int l = 0; l < 1; l++) v10[l] = -v8[l];
        double v11[1]; for (int l = 0; l < 1; l++) v11[l] = -v8[l];
        double v12[1]; for (int l = 0; l < 1; l++) v12[l] = CN((double)(v9[l] + v11[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v5[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 260 + l, v12[l]);
    }
    return 0;
}
int64_t nnc_57(const void *, void *, intptr_t);
static int64_t ref_nnc_57(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)0.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)0.5;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = CN((double)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v3[1]; for (int l = 0; l < 1; l++) v3[l] = CN((double)(v2[l] - k1[l]));
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = v1[l] > v2[l] ? v1[l] : v3[l];
        double v6[1]; for (int l = 0; l < 1; l++) v6[l] = CN((double)(v5[l] - v3[l]));
        double v7[1]; for (int l = 0; l < 1; l++) v7[l] = CN((double)(v3[l] + v1[l]));
        double v8[1]; for (int l = 0; l < 1; l++) v8[l] = CN((double)(v6[l] * v3[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v6[l]);
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v3[l]);
        double n0[1]; memcpy(n0, v6, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    return 0;
}
int64_t nnc_58(const void *, void *, intptr_t);
static int64_t ref_nnc_58(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    float k0[4]; for (int l = 0; l < 4; l++) k0[l] = (float)0.5;
    float k1[4]; for (int l = 0; l < 4; l++) k1[l] = (float)3.0;
    float l0[4]; for (int l = 0; l < 4; l++) l0[l] = LD(float, a, 130 + l);
    float l1[4]; for (int l = 0; l < 4; l++) l1[l] = LD(float, a, 134 + l);
    float l2[4]; for (int l = 0; l < 4; l++) l2[l] = LD(float, a, 138 + l);
    float l3[4]; for (int l = 0; l < 4; l++) l3[l] = LD(float, a, 142 + l);
    float l4[4]; for (int l = 0; l < 4; l++) l4[l] = LD(float, a, 146 + l);
    float l5[4]; for (int l = 0; l < 4; l++) l5[l] = LD(float, a, 150 + l);
    float l6[4]; for (int l = 0; l < 4; l++) l6[l] = LD(float, a, 154 + l);
    float l7[4]; for (int l = 0; l < 4; l++) l7[l] = LD(float, a, 158 + l);
    float l8[4]; for (int l = 0; l < 4; l++) l8[l] = LD(float, a, 162 + l);
    float l9[4]; for (int l = 0; l < 4; l++) l9[l] = LD(float, a, 166 + l);
    float l10[4]; for (int l = 0; l < 4; l++) l10[l] = LD(float, a, 170 + l);
    float l11[4]; for (int l = 0; l < 4; l++) l11[l] = LD(float, a, 174 + l);
    float l12[4]; for (int l = 0; l < 4; l++) l12[l] = LD(float, a, 178 + l);
    float l13[4]; for (int l = 0; l < 4; l++) l13[l] = LD(float, a, 182 + l);
    float l14[4]; for (int l = 0; l < 4; l++) l14[l] = LD(float, a, 186 + l);
    float l15[4]; for (int l = 0; l < 4; l++) l15[l] = LD(float, a, 190 + l);
    float l16[4]; for (int l = 0; l < 4; l++) l16[l] = LD(float, a, 194 + l);
    float l17[4]; for (int l = 0; l < 4; l++) l17[l] = LD(float, a, 198 + l);
    float l18[4]; for (int l = 0; l < 4; l++) l18[l] = LD(float, a, 202 + l);
    float l19[4]; for (int l = 0; l < 4; l++) l19[l] = LD(float, a, 206 + l);
    float l20[4]; for (int l = 0; l < 4; l++) l20[l] = LD(float, a, 210 + l);
    float l21[4]; for (int l = 0; l < 4; l++) l21[l] = LD(float, a, 214 + l);
    float l22[4]; for (int l = 0; l < 4; l++) l22[l] = LD(float, a, 218 + l);
    float l23[4]; for (int l = 0; l < 4; l++) l23[l] = LD(float, a, 222 + l);
    float l24[4]; for (int l = 0; l < 4; l++) l24[l] = LD(float, a, 226 + l);
    float l25[4]; for (int l = 0; l < 4; l++) l25[l] = LD(float, a, 230 + l);
    float l26[4]; for (int l = 0; l < 4; l++) l26[l] = LD(float, a, 234 + l);
    float l27[4]; for (int l = 0; l < 4; l++) l27[l] = LD(float, a, 238 + l);
    float l28[4]; for (int l = 0; l < 4; l++) l28[l] = LD(float, a, 242 + l);
    float l29[4]; for (int l = 0; l < 4; l++) l29[l] = LD(float, a, 246 + l);
    float c0[4]; for (int l = 0; l < 4; l++) c0[l] = CN((float)(k0[l] + k0[l]));
    for (intptr_t i = 0; i < n; i += 4) {
        float v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(float, a, i + 0 + l);
        float v2[4]; for (int l = 0; l < 4; l++) v2[l] = -k1[l];
        float v3[4]; for (int l = 0; l < 4; l++) v3[l] = -v2[l];
        float v4[4]; for (int l = 0; l < 4; l++) v4[l] = CN((float)(v3[l] + v1[l]));
        float v5[4]; for (int l = 0; l < 4; l++) v5[l] = CN((float)(v3[l] - k1[l]));
        float v6[4]; for (int l = 0; l < 4; l++) v6[l] = CN((float)(v5[l] / v3[l]));
        float v7[4]; for (int l = 0; l < 4; l++) v7[l] = CN((float)(v6[l] * v2[l]));
        for (int l = 0; l < 4; l++) ST(float, d, i + 0 + l, v6[l]);
        float v8[4]; for (int l = 0; l < 4; l++) v8[l] = CN((float)(v7[l] + l0[l]));
        float v9[4]; for (int l = 0; l < 4; l++) v9[l] = CN((float)(v8[l] + l1[l]));
        float v10[4]; for (int l = 0; l < 4; l++) v10[l] = CN((float)(v9[l] + l2[l]));
        float v11[4]; for (int l = 0; l < 4; l++) v11[l] = CN((float)(v10[l] + l3[l]));
        float v12[4]; for (int l = 0; l < 4; l++) v12[l] = CN((float)(v11[l] + l4[l]));
        float v13[4]; for (int l = 0; l < 4; l++) v13[l] = CN((float)(v12[l] + l5[l]));
        float v14[4]; for (int l = 0; l < 4; l++) v14[l] = CN((float)(v13[l] + l6[l]));
        float v15[4]; for (int l = 0; l < 4; l++) v15[l] = CN((float)(v14[l] + l7[l]));
        float v16[4]; for (int l = 0; l < 4; l++) v16[l] = CN((float)(v15[l] + l8[l]));
        float v17[4]; for (int l = 0; l < 4; l++) v17[l] = CN((float)(v16[l] + l10[l]));
        float v18[4]; for (int l = 0; l < 4; l++) v18[l] = CN((float)(v17[l] + l11[l]));
        float v19[4]; for (int l = 0; l < 4; l++) v19[l] = CN((float)(v18[l] + l12[l]));
        float v20[4]; for (int l = 0; l < 4; l++) v20[l] = CN((float)(v19[l] + l13[l]));
        float v21[4]; for (int l = 0; l < 4; l++) v21[l] = CN((float)(v20[l] + l14[l]));
        float v22[4]; for (int l = 0; l < 4; l++) v22[l] = CN((float)(v21[l] + l15[l]));
        float v23[4]; for (int l = 0; l < 4; l++) v23[l] = CN((float)(v22[l] + l16[l]));
        float v24[4]; for (int l = 0; l < 4; l++) v24[l] = CN((float)(v23[l] + l17[l]));
        float v25[4]; for (int l = 0; l < 4; l++) v25[l] = CN((float)(v24[l] + l20[l]));
        float v26[4]; for (int l = 0; l < 4; l++) v26[l] = CN((float)(v25[l] + l22[l]));
        float v27[4]; for (int l = 0; l < 4; l++) v27[l] = CN((float)(v26[l] + l23[l]));
        float v28[4]; for (int l = 0; l < 4; l++) v28[l] = CN((float)(v27[l] + l24[l]));
        float v29[4]; for (int l = 0; l < 4; l++) v29[l] = CN((float)(v28[l] + l26[l]));
        float v30[4]; for (int l = 0; l < 4; l++) v30[l] = CN((float)(v29[l] + l28[l]));
        float v31[4]; for (int l = 0; l < 4; l++) v31[l] = CN((float)(v30[l] + l29[l]));
        for (int l = 0; l < 4; l++) ST(float, d, i + 130 + l, v30[l]);
        for (int l = 0; l < 4; l++) ST(float, d, i + 260 + l, v10[l]);
        float n0[4]; memcpy(n0, v30, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 4; l++) ST(float, d, 780 + l, c0[l]);
    return 0;
}
int64_t nnc_59(const void *, void *, intptr_t);
static int64_t ref_nnc_59(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    double k0[1]; for (int l = 0; l < 1; l++) k0[l] = (double)3.0;
    double k1[1]; for (int l = 0; l < 1; l++) k1[l] = (double)3.0;
    double c0[1]; for (int l = 0; l < 1; l++) c0[l] = LD(double, d, l);
    for (intptr_t i = 0; i < n; i += 1) {
        double v1[1]; for (int l = 0; l < 1; l++) v1[l] = LD(double, a, i + 0 + l);
        double v2[1]; for (int l = 0; l < 1; l++) v2[l] = LD(double, a, i + 1 + l);
        double v4[1]; for (int l = 0; l < 1; l++) v4[l] = v2[l] == c0[l] ? v2[l] : k1[l];
        for (int l = 0; l < 1; l++) ST(double, d, i + 0 + l, v4[l]);
        double v5[1]; for (int l = 0; l < 1; l++) v5[l] = CN((double)(v1[l] - v4[l]));
        for (int l = 0; l < 1; l++) ST(double, d, i + 130 + l, v5[l]);
        double n0[1]; memcpy(n0, v5, sizeof n0);
        memcpy(c0, n0, sizeof c0);
    }
    for (int l = 0; l < 1; l++) ST(double, d, 780 + l, c0[l]);
    return 0;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"nnc_0", nnc_0, ref_nnc_0},
    {"nnc_1", nnc_1, ref_nnc_1},
    {"nnc_2", nnc_2, ref_nnc_2},
    {"nnc_3", nnc_3, ref_nnc_3},
    {"nnc_4", nnc_4, ref_nnc_4},
    {"nnc_5", nnc_5, ref_nnc_5},
    {"nnc_6", nnc_6, ref_nnc_6},
    {"nnc_7", nnc_7, ref_nnc_7},
    {"nnc_8", nnc_8, ref_nnc_8},
    {"nnc_9", nnc_9, ref_nnc_9},
    {"nnc_10", nnc_10, ref_nnc_10},
    {"nnc_11", nnc_11, ref_nnc_11},
    {"nnc_12", nnc_12, ref_nnc_12},
    {"nnc_13", nnc_13, ref_nnc_13},
    {"nnc_14", nnc_14, ref_nnc_14},
    {"nnc_15", nnc_15, ref_nnc_15},
    {"nnc_16", nnc_16, ref_nnc_16},
    {"nnc_17", nnc_17, ref_nnc_17},
    {"nnc_18", nnc_18, ref_nnc_18},
    {"nnc_19", nnc_19, ref_nnc_19},
    {"nnc_20", nnc_20, ref_nnc_20},
    {"nnc_21", nnc_21, ref_nnc_21},
    {"nnc_22", nnc_22, ref_nnc_22},
    {"nnc_23", nnc_23, ref_nnc_23},
    {"nnc_24", nnc_24, ref_nnc_24},
    {"nnc_25", nnc_25, ref_nnc_25},
    {"nnc_26", nnc_26, ref_nnc_26},
    {"nnc_27", nnc_27, ref_nnc_27},
    {"nnc_28", nnc_28, ref_nnc_28},
    {"nnc_29", nnc_29, ref_nnc_29},
    {"nnc_30", nnc_30, ref_nnc_30},
    {"nnc_31", nnc_31, ref_nnc_31},
    {"nnc_32", nnc_32, ref_nnc_32},
    {"nnc_33", nnc_33, ref_nnc_33},
    {"nnc_34", nnc_34, ref_nnc_34},
    {"nnc_35", nnc_35, ref_nnc_35},
    {"nnc_36", nnc_36, ref_nnc_36},
    {"nnc_37", nnc_37, ref_nnc_37},
    {"nnc_38", nnc_38, ref_nnc_38},
    {"nnc_39", nnc_39, ref_nnc_39},
    {"nnc_40", nnc_40, ref_nnc_40},
    {"nnc_41", nnc_41, ref_nnc_41},
    {"nnc_42", nnc_42, ref_nnc_42},
    {"nnc_43", nnc_43, ref_nnc_43},
    {"nnc_44", nnc_44, ref_nnc_44},
    {"nnc_45", nnc_45, ref_nnc_45},
    {"nnc_46", nnc_46, ref_nnc_46},
    {"nnc_47", nnc_47, ref_nnc_47},
    {"nnc_48", nnc_48, ref_nnc_48},
    {"nnc_49", nnc_49, ref_nnc_49},
    {"nnc_50", nnc_50, ref_nnc_50},
    {"nnc_51", nnc_51, ref_nnc_51},
    {"nnc_52", nnc_52, ref_nnc_52},
    {"nnc_53", nnc_53, ref_nnc_53},
    {"nnc_54", nnc_54, ref_nnc_54},
    {"nnc_55", nnc_55, ref_nnc_55},
    {"nnc_56", nnc_56, ref_nnc_56},
    {"nnc_57", nnc_57, ref_nnc_57},
    {"nnc_58", nnc_58, ref_nnc_58},
    {"nnc_59", nnc_59, ref_nnc_59},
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
    printf("nan_chains: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
