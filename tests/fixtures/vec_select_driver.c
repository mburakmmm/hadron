/* Reference functions and checks of vec_select.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
static inline float BF32(u32 v) { float r; memcpy(&r, &v, 4); return r; }
static inline double BF64(u64 v) { double r; memcpy(&r, &v, 8); return r; }
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
int64_t wv_0(const void *, void *, intptr_t);
static int64_t ref_wv_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1[2]; for (int l = 0; l < 2; l++) v1[l] = LD(u64, (const char *)a + (n + 1) * 8, l);
    u64 v2[2]; for (int l = 0; l < 2; l++) v2[l] = LD(u64, (const char *)a + (n + 3) * 8, l);
    u64 v3[2]; for (int l = 0; l < 2; l++) v3[l] = LD(u64, (const char *)a + (n + 4) * 8, l);
    u64 v5[2]; for (int l = 0; l < 2; l++) v5[l] = (u64)-100;
    int m6[2]; for (int l = 0; l < 2; l++) m6[l] = v2[l] == v5[l];
    u64 v7[2]; for (int l = 0; l < 2; l++) v7[l] = m6[l] ? v2[l] : v1[l];
    u64 v8[2]; for (int l = 0; l < 2; l++) v8[l] = m6[l] ? v5[l] : v7[l];
    u64 v9[2]; for (int l = 0; l < 2; l++) v9[l] = m6[l] ? v2[l] : v5[l];
    for (int l = 0; l < 2; l++) ST(u64, (char *)d + 0, l, v7[l]);
    for (int l = 0; l < 2; l++) ST(u64, (char *)d + 16, l, v8[l]);
    for (int l = 0; l < 2; l++) ST(u64, (char *)d + 32, l, v9[l]);
    return 0;
}
int64_t wv_1(const void *, void *, intptr_t);
static int64_t ref_wv_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u32, (const char *)a + (n + 1) * 8, l);
    u32 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u32, (const char *)a + (n + 2) * 8, l);
    u32 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v4[4]; for (int l = 0; l < 4; l++) v4[l] = LD(u32, (const char *)a + (n + 6) * 8, l);
    u32 v5[4]; for (int l = 0; l < 4; l++) v5[l] = LD(u32, (const char *)a + (n + 9) * 8, l);
    u32 v7[4]; for (int l = 0; l < 4; l++) v7[l] = (u32)1;
    int m8[4]; for (int l = 0; l < 4; l++) m8[l] = (!(BF32(v4[l]) != BF32(v4[l]) || BF32(v5[l]) != BF32(v5[l])) && BF32(v4[l]) != BF32(v5[l]));
    u32 v9[4]; for (int l = 0; l < 4; l++) v9[l] = m8[l] ? v2[l] : v5[l];
    int r12 = 1; for (int l = 0; l < 4; l++) r12 &= m8[l];
    int m13[4]; for (int l = 0; l < 4; l++) m13[l] = ((BF32(v4[l]) != BF32(v4[l]) || BF32(v3[l]) != BF32(v3[l])) || BF32(v4[l]) == BF32(v3[l]));
    u32 v14[4]; for (int l = 0; l < 4; l++) v14[l] = m8[l] ? v5[l] : v4[l];
    int m15[4]; for (int l = 0; l < 4; l++) m15[l] = (BF32(v9[l]) != BF32(v9[l]) || BF32(v4[l]) != BF32(v4[l]));
    int m16[4]; for (int l = 0; l < 4; l++) m16[l] = ((BF32(v4[l]) != BF32(v4[l]) || BF32(v3[l]) != BF32(v3[l])) || BF32(v4[l]) >= BF32(v3[l]));
    int m18[4]; for (int l = 0; l < 4; l++) m18[l] = ((BF32(v14[l]) != BF32(v14[l]) || BF32(v5[l]) != BF32(v5[l])) || BF32(v14[l]) <= BF32(v5[l]));
    u32 v19[4]; for (int l = 0; l < 4; l++) v19[l] = (u32)(v7[l] | v1[l]);
    u32 v20[4]; for (int l = 0; l < 4; l++) v20[l] = m15[l] ? v4[l] : v9[l];
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 0, l, v14[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 16, l, v19[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 32, l, v20[l]);
    return 0 + r12;
}
int64_t wv_2(const void *, void *, intptr_t);
static int64_t ref_wv_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v1[16]; for (int l = 0; l < 16; l++) v1[l] = LD(u16, (const char *)a + (n + 0) * 8, l);
    u16 v2[16]; for (int l = 0; l < 16; l++) v2[l] = LD(u16, (const char *)a + (n + 4) * 8, l);
    u16 v3[16]; for (int l = 0; l < 16; l++) v3[l] = LD(u16, (const char *)a + (n + 8) * 8, l);
    int m4[16]; for (int l = 0; l < 16; l++) m4[l] = v3[l] > v1[l];
    u16 v5[16]; for (int l = 0; l < 16; l++) v5[l] = m4[l] ? v2[l] : v1[l];
    u16 v6[16]; for (int l = 0; l < 16; l++) v6[l] = m4[l] ? v3[l] : v2[l];
    u16 v7[16]; for (int l = 0; l < 16; l++) v7[l] = (u16)(v6[l] & v2[l]);
    u16 v8[16]; for (int l = 0; l < 16; l++) v8[l] = m4[l] ? v1[l] : v3[l];
    u16 v9[16]; for (int l = 0; l < 16; l++) v9[l] = m4[l] ? v3[l] : v1[l];
    u16 v10[16]; for (int l = 0; l < 16; l++) v10[l] = m4[l] ? v7[l] : v8[l];
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 0, l, v8[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 32, l, v9[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 64, l, v10[l]);
    return 0;
}
int64_t wv_3(const void *, void *, intptr_t);
static int64_t ref_wv_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v1[32]; for (int l = 0; l < 32; l++) v1[l] = LD(u8, (const char *)a + (n + 0) * 8, l);
    u8 v2[32]; for (int l = 0; l < 32; l++) v2[l] = LD(u8, (const char *)a + (n + 4) * 8, l);
    u8 v3[32]; for (int l = 0; l < 32; l++) v3[l] = LD(u8, (const char *)a + (n + 8) * 8, l);
    int m4[32]; for (int l = 0; l < 32; l++) m4[l] = v2[l] < v2[l];
    int m5[32]; for (int l = 0; l < 32; l++) m5[l] = (int8_t)v1[l] < (int8_t)v2[l];
    u8 v6[32]; for (int l = 0; l < 32; l++) v6[l] = m5[l] ? v3[l] : v1[l];
    u8 v7[32]; for (int l = 0; l < 32; l++) v7[l] = m4[l] ? v2[l] : v3[l];
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 0, l, v3[l]);
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 32, l, v6[l]);
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 64, l, v7[l]);
    return 0;
}
int64_t wv_4(const void *, void *, intptr_t);
static int64_t ref_wv_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 8) * 8, l);
    u32 v5[8]; for (int l = 0; l < 8; l++) v5[l] = (u32)-1;
    int m6[8]; for (int l = 0; l < 8; l++) m6[l] = ((BF32(v2[l]) != BF32(v2[l]) || BF32(v2[l]) != BF32(v2[l])) || BF32(v2[l]) > BF32(v2[l]));
    int m7[8]; for (int l = 0; l < 8; l++) m7[l] = v3[l] <= v3[l];
    int m8[8]; for (int l = 0; l < 8; l++) m8[l] = ((BF32(v2[l]) != BF32(v2[l]) || BF32(v2[l]) != BF32(v2[l])) || BF32(v2[l]) != BF32(v2[l]));
    u32 v9[8]; for (int l = 0; l < 8; l++) v9[l] = m6[l] ? v3[l] : v3[l];
    u32 v10[8]; for (int l = 0; l < 8; l++) v10[l] = m6[l] ? v2[l] : v2[l];
    u32 v11[8]; for (int l = 0; l < 8; l++) v11[l] = m6[l] ? v2[l] : v2[l];
    int m12[8]; for (int l = 0; l < 8; l++) m12[l] = v9[l] > v5[l];
    u32 v13[8]; for (int l = 0; l < 8; l++) v13[l] = m8[l] ? v2[l] : v2[l];
    int m14[8]; for (int l = 0; l < 8; l++) m14[l] = (BF32(v2[l]) != BF32(v2[l]) || BF32(v1[l]) != BF32(v1[l]));
    int m15[8]; for (int l = 0; l < 8; l++) m15[l] = v3[l] != v5[l];
    int m16[8]; for (int l = 0; l < 8; l++) m16[l] = ((BF32(v1[l]) != BF32(v1[l]) || BF32(v13[l]) != BF32(v13[l])) || BF32(v1[l]) >= BF32(v13[l]));
    int m17[8]; for (int l = 0; l < 8; l++) m17[l] = v5[l] > v3[l];
    u32 v18[8]; for (int l = 0; l < 8; l++) v18[l] = m15[l] ? v9[l] : v9[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v11[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v13[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v18[l]);
    return 0;
}
int64_t wl_5(const void *, void *, intptr_t);
static int64_t ref_wl_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u64 v1 = LD(u64, a, i + 0);
        u64 v2 = LD(u64, a, i + 100);
        int m3 = (int64_t)v1 > (int64_t)v2;
        u64 v4 = m3 ? v2 : v1;
        u64 v5 = v4 + v2;
        int m6 = (int64_t)v5 >= (int64_t)v2;
        u64 v7 = m6 ? v5 : v5;
        u64 v8 = v7 - v4;
        ST(u64, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t wv_6(const void *, void *, intptr_t);
static int64_t ref_wv_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 5) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 8) * 8, l);
    u32 v4[8]; for (int l = 0; l < 8; l++) v4[l] = LD(u32, (const char *)a + (n + 12) * 8, l);
    u32 v5[8]; for (int l = 0; l < 8; l++) v5[l] = LD(u32, (const char *)a + (n + 16) * 8, l);
    u32 v7[8]; for (int l = 0; l < 8; l++) v7[l] = (u32)0;
    int m8[8]; for (int l = 0; l < 8; l++) m8[l] = (!(BF32(v2[l]) != BF32(v2[l]) || BF32(v1[l]) != BF32(v1[l])) && BF32(v2[l]) != BF32(v1[l]));
    u32 v9[8]; for (int l = 0; l < 8; l++) v9[l] = m8[l] ? v2[l] : v1[l];
    u32 v10[8]; for (int l = 0; l < 8; l++) v10[l] = m8[l] ? v2[l] : v1[l];
    int m11[8]; for (int l = 0; l < 8; l++) m11[l] = (int32_t)v4[l] <= (int32_t)v4[l];
    int m12[8]; for (int l = 0; l < 8; l++) m12[l] = ((BF32(v5[l]) != BF32(v5[l]) || BF32(v3[l]) != BF32(v3[l])) || BF32(v5[l]) != BF32(v3[l]));
    u32 v13[8]; for (int l = 0; l < 8; l++) v13[l] = m11[l] ? v4[l] : v4[l];
    int m14[8]; for (int l = 0; l < 8; l++) m14[l] = (int32_t)v13[l] >= (int32_t)v13[l];
    u32 v15[8]; for (int l = 0; l < 8; l++) v15[l] = m11[l] ? v10[l] : v2[l];
    int m16[8]; for (int l = 0; l < 8; l++) m16[l] = ((BF32(v15[l]) != BF32(v15[l]) || BF32(v9[l]) != BF32(v9[l])) || BF32(v15[l]) >= BF32(v9[l]));
    u32 v17[8]; for (int l = 0; l < 8; l++) v17[l] = (u32)(v4[l] ^ v13[l]);
    int m18[8]; for (int l = 0; l < 8; l++) m18[l] = ((BF32(v3[l]) != BF32(v3[l]) || BF32(v3[l]) != BF32(v3[l])) || BF32(v3[l]) <= BF32(v3[l]));
    u32 v19[8]; for (int l = 0; l < 8; l++) v19[l] = (u32)(v13[l] - v13[l]);
    u32 v20[8]; for (int l = 0; l < 8; l++) v20[l] = m14[l] ? v19[l] : v7[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v17[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v19[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v20[l]);
    return 0;
}
int64_t wl_7(const void *, void *, intptr_t);
static int64_t ref_wl_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        double v1 = LD(double, a, i + 0);
        double v2 = LD(double, a, i + 100);
        double v3 = LD(double, a, i + 200);
        int m4 = v3 == v1;
        double v5 = m4 ? v1 : v3;
        ST(double, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t wv_8(const void *, void *, intptr_t);
static int64_t ref_wv_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 5) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 8) * 8, l);
    u32 v4[8]; for (int l = 0; l < 8; l++) v4[l] = LD(u32, (const char *)a + (n + 12) * 8, l);
    u32 v6[8]; for (int l = 0; l < 8; l++) v6[l] = (u32)-100;
    int m7[8]; for (int l = 0; l < 8; l++) m7[l] = v6[l] > v4[l];
    u32 v8[8]; for (int l = 0; l < 8; l++) v8[l] = (u32)(v4[l] | v6[l]);
    u32 v9[8]; for (int l = 0; l < 8; l++) v9[l] = m7[l] ? v6[l] : v4[l];
    int m10[8]; for (int l = 0; l < 8; l++) m10[l] = (int32_t)v4[l] < (int32_t)v6[l];
    u32 v11[8]; for (int l = 0; l < 8; l++) v11[l] = m7[l] ? v4[l] : v6[l];
    u32 v12[8]; for (int l = 0; l < 8; l++) v12[l] = m7[l] ? v9[l] : v11[l];
    u32 v13[8]; for (int l = 0; l < 8; l++) v13[l] = m10[l] ? v6[l] : v4[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v11[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v12[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v13[l]);
    return 0;
}
int64_t wv_9(const void *, void *, intptr_t);
static int64_t ref_wv_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u64, (const char *)a + (n + 0) * 8, l);
    u64 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u64, (const char *)a + (n + 5) * 8, l);
    u64 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u64, (const char *)a + (n + 8) * 8, l);
    u64 v4[4]; for (int l = 0; l < 4; l++) v4[l] = LD(u64, (const char *)a + (n + 12) * 8, l);
    int m5[4]; for (int l = 0; l < 4; l++) m5[l] = ((BF64(v1[l]) != BF64(v1[l]) || BF64(v3[l]) != BF64(v3[l])) || BF64(v1[l]) != BF64(v3[l]));
    int m6[4]; for (int l = 0; l < 4; l++) m6[l] = (!(BF64(v3[l]) != BF64(v3[l]) || BF64(v1[l]) != BF64(v1[l])) && BF64(v3[l]) == BF64(v1[l]));
    u64 v7[4]; for (int l = 0; l < 4; l++) v7[l] = m5[l] ? v3[l] : v1[l];
    int m8[4]; for (int l = 0; l < 4; l++) m8[l] = (!(BF64(v7[l]) != BF64(v7[l]) || BF64(v1[l]) != BF64(v1[l])) && BF64(v7[l]) == BF64(v1[l]));
    u64 v9[4]; for (int l = 0; l < 4; l++) v9[l] = m8[l] ? v7[l] : v1[l];
    u64 v10[4]; for (int l = 0; l < 4; l++) v10[l] = m5[l] ? v9[l] : v7[l];
    int m11[4]; for (int l = 0; l < 4; l++) m11[l] = v2[l] < v2[l];
    u64 v12[4]; for (int l = 0; l < 4; l++) v12[l] = m6[l] ? v1[l] : v3[l];
    u64 v14[4]; for (int l = 0; l < 4; l++) v14[l] = m11[l] ? v2[l] : v2[l];
    u64 v15[4]; for (int l = 0; l < 4; l++) v15[l] = m11[l] ? v2[l] : v2[l];
    int m16[4]; for (int l = 0; l < 4; l++) m16[l] = (!(BF64(v10[l]) != BF64(v10[l]) || BF64(v10[l]) != BF64(v10[l])) && BF64(v10[l]) == BF64(v10[l]));
    u64 v17[4]; for (int l = 0; l < 4; l++) v17[l] = m11[l] ? v2[l] : v2[l];
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 0, l, v14[l]);
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 32, l, v15[l]);
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 64, l, v17[l]);
    return 0;
}
int64_t wl_10(const void *, void *, intptr_t);
static int64_t ref_wl_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u64 v1 = LD(u64, a, i + 0);
        u64 v2 = LD(u64, a, i + 100);
        u64 v3 = LD(u64, a, i + 200);
        int m4 = v3 > v3;
        u64 v5 = m4 ? v1 : v1;
        int m6 = (int64_t)v3 < (int64_t)v5;
        u64 v7 = m6 ? v3 : v3;
        u64 v8 = v7 - v3;
        ST(u64, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t wl_11(const void *, void *, intptr_t);
static int64_t ref_wl_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        double v1 = LD(double, a, i + 0);
        double v2 = LD(double, a, i + 100);
        int m3 = v2 == v2;
        double v4 = m3 ? v2 : v1;
        int m5 = v2 < v4;
        double v6 = m5 ? v1 : v4;
        int m7 = v4 <= v1;
        double v8 = m5 ? v4 : v4;
        ST(double, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t wv_12(const void *, void *, intptr_t);
static int64_t ref_wv_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1[2]; for (int l = 0; l < 2; l++) v1[l] = LD(u64, (const char *)a + (n + 0) * 8, l);
    u64 v2[2]; for (int l = 0; l < 2; l++) v2[l] = LD(u64, (const char *)a + (n + 2) * 8, l);
    u64 v3[2]; for (int l = 0; l < 2; l++) v3[l] = LD(u64, (const char *)a + (n + 4) * 8, l);
    u64 v5[2]; for (int l = 0; l < 2; l++) v5[l] = (u64)-100;
    int m6[2]; for (int l = 0; l < 2; l++) m6[l] = v2[l] > v3[l];
    u64 v7[2]; for (int l = 0; l < 2; l++) v7[l] = m6[l] ? v2[l] : v3[l];
    u64 v8[2]; for (int l = 0; l < 2; l++) v8[l] = m6[l] ? v7[l] : v5[l];
    int m9[2]; for (int l = 0; l < 2; l++) m9[l] = (!(BF64(v1[l]) != BF64(v1[l]) || BF64(v1[l]) != BF64(v1[l])) && BF64(v1[l]) <= BF64(v1[l]));
    u64 v10[2]; for (int l = 0; l < 2; l++) v10[l] = m6[l] ? v3[l] : v2[l];
    int m11[2]; for (int l = 0; l < 2; l++) m11[l] = ((BF64(v1[l]) != BF64(v1[l]) || BF64(v1[l]) != BF64(v1[l])) || BF64(v1[l]) <= BF64(v1[l]));
    u64 v12[2]; for (int l = 0; l < 2; l++) v12[l] = m11[l] ? v1[l] : v1[l];
    for (int l = 0; l < 2; l++) ST(u64, (char *)d + 0, l, v8[l]);
    for (int l = 0; l < 2; l++) ST(u64, (char *)d + 16, l, v10[l]);
    for (int l = 0; l < 2; l++) ST(u64, (char *)d + 32, l, v12[l]);
    return 0;
}
int64_t wl_13(const void *, void *, intptr_t);
static int64_t ref_wl_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        double v1 = LD(double, a, i + 0);
        double v2 = LD(double, a, i + 100);
        int m3 = v2 > v1;
        double v4 = m3 ? v2 : v1;
        ST(double, d, i, v4);
    }
    return (int64_t)(u64)acc;
}
int64_t wv_14(const void *, void *, intptr_t);
static int64_t ref_wv_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v1[16]; for (int l = 0; l < 16; l++) v1[l] = LD(u16, (const char *)a + (n + 0) * 8, l);
    u16 v2[16]; for (int l = 0; l < 16; l++) v2[l] = LD(u16, (const char *)a + (n + 5) * 8, l);
    u16 v3[16]; for (int l = 0; l < 16; l++) v3[l] = LD(u16, (const char *)a + (n + 8) * 8, l);
    u16 v5[16]; for (int l = 0; l < 16; l++) v5[l] = (u16)1;
    int m6[16]; for (int l = 0; l < 16; l++) m6[l] = (int16_t)v3[l] <= (int16_t)v3[l];
    u16 v7[16]; for (int l = 0; l < 16; l++) v7[l] = m6[l] ? v2[l] : v3[l];
    int m8[16]; for (int l = 0; l < 16; l++) m8[l] = v1[l] <= v1[l];
    int m9[16]; for (int l = 0; l < 16; l++) m9[l] = (int16_t)v2[l] >= (int16_t)v1[l];
    int m10[16]; for (int l = 0; l < 16; l++) m10[l] = (int16_t)v7[l] > (int16_t)v7[l];
    u16 v11[16]; for (int l = 0; l < 16; l++) v11[l] = m10[l] ? v7[l] : v1[l];
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 0, l, v5[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 32, l, v7[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 64, l, v11[l]);
    return 0;
}
int64_t wl_15(const void *, void *, intptr_t);
static int64_t ref_wl_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 v1 = LD(u16, a, i + 0);
        u16 v2 = LD(u16, a, i + 100);
        u16 v3 = LD(u16, a, i + 200);
        int m4 = (int16_t)v3 >= (int16_t)v1;
        u16 v5 = m4 ? v1 : v1;
        u16 v6 = v5 ^ v5;
        int m7 = (int16_t)v2 < (int16_t)v6;
        u16 v8 = m4 ? v3 : v1;
        int m9 = v6 <= v3;
        u16 v10 = m9 ? v6 : v1;
        acc += v10;
    }
    return (int64_t)(u64)acc;
}
int64_t wl_16(const void *, void *, intptr_t);
static int64_t ref_wl_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        u32 v3 = LD(u32, a, i + 200);
        int m4 = v3 <= v3;
        u32 v5 = m4 ? v3 : v3;
        int m6 = v2 != 5;
        u32 v7 = m6 ? v1 : v2;
        ST(u32, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t wl_17(const void *, void *, intptr_t);
static int64_t ref_wl_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        float v1 = LD(float, a, i + 0);
        float v2 = LD(float, a, i + 100);
        int m3 = v2 <= v2;
        float v4 = m3 ? v2 : v2;
        int m5 = v2 <= v4;
        float v6 = m3 ? v2 : v2;
        ST(float, d, i, v6);
    }
    return (int64_t)(u64)acc;
}
int64_t wv_18(const void *, void *, intptr_t);
static int64_t ref_wv_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v1[32]; for (int l = 0; l < 32; l++) v1[l] = LD(u8, (const char *)a + (n + 1) * 8, l);
    u8 v2[32]; for (int l = 0; l < 32; l++) v2[l] = LD(u8, (const char *)a + (n + 5) * 8, l);
    u8 v3[32]; for (int l = 0; l < 32; l++) v3[l] = LD(u8, (const char *)a + (n + 9) * 8, l);
    u8 v5[32]; for (int l = 0; l < 32; l++) v5[l] = (u8)0;
    int m6[32]; for (int l = 0; l < 32; l++) m6[l] = v1[l] != v2[l];
    int m7[32]; for (int l = 0; l < 32; l++) m7[l] = v5[l] != v2[l];
    u8 v8[32]; for (int l = 0; l < 32; l++) v8[l] = (u8)(v1[l] & v5[l]);
    u8 v9[32]; for (int l = 0; l < 32; l++) v9[l] = m6[l] ? v1[l] : v2[l];
    u8 v10[32]; for (int l = 0; l < 32; l++) v10[l] = m6[l] ? v3[l] : v2[l];
    u8 v11[32]; for (int l = 0; l < 32; l++) v11[l] = m7[l] ? v5[l] : v2[l];
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 0, l, v9[l]);
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 32, l, v10[l]);
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 64, l, v11[l]);
    return 0;
}
int64_t wv_19(const void *, void *, intptr_t);
static int64_t ref_wv_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v1[16]; for (int l = 0; l < 16; l++) v1[l] = LD(u16, (const char *)a + (n + 0) * 8, l);
    u16 v2[16]; for (int l = 0; l < 16; l++) v2[l] = LD(u16, (const char *)a + (n + 5) * 8, l);
    u16 v3[16]; for (int l = 0; l < 16; l++) v3[l] = LD(u16, (const char *)a + (n + 8) * 8, l);
    u16 v4[16]; for (int l = 0; l < 16; l++) v4[l] = LD(u16, (const char *)a + (n + 12) * 8, l);
    u16 v5[16]; for (int l = 0; l < 16; l++) v5[l] = LD(u16, (const char *)a + (n + 17) * 8, l);
    u16 v7[16]; for (int l = 0; l < 16; l++) v7[l] = (u16)-100;
    int m8[16]; for (int l = 0; l < 16; l++) m8[l] = (int16_t)v7[l] > (int16_t)v7[l];
    u16 v9[16]; for (int l = 0; l < 16; l++) v9[l] = m8[l] ? v2[l] : v2[l];
    int m10[16]; for (int l = 0; l < 16; l++) m10[l] = (int16_t)v5[l] >= (int16_t)v7[l];
    u16 v11[16]; for (int l = 0; l < 16; l++) v11[l] = m10[l] ? v7[l] : v5[l];
    u16 v12[16]; for (int l = 0; l < 16; l++) v12[l] = (u16)(v5[l] ^ v5[l]);
    u16 v13[16]; for (int l = 0; l < 16; l++) v13[l] = (u16)(v9[l] ^ v5[l]);
    int m14[16]; for (int l = 0; l < 16; l++) m14[l] = v9[l] < v11[l];
    u16 v15[16]; for (int l = 0; l < 16; l++) v15[l] = (u16)(v12[l] - v12[l]);
    u16 v17[16]; for (int l = 0; l < 16; l++) v17[l] = m8[l] ? v11[l] : v13[l];
    u16 v18[16]; for (int l = 0; l < 16; l++) v18[l] = m14[l] ? v12[l] : v15[l];
    int m19[16]; for (int l = 0; l < 16; l++) m19[l] = v15[l] != v17[l];
    u16 v20[16]; for (int l = 0; l < 16; l++) v20[l] = m19[l] ? v12[l] : v12[l];
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 0, l, v17[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 32, l, v18[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 64, l, v20[l]);
    return 0;
}
int64_t wv_20(const void *, void *, intptr_t);
static int64_t ref_wv_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u64, (const char *)a + (n + 0) * 8, l);
    u64 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u64, (const char *)a + (n + 5) * 8, l);
    u64 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u64, (const char *)a + (n + 8) * 8, l);
    u64 v4[4]; for (int l = 0; l < 4; l++) v4[l] = LD(u64, (const char *)a + (n + 13) * 8, l);
    u64 v5[4]; for (int l = 0; l < 4; l++) v5[l] = LD(u64, (const char *)a + (n + 17) * 8, l);
    int m6[4]; for (int l = 0; l < 4; l++) m6[l] = v3[l] < v3[l];
    u64 v7[4]; for (int l = 0; l < 4; l++) v7[l] = m6[l] ? v5[l] : v1[l];
    int m8[4]; for (int l = 0; l < 4; l++) m8[l] = ((BF64(v7[l]) != BF64(v7[l]) || BF64(v5[l]) != BF64(v5[l])) || BF64(v7[l]) < BF64(v5[l]));
    u64 v10[4]; for (int l = 0; l < 4; l++) v10[l] = m8[l] ? v5[l] : v7[l];
    u64 v11[4]; for (int l = 0; l < 4; l++) v11[l] = m8[l] ? v7[l] : v5[l];
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 0, l, v7[l]);
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 32, l, v10[l]);
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 64, l, v11[l]);
    return 0;
}
int64_t wv_21(const void *, void *, intptr_t);
static int64_t ref_wv_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 9) * 8, l);
    int m4[8]; for (int l = 0; l < 8; l++) m4[l] = v2[l] > v2[l];
    int m5[8]; for (int l = 0; l < 8; l++) m5[l] = v1[l] >= v2[l];
    int m6[8]; for (int l = 0; l < 8; l++) m6[l] = (int32_t)v1[l] >= (int32_t)v1[l];
    u32 v7[8]; for (int l = 0; l < 8; l++) v7[l] = m5[l] ? v3[l] : v3[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v2[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v3[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v7[l]);
    return 0;
}
int64_t wv_22(const void *, void *, intptr_t);
static int64_t ref_wv_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 8) * 8, l);
    u32 v4[8]; for (int l = 0; l < 8; l++) v4[l] = LD(u32, (const char *)a + (n + 13) * 8, l);
    u32 v6[8]; for (int l = 0; l < 8; l++) v6[l] = (u32)-1;
    int m7[8]; for (int l = 0; l < 8; l++) m7[l] = v4[l] < v3[l];
    u32 v8[8]; for (int l = 0; l < 8; l++) v8[l] = m7[l] ? v3[l] : v6[l];
    int m9[8]; for (int l = 0; l < 8; l++) m9[l] = (int32_t)v1[l] < (int32_t)v8[l];
    u32 v11[8]; for (int l = 0; l < 8; l++) v11[l] = m7[l] ? v2[l] : v2[l];
    u32 v12[8]; for (int l = 0; l < 8; l++) v12[l] = m9[l] ? v8[l] : v1[l];
    u32 v13[8]; for (int l = 0; l < 8; l++) v13[l] = m7[l] ? v3[l] : v4[l];
    u32 v14[8]; for (int l = 0; l < 8; l++) v14[l] = m7[l] ? v6[l] : v12[l];
    int m15[8]; for (int l = 0; l < 8; l++) m15[l] = v12[l] > v6[l];
    int m16[8]; for (int l = 0; l < 8; l++) m16[l] = (int32_t)v12[l] >= (int32_t)v8[l];
    u32 v17[8]; for (int l = 0; l < 8; l++) v17[l] = m15[l] ? v8[l] : v8[l];
    u32 v18[8]; for (int l = 0; l < 8; l++) v18[l] = m16[l] ? v12[l] : v8[l];
    u32 v19[8]; for (int l = 0; l < 8; l++) v19[l] = m15[l] ? v12[l] : v6[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v17[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v18[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v19[l]);
    return 0;
}
int64_t wl_23(const void *, void *, intptr_t);
static int64_t ref_wl_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        int m3 = v1 > v1;
        u32 v4 = m3 ? v1 : v1;
        u32 v5 = v4 + v2;
        int m6 = v4 <= v5;
        u32 v7 = m6 ? v5 : v4;
        int m8 = v4 > v7;
        u32 v9 = m6 ? v4 : v5;
        u32 v10 = v9 - v5;
        int m11 = v7 < 0;
        u32 v12 = m11 ? v4 : v7;
        u32 v13 = v12 + v4;
        ST(u32, d, i, v13);
    }
    return (int64_t)(u64)acc;
}
int64_t wl_24(const void *, void *, intptr_t);
static int64_t ref_wl_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 v1 = LD(u16, a, i + 0);
        u16 v2 = LD(u16, a, i + 100);
        int m3 = v1 < 0;
        u16 v4 = m3 ? v2 : v1;
        int m5 = (int16_t)v1 > (int16_t)100;
        u16 v6 = m3 ? v1 : v1;
        u16 v7 = v6 - v4;
        int m8 = v7 >= v4;
        u16 v9 = m8 ? v4 : v1;
        int m10 = v7 > v6;
        u16 v11 = m10 ? v2 : v4;
        acc += v11;
    }
    return (int64_t)(u64)acc;
}
int64_t wl_25(const void *, void *, intptr_t);
static int64_t ref_wl_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u64 v1 = LD(u64, a, i + 0);
        u64 v2 = LD(u64, a, i + 100);
        u64 v3 = LD(u64, a, i + 200);
        int m4 = v1 < 1;
        u64 v5 = m4 ? v2 : v2;
        int m6 = v2 > 0;
        u64 v7 = m6 ? v2 : v3;
        u64 v8 = v7 + v5;
        acc = v8 < acc ? v8 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wl_26(const void *, void *, intptr_t);
static int64_t ref_wl_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        u32 v3 = LD(u32, a, i + 200);
        int m4 = v3 != v3;
        u32 v5 = m4 ? v3 : v3;
        int m6 = (int32_t)v3 >= (int32_t)v2;
        u32 v7 = m4 ? v3 : v3;
        u32 v8 = v7 - v3;
        acc += v8;
    }
    return (int64_t)(u64)acc;
}
int64_t wl_27(const void *, void *, intptr_t);
static int64_t ref_wl_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 v1 = LD(u16, a, i + 0);
        u16 v2 = LD(u16, a, i + 100);
        int m3 = v2 > v1;
        u16 v4 = m3 ? v2 : v1;
        acc = v4 > acc ? v4 : acc;
        ST(u16, d, i, v4);
    }
    return (int64_t)(u64)acc;
}
int64_t wv_28(const void *, void *, intptr_t);
static int64_t ref_wv_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 9) * 8, l);
    u32 v4[8]; for (int l = 0; l < 8; l++) v4[l] = LD(u32, (const char *)a + (n + 13) * 8, l);
    u32 v6[8]; for (int l = 0; l < 8; l++) v6[l] = (u32)127;
    int m7[8]; for (int l = 0; l < 8; l++) m7[l] = v6[l] <= v1[l];
    u32 v8[8]; for (int l = 0; l < 8; l++) v8[l] = m7[l] ? v6[l] : v1[l];
    u32 v9[8]; for (int l = 0; l < 8; l++) v9[l] = m7[l] ? v1[l] : v6[l];
    int m10[8]; for (int l = 0; l < 8; l++) m10[l] = ((BF32(v3[l]) != BF32(v3[l]) || BF32(v3[l]) != BF32(v3[l])) || BF32(v3[l]) < BF32(v3[l]));
    u32 v11[8]; for (int l = 0; l < 8; l++) v11[l] = (u32)(v2[l] + v8[l]);
    u32 v12[8]; for (int l = 0; l < 8; l++) v12[l] = m10[l] ? v2[l] : v9[l];
    int m13[8]; for (int l = 0; l < 8; l++) m13[l] = v9[l] < v8[l];
    u32 v14[8]; for (int l = 0; l < 8; l++) v14[l] = m10[l] ? v8[l] : v9[l];
    u32 v15[8]; for (int l = 0; l < 8; l++) v15[l] = m7[l] ? v1[l] : v6[l];
    u32 v16[8]; for (int l = 0; l < 8; l++) v16[l] = m7[l] ? v6[l] : v1[l];
    u32 v17[8]; for (int l = 0; l < 8; l++) v17[l] = m7[l] ? v6[l] : v1[l];
    u32 v18[8]; for (int l = 0; l < 8; l++) v18[l] = m10[l] ? v3[l] : v4[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v16[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v17[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v18[l]);
    return 0;
}
int64_t wv_29(const void *, void *, intptr_t);
static int64_t ref_wv_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 5) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 8) * 8, l);
    int m4[8]; for (int l = 0; l < 8; l++) m4[l] = (int32_t)v1[l] <= (int32_t)v2[l];
    u32 v5[8]; for (int l = 0; l < 8; l++) v5[l] = m4[l] ? v1[l] : v2[l];
    u32 v6[8]; for (int l = 0; l < 8; l++) v6[l] = m4[l] ? v1[l] : v2[l];
    int m7[8]; for (int l = 0; l < 8; l++) m7[l] = (int32_t)v2[l] > (int32_t)v1[l];
    int m8[8]; for (int l = 0; l < 8; l++) m8[l] = (int32_t)v1[l] <= (int32_t)v5[l];
    int m9[8]; for (int l = 0; l < 8; l++) m9[l] = v5[l] < v5[l];
    u32 v10[8]; for (int l = 0; l < 8; l++) v10[l] = (u32)(v5[l] & v3[l]);
    u32 v11[8]; for (int l = 0; l < 8; l++) v11[l] = m8[l] ? v5[l] : v1[l];
    u32 v12[8]; for (int l = 0; l < 8; l++) v12[l] = m8[l] ? v3[l] : v5[l];
    u32 v13[8]; for (int l = 0; l < 8; l++) v13[l] = m7[l] ? v10[l] : v12[l];
    int m14[8]; for (int l = 0; l < 8; l++) m14[l] = v12[l] == v6[l];
    u32 v15[8]; for (int l = 0; l < 8; l++) v15[l] = m8[l] ? v1[l] : v5[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v12[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v13[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v15[l]);
    return 0;
}
int64_t wl_30(const void *, void *, intptr_t);
static int64_t ref_wl_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        u32 v3 = LD(u32, a, i + 200);
        int m4 = (int32_t)v1 <= (int32_t)v1;
        u32 v5 = m4 ? v2 : v3;
        int m6 = v3 == 5;
        u32 v7 = m4 ? v1 : v1;
        int m8 = (int32_t)v7 < (int32_t)0;
        u32 v9 = m6 ? v3 : v3;
        int m10 = (int32_t)v9 > (int32_t)100;
        u32 v11 = m10 ? v9 : v9;
        u32 v12 = v11 - v9;
        acc += v12;
    }
    return (int64_t)(u64)acc;
}
int64_t wv_31(const void *, void *, intptr_t);
static int64_t ref_wv_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v1[16]; for (int l = 0; l < 16; l++) v1[l] = LD(u16, (const char *)a + (n + 0) * 8, l);
    u16 v2[16]; for (int l = 0; l < 16; l++) v2[l] = LD(u16, (const char *)a + (n + 4) * 8, l);
    u16 v3[16]; for (int l = 0; l < 16; l++) v3[l] = LD(u16, (const char *)a + (n + 8) * 8, l);
    u16 v4[16]; for (int l = 0; l < 16; l++) v4[l] = LD(u16, (const char *)a + (n + 12) * 8, l);
    u16 v5[16]; for (int l = 0; l < 16; l++) v5[l] = LD(u16, (const char *)a + (n + 16) * 8, l);
    int m6[16]; for (int l = 0; l < 16; l++) m6[l] = v5[l] > v2[l];
    int m7[16]; for (int l = 0; l < 16; l++) m7[l] = v5[l] != v5[l];
    u16 v8[16]; for (int l = 0; l < 16; l++) v8[l] = m7[l] ? v1[l] : v2[l];
    int m9[16]; for (int l = 0; l < 16; l++) m9[l] = v4[l] <= v2[l];
    int m10[16]; for (int l = 0; l < 16; l++) m10[l] = (int16_t)v3[l] >= (int16_t)v8[l];
    u16 v11[16]; for (int l = 0; l < 16; l++) v11[l] = m10[l] ? v8[l] : v3[l];
    u16 v12[16]; for (int l = 0; l < 16; l++) v12[l] = m7[l] ? v11[l] : v11[l];
    u16 v13[16]; for (int l = 0; l < 16; l++) v13[l] = m10[l] ? v8[l] : v3[l];
    int m14[16]; for (int l = 0; l < 16; l++) m14[l] = (int16_t)v12[l] > (int16_t)v13[l];
    u16 v15[16]; for (int l = 0; l < 16; l++) v15[l] = m10[l] ? v8[l] : v3[l];
    u16 v16[16]; for (int l = 0; l < 16; l++) v16[l] = m14[l] ? v12[l] : v13[l];
    u16 v17[16]; for (int l = 0; l < 16; l++) v17[l] = m9[l] ? v15[l] : v15[l];
    u16 v18[16]; for (int l = 0; l < 16; l++) v18[l] = m14[l] ? v12[l] : v13[l];
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 0, l, v16[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 32, l, v17[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 64, l, v18[l]);
    return 0;
}
int64_t wv_32(const void *, void *, intptr_t);
static int64_t ref_wv_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u64, (const char *)a + (n + 0) * 8, l);
    u64 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u64, (const char *)a + (n + 5) * 8, l);
    u64 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u64, (const char *)a + (n + 8) * 8, l);
    u64 v4[4]; for (int l = 0; l < 4; l++) v4[l] = LD(u64, (const char *)a + (n + 12) * 8, l);
    u64 v5[4]; for (int l = 0; l < 4; l++) v5[l] = LD(u64, (const char *)a + (n + 16) * 8, l);
    int m6[4]; for (int l = 0; l < 4; l++) m6[l] = (!(BF64(v4[l]) != BF64(v4[l]) || BF64(v2[l]) != BF64(v2[l])) && BF64(v4[l]) == BF64(v2[l]));
    int m7[4]; for (int l = 0; l < 4; l++) m7[l] = v5[l] > v5[l];
    int m8[4]; for (int l = 0; l < 4; l++) m8[l] = v5[l] >= v5[l];
    int m9[4]; for (int l = 0; l < 4; l++) m9[l] = (!(BF64(v3[l]) != BF64(v3[l]) || BF64(v3[l]) != BF64(v3[l])) && BF64(v3[l]) > BF64(v3[l]));
    int m10[4]; for (int l = 0; l < 4; l++) m10[l] = ((BF64(v3[l]) != BF64(v3[l]) || BF64(v1[l]) != BF64(v1[l])) || BF64(v3[l]) > BF64(v1[l]));
    int m11[4]; for (int l = 0; l < 4; l++) m11[l] = v5[l] > v5[l];
    u64 v12[4]; for (int l = 0; l < 4; l++) v12[l] = m10[l] ? v3[l] : v1[l];
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 0, l, v4[l]);
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 32, l, v5[l]);
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 64, l, v12[l]);
    return 0;
}
int64_t wv_33(const void *, void *, intptr_t);
static int64_t ref_wv_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u32, (const char *)a + (n + 2) * 8, l);
    u32 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v4[4]; for (int l = 0; l < 4; l++) v4[l] = LD(u32, (const char *)a + (n + 6) * 8, l);
    int m5[4]; for (int l = 0; l < 4; l++) m5[l] = (!(BF32(v3[l]) != BF32(v3[l]) || BF32(v2[l]) != BF32(v2[l])) && BF32(v3[l]) != BF32(v2[l]));
    u32 v6[4]; for (int l = 0; l < 4; l++) v6[l] = m5[l] ? v2[l] : v3[l];
    int m7[4]; for (int l = 0; l < 4; l++) m7[l] = (!(BF32(v4[l]) != BF32(v4[l]) || BF32(v3[l]) != BF32(v3[l])) && BF32(v4[l]) < BF32(v3[l]));
    u32 v8[4]; for (int l = 0; l < 4; l++) v8[l] = m7[l] ? v6[l] : v3[l];
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 0, l, v4[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 16, l, v6[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 32, l, v8[l]);
    return 0;
}
int64_t wv_34(const void *, void *, intptr_t);
static int64_t ref_wv_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u64, (const char *)a + (n + 0) * 8, l);
    u64 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u64, (const char *)a + (n + 4) * 8, l);
    u64 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u64, (const char *)a + (n + 9) * 8, l);
    u64 v5[4]; for (int l = 0; l < 4; l++) v5[l] = (u64)7;
    int m6[4]; for (int l = 0; l < 4; l++) m6[l] = v2[l] <= v2[l];
    u64 v7[4]; for (int l = 0; l < 4; l++) v7[l] = m6[l] ? v5[l] : v2[l];
    u64 v8[4]; for (int l = 0; l < 4; l++) v8[l] = m6[l] ? v2[l] : v2[l];
    int m9[4]; for (int l = 0; l < 4; l++) m9[l] = v5[l] < v7[l];
    u64 v10[4]; for (int l = 0; l < 4; l++) v10[l] = m6[l] ? v2[l] : v2[l];
    u64 v11[4]; for (int l = 0; l < 4; l++) v11[l] = m6[l] ? v5[l] : v7[l];
    u64 v12[4]; for (int l = 0; l < 4; l++) v12[l] = m9[l] ? v5[l] : v7[l];
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 0, l, v10[l]);
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 32, l, v11[l]);
    for (int l = 0; l < 4; l++) ST(u64, (char *)d + 64, l, v12[l]);
    return 0;
}
int64_t wv_35(const void *, void *, intptr_t);
static int64_t ref_wv_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v1[16]; for (int l = 0; l < 16; l++) v1[l] = LD(u16, (const char *)a + (n + 1) * 8, l);
    u16 v2[16]; for (int l = 0; l < 16; l++) v2[l] = LD(u16, (const char *)a + (n + 5) * 8, l);
    u16 v3[16]; for (int l = 0; l < 16; l++) v3[l] = LD(u16, (const char *)a + (n + 8) * 8, l);
    u16 v4[16]; for (int l = 0; l < 16; l++) v4[l] = LD(u16, (const char *)a + (n + 13) * 8, l);
    u16 v5[16]; for (int l = 0; l < 16; l++) v5[l] = LD(u16, (const char *)a + (n + 17) * 8, l);
    u16 v7[16]; for (int l = 0; l < 16; l++) v7[l] = (u16)1;
    int m8[16]; for (int l = 0; l < 16; l++) m8[l] = (int16_t)v4[l] > (int16_t)v3[l];
    u16 v9[16]; for (int l = 0; l < 16; l++) v9[l] = m8[l] ? v2[l] : v4[l];
    u16 v10[16]; for (int l = 0; l < 16; l++) v10[l] = m8[l] ? v4[l] : v3[l];
    u16 v11[16]; for (int l = 0; l < 16; l++) v11[l] = m8[l] ? v4[l] : v3[l];
    u16 v13[16]; for (int l = 0; l < 16; l++) v13[l] = m8[l] ? v7[l] : v11[l];
    u16 v14[16]; for (int l = 0; l < 16; l++) v14[l] = m8[l] ? v3[l] : v4[l];
    int m15[16]; for (int l = 0; l < 16; l++) m15[l] = (int16_t)v13[l] <= (int16_t)v13[l];
    u16 v16[16]; for (int l = 0; l < 16; l++) v16[l] = m8[l] ? v4[l] : v3[l];
    int m17[16]; for (int l = 0; l < 16; l++) m17[l] = (int16_t)v14[l] < (int16_t)v16[l];
    u16 v18[16]; for (int l = 0; l < 16; l++) v18[l] = m17[l] ? v16[l] : v14[l];
    int m19[16]; for (int l = 0; l < 16; l++) m19[l] = (int16_t)v13[l] > (int16_t)v16[l];
    u16 v20[16]; for (int l = 0; l < 16; l++) v20[l] = m17[l] ? v16[l] : v14[l];
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 0, l, v16[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 32, l, v18[l]);
    for (int l = 0; l < 16; l++) ST(u16, (char *)d + 64, l, v20[l]);
    return 0;
}
int64_t wv_36(const void *, void *, intptr_t);
static int64_t ref_wv_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u32, (const char *)a + (n + 3) * 8, l);
    u32 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v5[4]; for (int l = 0; l < 4; l++) v5[l] = (u32)100;
    int m6[4]; for (int l = 0; l < 4; l++) m6[l] = v3[l] < v2[l];
    int m7[4]; for (int l = 0; l < 4; l++) m7[l] = v2[l] <= v3[l];
    u32 v8[4]; for (int l = 0; l < 4; l++) v8[l] = m7[l] ? v3[l] : v2[l];
    u32 v9[4]; for (int l = 0; l < 4; l++) v9[l] = (u32)(v8[l] | v2[l]);
    u32 v10[4]; for (int l = 0; l < 4; l++) v10[l] = (u32)(v9[l] | v8[l]);
    int m11[4]; for (int l = 0; l < 4; l++) m11[l] = v10[l] == v5[l];
    u32 v12[4]; for (int l = 0; l < 4; l++) v12[l] = m7[l] ? v5[l] : v5[l];
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 0, l, v9[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 16, l, v10[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 32, l, v12[l]);
    return 0;
}
int64_t wv_37(const void *, void *, intptr_t);
static int64_t ref_wv_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u16, (const char *)a + (n + 0) * 8, l);
    u16 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u16, (const char *)a + (n + 2) * 8, l);
    u16 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u16, (const char *)a + (n + 5) * 8, l);
    int m4[8]; for (int l = 0; l < 8; l++) m4[l] = v2[l] != v3[l];
    u16 v5[8]; for (int l = 0; l < 8; l++) v5[l] = m4[l] ? v3[l] : v2[l];
    u16 v7[8]; for (int l = 0; l < 8; l++) v7[l] = m4[l] ? v3[l] : v2[l];
    u16 v8[8]; for (int l = 0; l < 8; l++) v8[l] = m4[l] ? v2[l] : v3[l];
    int m9[8]; for (int l = 0; l < 8; l++) m9[l] = (int16_t)v3[l] > (int16_t)v8[l];
    u16 v10[8]; for (int l = 0; l < 8; l++) v10[l] = m9[l] ? v3[l] : v8[l];
    for (int l = 0; l < 8; l++) ST(u16, (char *)d + 0, l, v7[l]);
    for (int l = 0; l < 8; l++) ST(u16, (char *)d + 16, l, v8[l]);
    for (int l = 0; l < 8; l++) ST(u16, (char *)d + 32, l, v10[l]);
    return 0;
}
int64_t wv_38(const void *, void *, intptr_t);
static int64_t ref_wv_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 5) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 8) * 8, l);
    u32 v4[8]; for (int l = 0; l < 8; l++) v4[l] = LD(u32, (const char *)a + (n + 13) * 8, l);
    int m5[8]; for (int l = 0; l < 8; l++) m5[l] = (!(BF32(v3[l]) != BF32(v3[l]) || BF32(v3[l]) != BF32(v3[l])) && BF32(v3[l]) < BF32(v3[l]));
    u32 v6[8]; for (int l = 0; l < 8; l++) v6[l] = m5[l] ? v3[l] : v3[l];
    u32 v7[8]; for (int l = 0; l < 8; l++) v7[l] = m5[l] ? v3[l] : v3[l];
    u32 v8[8]; for (int l = 0; l < 8; l++) v8[l] = m5[l] ? v1[l] : v2[l];
    int m9[8]; for (int l = 0; l < 8; l++) m9[l] = v8[l] <= v2[l];
    u32 v10[8]; for (int l = 0; l < 8; l++) v10[l] = m9[l] ? v1[l] : v2[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v7[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v8[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v10[l]);
    return 0;
}
int64_t wl_39(const void *, void *, intptr_t);
static int64_t ref_wl_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u64 v1 = LD(u64, a, i + 0);
        u64 v2 = LD(u64, a, i + 100);
        int m3 = v2 <= 0;
        u64 v4 = m3 ? v2 : v2;
        int m5 = v4 <= 100;
        u64 v6 = m3 ? v2 : v1;
        u64 v7 = v6 - v2;
        int m8 = v2 > v6;
        u64 v9 = m5 ? v4 : v4;
        u64 v10 = v9 ^ v2;
        ST(u64, d, i, v10);
    }
    return (int64_t)(u64)acc;
}
int64_t wl_40(const void *, void *, intptr_t);
static int64_t ref_wl_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 v1 = LD(u32, a, i + 0);
        u32 v2 = LD(u32, a, i + 100);
        u32 v3 = LD(u32, a, i + 200);
        int m4 = (int32_t)v3 >= (int32_t)127;
        u32 v5 = m4 ? v1 : v2;
        int m6 = (int32_t)v2 < (int32_t)v1;
        u32 v7 = m4 ? v3 : v3;
        ST(u32, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t wv_41(const void *, void *, intptr_t);
static int64_t ref_wv_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u32, (const char *)a + (n + 1) * 8, l);
    u32 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u32, (const char *)a + (n + 2) * 8, l);
    u32 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v4[4]; for (int l = 0; l < 4; l++) v4[l] = LD(u32, (const char *)a + (n + 6) * 8, l);
    int m5[4]; for (int l = 0; l < 4; l++) m5[l] = (!(BF32(v1[l]) != BF32(v1[l]) || BF32(v1[l]) != BF32(v1[l])) && BF32(v1[l]) <= BF32(v1[l]));
    int m6[4]; for (int l = 0; l < 4; l++) m6[l] = v3[l] >= v3[l];
    u32 v7[4]; for (int l = 0; l < 4; l++) v7[l] = m6[l] ? v1[l] : v1[l];
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 0, l, v3[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 16, l, v4[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 32, l, v7[l]);
    return 0;
}
int64_t wl_42(const void *, void *, intptr_t);
static int64_t ref_wl_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 v1 = LD(u8, a, i + 0);
        u8 v2 = LD(u8, a, i + 100);
        u8 v3 = LD(u8, a, i + 200);
        int m4 = v3 != v3;
        u8 v5 = m4 ? v1 : v3;
        u8 v6 = v5 - v5;
        int m7 = v3 < v6;
        u8 v8 = m7 ? v3 : v2;
        u8 v9 = v8 + v8;
        ST(u8, d, i, v9);
    }
    return (int64_t)(u64)acc;
}
int64_t wv_43(const void *, void *, intptr_t);
static int64_t ref_wv_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[8]; for (int l = 0; l < 8; l++) v1[l] = LD(u32, (const char *)a + (n + 0) * 8, l);
    u32 v2[8]; for (int l = 0; l < 8; l++) v2[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v3[8]; for (int l = 0; l < 8; l++) v3[l] = LD(u32, (const char *)a + (n + 8) * 8, l);
    u32 v4[8]; for (int l = 0; l < 8; l++) v4[l] = LD(u32, (const char *)a + (n + 13) * 8, l);
    u32 v5[8]; for (int l = 0; l < 8; l++) v5[l] = LD(u32, (const char *)a + (n + 16) * 8, l);
    int m6[8]; for (int l = 0; l < 8; l++) m6[l] = ((BF32(v3[l]) != BF32(v3[l]) || BF32(v1[l]) != BF32(v1[l])) || BF32(v3[l]) <= BF32(v1[l]));
    u32 v7[8]; for (int l = 0; l < 8; l++) v7[l] = m6[l] ? v2[l] : v5[l];
    u32 v8[8]; for (int l = 0; l < 8; l++) v8[l] = m6[l] ? v3[l] : v1[l];
    int m9[8]; for (int l = 0; l < 8; l++) m9[l] = (int32_t)v7[l] >= (int32_t)v7[l];
    int m10[8]; for (int l = 0; l < 8; l++) m10[l] = (!(BF32(v3[l]) != BF32(v3[l]) || BF32(v1[l]) != BF32(v1[l])) && BF32(v3[l]) < BF32(v1[l]));
    u32 v11[8]; for (int l = 0; l < 8; l++) v11[l] = m9[l] ? v8[l] : v3[l];
    u32 v12[8]; for (int l = 0; l < 8; l++) v12[l] = m6[l] ? v1[l] : v3[l];
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 0, l, v8[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 32, l, v11[l]);
    for (int l = 0; l < 8; l++) ST(u32, (char *)d + 64, l, v12[l]);
    return 0;
}
int64_t wl_44(const void *, void *, intptr_t);
static int64_t ref_wl_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 v1 = LD(u16, a, i + 0);
        u16 v2 = LD(u16, a, i + 100);
        int m3 = (int16_t)v2 >= (int16_t)v1;
        u16 v4 = m3 ? v2 : v2;
        u16 v5 = v4 + v2;
        int m6 = (int16_t)v4 >= (int16_t)0;
        u16 v7 = m6 ? v4 : v1;
        int m8 = (int16_t)v2 >= (int16_t)v7;
        u16 v9 = m6 ? v4 : v4;
        u16 v10 = v9 - v5;
        acc = v10 < acc ? v10 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wv_45(const void *, void *, intptr_t);
static int64_t ref_wv_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v1[4]; for (int l = 0; l < 4; l++) v1[l] = LD(u32, (const char *)a + (n + 1) * 8, l);
    u32 v2[4]; for (int l = 0; l < 4; l++) v2[l] = LD(u32, (const char *)a + (n + 2) * 8, l);
    u32 v3[4]; for (int l = 0; l < 4; l++) v3[l] = LD(u32, (const char *)a + (n + 4) * 8, l);
    u32 v4[4]; for (int l = 0; l < 4; l++) v4[l] = LD(u32, (const char *)a + (n + 6) * 8, l);
    u32 v5[4]; for (int l = 0; l < 4; l++) v5[l] = LD(u32, (const char *)a + (n + 9) * 8, l);
    u32 v7[4]; for (int l = 0; l < 4; l++) v7[l] = (u32)-1;
    int m8[4]; for (int l = 0; l < 4; l++) m8[l] = (int32_t)v3[l] > (int32_t)v1[l];
    u32 v9[4]; for (int l = 0; l < 4; l++) v9[l] = m8[l] ? v1[l] : v3[l];
    u32 v10[4]; for (int l = 0; l < 4; l++) v10[l] = m8[l] ? v1[l] : v3[l];
    int m11[4]; for (int l = 0; l < 4; l++) m11[l] = ((BF32(v2[l]) != BF32(v2[l]) || BF32(v5[l]) != BF32(v5[l])) || BF32(v2[l]) > BF32(v5[l]));
    u32 v12[4]; for (int l = 0; l < 4; l++) v12[l] = m11[l] ? v2[l] : v5[l];
    u32 v13[4]; for (int l = 0; l < 4; l++) v13[l] = m8[l] ? v7[l] : v3[l];
    int m14[4]; for (int l = 0; l < 4; l++) m14[l] = v7[l] == v4[l];
    u32 v15[4]; for (int l = 0; l < 4; l++) v15[l] = m11[l] ? v2[l] : v5[l];
    int m16[4]; for (int l = 0; l < 4; l++) m16[l] = (int32_t)v13[l] < (int32_t)v10[l];
    u32 v17[4]; for (int l = 0; l < 4; l++) v17[l] = (u32)(v9[l] - v7[l]);
    int m18[4]; for (int l = 0; l < 4; l++) m18[l] = (int32_t)v13[l] > (int32_t)v7[l];
    u32 v19[4]; for (int l = 0; l < 4; l++) v19[l] = m18[l] ? v7[l] : v13[l];
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 0, l, v15[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 16, l, v17[l]);
    for (int l = 0; l < 4; l++) ST(u32, (char *)d + 32, l, v19[l]);
    return 0;
}
int64_t wv_46(const void *, void *, intptr_t);
static int64_t ref_wv_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v1[32]; for (int l = 0; l < 32; l++) v1[l] = LD(u8, (const char *)a + (n + 0) * 8, l);
    u8 v2[32]; for (int l = 0; l < 32; l++) v2[l] = LD(u8, (const char *)a + (n + 4) * 8, l);
    u8 v3[32]; for (int l = 0; l < 32; l++) v3[l] = LD(u8, (const char *)a + (n + 9) * 8, l);
    u8 v4[32]; for (int l = 0; l < 32; l++) v4[l] = LD(u8, (const char *)a + (n + 13) * 8, l);
    u8 v5[32]; for (int l = 0; l < 32; l++) v5[l] = LD(u8, (const char *)a + (n + 16) * 8, l);
    u8 v7[32]; for (int l = 0; l < 32; l++) v7[l] = (u8)100;
    int m8[32]; for (int l = 0; l < 32; l++) m8[l] = (int8_t)v5[l] > (int8_t)v4[l];
    u8 v9[32]; for (int l = 0; l < 32; l++) v9[l] = (u8)(v7[l] + v2[l]);
    u8 v10[32]; for (int l = 0; l < 32; l++) v10[l] = m8[l] ? v4[l] : v5[l];
    int m11[32]; for (int l = 0; l < 32; l++) m11[l] = (int8_t)v7[l] < (int8_t)v10[l];
    u8 v12[32]; for (int l = 0; l < 32; l++) v12[l] = m8[l] ? v5[l] : v4[l];
    u8 v13[32]; for (int l = 0; l < 32; l++) v13[l] = m11[l] ? v7[l] : v7[l];
    u8 v14[32]; for (int l = 0; l < 32; l++) v14[l] = m8[l] ? v5[l] : v4[l];
    u8 v15[32]; for (int l = 0; l < 32; l++) v15[l] = m8[l] ? v14[l] : v14[l];
    u8 v16[32]; for (int l = 0; l < 32; l++) v16[l] = m11[l] ? v7[l] : v10[l];
    u8 v17[32]; for (int l = 0; l < 32; l++) v17[l] = m8[l] ? v5[l] : v4[l];
    u8 v18[32]; for (int l = 0; l < 32; l++) v18[l] = m11[l] ? v7[l] : v10[l];
    int m19[32]; for (int l = 0; l < 32; l++) m19[l] = v14[l] > v17[l];
    u8 v20[32]; for (int l = 0; l < 32; l++) v20[l] = m19[l] ? v18[l] : v14[l];
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 0, l, v17[l]);
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 32, l, v18[l]);
    for (int l = 0; l < 32; l++) ST(u8, (char *)d + 64, l, v20[l]);
    return 0;
}
int64_t wl_47(const void *, void *, intptr_t);
static int64_t ref_wl_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 v1 = LD(u8, a, i + 0);
        u8 v2 = LD(u8, a, i + 100);
        int m3 = v1 >= 0;
        u8 v4 = m3 ? v1 : v1;
        int m5 = (int8_t)v4 > (int8_t)v4;
        u8 v6 = m5 ? v4 : v4;
        acc = v6 < acc ? v6 : acc;
    }
    return (int64_t)(u64)acc;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"wv_0", wv_0, ref_wv_0},
    {"wv_1", wv_1, ref_wv_1},
    {"wv_2", wv_2, ref_wv_2},
    {"wv_3", wv_3, ref_wv_3},
    {"wv_4", wv_4, ref_wv_4},
    {"wl_5", wl_5, ref_wl_5},
    {"wv_6", wv_6, ref_wv_6},
    {"wl_7", wl_7, ref_wl_7},
    {"wv_8", wv_8, ref_wv_8},
    {"wv_9", wv_9, ref_wv_9},
    {"wl_10", wl_10, ref_wl_10},
    {"wl_11", wl_11, ref_wl_11},
    {"wv_12", wv_12, ref_wv_12},
    {"wl_13", wl_13, ref_wl_13},
    {"wv_14", wv_14, ref_wv_14},
    {"wl_15", wl_15, ref_wl_15},
    {"wl_16", wl_16, ref_wl_16},
    {"wl_17", wl_17, ref_wl_17},
    {"wv_18", wv_18, ref_wv_18},
    {"wv_19", wv_19, ref_wv_19},
    {"wv_20", wv_20, ref_wv_20},
    {"wv_21", wv_21, ref_wv_21},
    {"wv_22", wv_22, ref_wv_22},
    {"wl_23", wl_23, ref_wl_23},
    {"wl_24", wl_24, ref_wl_24},
    {"wl_25", wl_25, ref_wl_25},
    {"wl_26", wl_26, ref_wl_26},
    {"wl_27", wl_27, ref_wl_27},
    {"wv_28", wv_28, ref_wv_28},
    {"wv_29", wv_29, ref_wv_29},
    {"wl_30", wl_30, ref_wl_30},
    {"wv_31", wv_31, ref_wv_31},
    {"wv_32", wv_32, ref_wv_32},
    {"wv_33", wv_33, ref_wv_33},
    {"wv_34", wv_34, ref_wv_34},
    {"wv_35", wv_35, ref_wv_35},
    {"wv_36", wv_36, ref_wv_36},
    {"wv_37", wv_37, ref_wv_37},
    {"wv_38", wv_38, ref_wv_38},
    {"wl_39", wl_39, ref_wl_39},
    {"wl_40", wl_40, ref_wl_40},
    {"wv_41", wv_41, ref_wv_41},
    {"wl_42", wl_42, ref_wl_42},
    {"wv_43", wv_43, ref_wv_43},
    {"wl_44", wl_44, ref_wl_44},
    {"wv_45", wv_45, ref_wv_45},
    {"wv_46", wv_46, ref_wv_46},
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
    printf("vec_select: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
