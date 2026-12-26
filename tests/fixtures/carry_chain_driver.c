/* Reference functions and checks of carry_chain.hir (generated file). */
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
int64_t ad_0(const void *, void *, intptr_t);
static int64_t ref_ad_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = LD(u64, a, 0), s = 0; for (; i < n - 3; i += 4) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 + v2;
    int v4 = v3 < v2;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < v3;
    u64 v8 = (u64)v7;
    u64 v9 = v5 + v8;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v10 + v11;
    int v13 = v12 < v11;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v9;
    int v16 = v15 < v9;
    u64 v17 = (u64)v16;
    u64 v18 = v17 | v14;
    ST(u64, d, i + 1, v15);
    u64 v19 = LD(u64, d, i + 2);
    u64 v20 = LD(u64, a, i + 2);
    u64 v21 = v19 + v20;
    int v22 = v21 < v19;
    u64 v23 = (u64)v22;
    u64 v24 = v21 + v18;
    int v25 = v24 < v21;
    u64 v26 = (u64)v25;
    u64 v27 = v26 ^ v23;
    ST(u64, d, i + 2, v24);
    u64 v28 = LD(u64, d, i + 3);
    u64 v29 = LD(u64, a, i + 3);
    u64 v30 = v28 + v29;
    int v31 = v30 < v29;
    u64 v32 = (u64)v31;
    u64 v33 = v30 + v27;
    int v34 = v33 < v27;
    u64 v35 = (u64)v34;
    u64 v36 = v32 + v35;
    ST(u64, d, i + 3, v33);
    cr = v36; } return (int64_t)cr;
}
int64_t mc_1(const void *, void *, intptr_t);
static int64_t ref_mc_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memmove((char *)d + 18, (char *)d + 37, 12);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    u64 v3 = LD(u64, d, 1);
    u64 v4 = (u64)(v3 * (u64)v1);
    ST(u64, d, 1, v4);
    u64 v5 = LD(u64, d, 18);
    u64 v6 = LD(u64, d, 15);
    u64 v7 = (u64)(v6 * (u64)v1);
    ST(u64, d, 15, v7);
    memcpy((char *)d + 54, (const char *)a + 39, 127);
    u64 v8 = LD(u64, d, 18);
    u64 v9 = (u64)(v8 ^ (u64)v2);
    ST(u64, d, 18, v9);
    u64 v10 = s * 31;
    u64 v11 = v10 + v9;
    s = v11; }
    return (int64_t)s;
}
int64_t ad_2(const void *, void *, intptr_t);
static int64_t ref_ad_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = LD(u64, a, 0) & 1, s = 0; for (; i < n - 1; i += 2) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 + v2;
    int v4 = v3 < v1;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < v3;
    u64 v8 = (u64)v7;
    u64 v9 = v5 | v8;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v10 + v11;
    int v13 = v12 < v10;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v9;
    int v16 = v15 < v9;
    int v17 = v15 < v10;
    u64 v18 = (u64)v17;
    u64 v19 = v14 ^ v18;
    ST(u64, d, i + 1, v15);
    cr = v19; } return (int64_t)cr;
}
int64_t mc_3(const void *, void *, intptr_t);
static int64_t ref_mc_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memmove((char *)d + 38, (char *)d + 1, 31);
    memcpy((char *)d + 11, (const char *)a + 35, 65);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = (u8)s;
    u8 v2 = LD(u8, a, i);
    u8 v3 = LD(u8, d, 8);
    u8 v4 = LD(u8, d, 21);
    u8 v5 = LD(u8, d, 1);
    u8 v6 = LD(u8, d, 21);
    u8 v7 = (u8)(v6 - (u64)v4);
    ST(u8, d, 21, v7);
    u8 v8 = LD(u8, d, 21);
    u8 v9 = LD(u8, d, 1);
    u8 v10 = (u8)(v9 + (u64)v3);
    ST(u8, d, 1, v10);
    u64 v11 = (u64)v10;
    u64 v12 = s * 31;
    u64 v13 = v12 + v11;
    s = v13; }
    return (int64_t)s;
}
int64_t mc_4(const void *, void *, intptr_t);
static int64_t ref_mc_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memmove((char *)d + 27, (char *)d + 52, 64);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = (u16)s;
    u16 v2 = LD(u16, a, i);
    u16 v3 = LD(u16, d, 12);
    u16 v4 = (u16)(v3 ^ (u64)v2);
    ST(u16, d, 12, v4);
    u16 v5 = LD(u16, d, 12);
    u16 v6 = LD(u16, d, 12);
    u16 v7 = (u16)(v6 ^ (u64)v2);
    ST(u16, d, 12, v7);
    u16 v8 = LD(u16, d, 12);
    u16 v9 = (u16)(v5 ^ v7);
    u16 v10 = LD(u16, d, 12);
    u16 v11 = LD(u16, d, 12);
    u16 v12 = LD(u16, d, i + 0);
    u16 v13 = LD(u16, d, 12);
    u64 v14 = (u64)v13;
    u64 v15 = s * 31;
    u64 v16 = v15 + v14;
    s = v16; }
    return (int64_t)s;
}
int64_t ad_5(const void *, void *, intptr_t);
static int64_t ref_ad_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 3; i += 4) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v2 + v1;
    int v4 = v3 < v1;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < v3;
    u64 v8 = (u64)v7;
    u64 v9 = v5 | v8;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v10 + v11;
    int v13 = v12 < v10;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v9;
    int v16 = v15 < v12;
    u64 v17 = (u64)v16;
    u64 v18 = v14 | v17;
    ST(u64, d, i + 1, v15);
    u64 v19 = LD(u64, d, i + 2);
    u64 v20 = LD(u64, a, i + 2);
    u64 v21 = v19 + 0x1ull;
    int v22 = v21 < 0x1ull;
    u64 v23 = (u64)v22;
    u64 v24 = v21 + v18;
    int v25 = v24 < v21;
    u64 v26 = (u64)v25;
    u64 v27 = v23 ^ v26;
    ST(u64, d, i + 2, v24);
    u64 v28 = LD(u64, d, i + 3);
    u64 v29 = LD(u64, a, i + 3);
    u64 v30 = v28 + v29;
    int v31 = v30 < v28;
    u64 v32 = (u64)v31;
    u64 v33 = v30 + v27;
    int v34 = v33 < v30;
    u64 v35 = (u64)v34;
    u64 v36 = v32 + v35;
    ST(u64, d, i + 3, v33);
    cr = v36; } return (int64_t)cr;
}
int64_t ad_6(const void *, void *, intptr_t);
static int64_t ref_ad_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 3; i += 4) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v2 + v1;
    int v4 = v3 < v1;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < v3;
    u64 v8 = (u64)v7;
    u64 v9 = v5 ^ v8;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v10 + 0xffffffffffffffffull;
    int v13 = v12 < 0xffffffffffffffffull;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v9;
    int v16 = v15 < v9;
    u64 v17 = (u64)v16;
    u64 v18 = v14 + v17;
    ST(u64, d, i + 1, v15);
    u64 v19 = LD(u64, d, i + 2);
    u64 v20 = LD(u64, a, i + 2);
    u64 v21 = v19 + v20;
    int v22 = v21 < v19;
    u64 v23 = (u64)v22;
    u64 v24 = v21 + v18;
    int v25 = v24 < v21;
    u64 v26 = (u64)v25;
    u64 v27 = v23 ^ v26;
    ST(u64, d, i + 2, v24);
    u64 v28 = LD(u64, d, i + 3);
    u64 v29 = LD(u64, a, i + 3);
    u64 v30 = v28 + v29;
    int v31 = v30 < v29;
    u64 v32 = (u64)v31;
    u64 v33 = v30 + v27;
    int v34 = v33 < v30;
    u64 v35 = (u64)v34;
    u64 v36 = v32 ^ v35;
    ST(u64, d, i + 3, v33);
    cr = v36; } return (int64_t)cr;
}
int64_t ad_7(const void *, void *, intptr_t);
static int64_t ref_ad_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = v2 & 1;
    u64 v4 = v1 - v2;
    int v5 = v1 < v2;
    u64 v6 = (u64)v5;
    u64 v7 = v4 - v1;
    int v8 = v4 < v1;
    u64 v9 = (u64)v8;
    u64 v10 = v6 + v9;
    ST(u64, d, 0, v7);
    u64 v11 = v7 - v2;
    u64 v12 = (v10 << 7 | v10 >> 57);
    u64 v13 = v12 ^ v7;
    u64 v14 = (v13 << 7 | v13 >> 57);
    u64 v15 = v14 ^ v11;
    return (int64_t)v15;
}
int64_t mc_8(const void *, void *, intptr_t);
static int64_t ref_mc_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memset((char *)d + 24, 0, 8);
    memcpy((char *)d + 50, (const char *)a + 54, 15);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = (u32)s;
    u32 v2 = LD(u32, a, i);
    u32 v3 = LD(u32, d, 10);
    u32 v4 = LD(u32, d, 10);
    u32 v5 = (u32)(v4 + (u64)v3);
    ST(u32, d, 10, v5);
    u64 v6 = (u64)v5;
    u64 v7 = s * 31;
    u64 v8 = v7 + v6;
    s = v8; }
    return (int64_t)s;
}
int64_t ad_9(const void *, void *, intptr_t);
static int64_t ref_ad_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = v1 + 0x1ull;
    int v8 = v7 < 0x1ull;
    u64 v9 = (u64)v8;
    u64 v10 = v5 + v2;
    int v11 = v10 < v2;
    u64 v12 = (u64)v11;
    u64 v13 = v10 + v9;
    int v14 = v13 < v10;
    u64 v15 = (u64)v14;
    u64 v16 = v12 | v15;
    u64 v17 = v13 * 7;
    u64 v18 = v3 + v6;
    int v19 = v18 < v3;
    u64 v20 = (u64)v19;
    u64 v21 = v18 + v16;
    int v22 = v21 < v16;
    u64 v23 = (u64)v22;
    u64 v24 = v20 | v23;
    u64 v25 = (v17 << 7 | v17 >> 57);
    u64 v26 = v25 ^ v24;
    u64 v27 = (v26 << 7 | v26 >> 57);
    u64 v28 = v27 ^ v7;
    u64 v29 = (v28 << 7 | v28 >> 57);
    u64 v30 = v29 ^ v13;
    u64 v31 = (v30 << 7 | v30 >> 57);
    u64 v32 = v31 ^ v21;
    return (int64_t)v32;
}
int64_t mc_10(const void *, void *, intptr_t);
static int64_t ref_mc_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memcpy((char *)d + 35, (const char *)a + 16, 24);
    memset((char *)d + 29, -1, 48);
    memset((char *)d + 16, -128, 5);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)(v2 ^ v2);
    u64 v4 = LD(u64, d, 11);
    memmove((char *)d + 20, (char *)d + 32, 33);
    u64 v5 = LD(u64, d, i + 40);
    u64 v6 = LD(u64, d, 11);
    u64 v7 = (u64)(v6 * (u64)v2);
    ST(u64, d, 11, v7);
    u64 v8 = LD(u64, d, 22);
    u64 v9 = (u64)(v8 ^ (u64)v7);
    ST(u64, d, 22, v9);
    memcpy((char *)d + 48, (const char *)a + 32, 2);
    u64 v10 = LD(u64, d, 1);
    u64 v11 = (u64)(v10 - (u64)v3);
    ST(u64, d, 1, v11);
    u64 v12 = s * 31;
    u64 v13 = v12 + v11;
    s = v13; }
    return (int64_t)s;
}
int64_t mc_11(const void *, void *, intptr_t);
static int64_t ref_mc_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memmove((char *)d + 44, (char *)d + 44, 5);
    memset((char *)d + 5, 127, 64);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    u64 v3 = LD(u64, d, 8);
    u64 v4 = (u64)(v3 * (u64)v2);
    ST(u64, d, 8, v4);
    u64 v5 = LD(u64, d, 12);
    u64 v6 = s * 31;
    u64 v7 = v6 + v5;
    s = v7; }
    return (int64_t)s;
}
int64_t ad_12(const void *, void *, intptr_t);
static int64_t ref_ad_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 1, s = 0; for (; i < n - 0; i += 1) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 + v2;
    int v4 = v3 < v1;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < cr;
    u64 v8 = (u64)v7;
    u64 v9 = v5 + v8;
    u64 v10 = v6 ^ v5;
    ST(u64, d, i + 0, v10);
    cr = v9; } return (int64_t)cr;
}
int64_t ad_13(const void *, void *, intptr_t);
static int64_t ref_ad_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = LD(u64, a, n + 6);
    u64 v8 = LD(u64, a, n + 7);
    u64 v9 = v1 - v5;
    int v10 = v1 < v5;
    u64 v11 = (u64)v10;
    ST(u64, d, 0, v9);
    u64 v12 = v2 - v6;
    int v13 = v2 < v6;
    u64 v14 = (u64)v13;
    u64 v15 = v12 - v11;
    int v16 = v12 < v11;
    u64 v17 = (u64)v16;
    u64 v18 = v14 | v17;
    u64 v19 = v15 ^ v17;
    ST(u64, d, 1, v19);
    u64 v20 = v3 - v7;
    int v21 = v3 < v7;
    u64 v22 = (u64)v21;
    u64 v23 = v20 - v18;
    int v24 = v20 < v18;
    u64 v25 = (u64)v24;
    u64 v26 = v25 ^ v22;
    u64 v27 = v4 - 0x1ull;
    int v28 = v4 < 0x1ull;
    u64 v29 = (u64)v28;
    u64 v30 = v27 - v26;
    int v31 = v27 < v26;
    u64 v32 = (u64)v31;
    u64 v33 = v29 + v32;
    u64 v34 = (v33 << 7 | v33 >> 57);
    u64 v35 = v34 ^ v9;
    u64 v36 = (v35 << 7 | v35 >> 57);
    u64 v37 = v36 ^ v19;
    u64 v38 = (v37 << 7 | v37 >> 57);
    u64 v39 = v38 ^ v23;
    u64 v40 = (v39 << 7 | v39 >> 57);
    u64 v41 = v40 ^ v30;
    return (int64_t)v41;
}
int64_t mc_14(const void *, void *, intptr_t);
static int64_t ref_mc_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    u64 v3 = LD(u64, d, 23);
    u64 v4 = (u64)(v3 - (u64)v2);
    ST(u64, d, 23, v4);
    u64 v5 = LD(u64, d, 21);
    u64 v6 = LD(u64, d, 23);
    u64 v7 = (u64)(v6 - (u64)v5);
    ST(u64, d, 23, v7);
    ST(u64, d, 23, v1);
    u64 v8 = LD(u64, d, 21);
    u64 v9 = (u64)(v8 + (u64)v7);
    ST(u64, d, 21, v9);
    u64 v10 = LD(u64, d, 21);
    u64 v11 = (u64)(v10 * (u64)v5);
    ST(u64, d, 21, v11);
    u64 v12 = s * 31;
    u64 v13 = v12 + v11;
    s = v13; }
    return (int64_t)s;
}
int64_t mc_15(const void *, void *, intptr_t);
static int64_t ref_mc_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memcpy((char *)d + 10, (const char *)a + 28, 127);
    memcpy((char *)d + 12, (const char *)a + 23, 33);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    u64 v3 = LD(u64, d, 10);
    u64 v4 = (u64)(v3 * (u64)v1);
    ST(u64, d, 10, v4);
    u64 v5 = LD(u64, d, 19);
    ST(u64, d, i + 0, v1);
    u64 v6 = LD(u64, d, 19);
    u64 v7 = s * 31;
    u64 v8 = v7 + v6;
    s = v8; }
    return (int64_t)s;
}
int64_t mc_16(const void *, void *, intptr_t);
static int64_t ref_mc_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memset((char *)d + 29, 0, 4);
    memset((char *)d + 32, 0, 31);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    ST(u64, d, 11, v2);
    u64 v3 = LD(u64, d, 2);
    u64 v4 = LD(u64, d, 2);
    ST(u64, d, i + 0, v3);
    u64 v5 = s * 31;
    u64 v6 = v5 + v4;
    s = v6; }
    return (int64_t)s;
}
int64_t mc_17(const void *, void *, intptr_t);
static int64_t ref_mc_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = (u16)s;
    u16 v2 = LD(u16, a, i);
    u16 v3 = LD(u16, d, 23);
    u16 v4 = (u16)(v3 * (u64)v1);
    ST(u16, d, 23, v4);
    u16 v5 = LD(u16, d, i + 40);
    u16 v6 = LD(u16, d, 20);
    u16 v7 = LD(u16, d, 23);
    u64 v8 = (u64)v7;
    u64 v9 = s * 31;
    u64 v10 = v9 + v8;
    s = v10; }
    return (int64_t)s;
}
int64_t ad_18(const void *, void *, intptr_t);
static int64_t ref_ad_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = v1 + v3;
    int v6 = v5 < v1;
    u64 v7 = (u64)v6;
    ST(u64, d, 0, v5);
    u64 v8 = v2 + v4;
    u64 v9 = v8 + v7;
    u64 v10 = (v5 << 7 | v5 >> 57);
    u64 v11 = v10 ^ v9;
    return (int64_t)v11;
}
int64_t ad_19(const void *, void *, intptr_t);
static int64_t ref_ad_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 0; i += 1) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 + 0x1ull;
    int v4 = v3 < 0x1ull;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < cr;
    u64 v8 = (u64)v7;
    u64 v9 = v5 | v8;
    ST(u64, d, i + 0, v6);
    cr = v9; } return (int64_t)cr;
}
int64_t ad_20(const void *, void *, intptr_t);
static int64_t ref_ad_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = LD(u64, a, n + 6);
    u64 v8 = LD(u64, a, n + 7);
    u64 v9 = LD(u64, a, n + 8);
    u64 v10 = LD(u64, a, n + 9);
    u64 v11 = LD(u64, a, n + 10);
    u64 v12 = LD(u64, a, n + 11);
    u64 v13 = v7 + v1;
    int v14 = v13 < v1;
    u64 v15 = (u64)v14;
    ST(u64, d, 0, v13);
    u64 v16 = v2 + v8;
    int v17 = v16 < v8;
    u64 v18 = (u64)v17;
    u64 v19 = v16 + v15;
    int v20 = v19 < v15;
    u64 v21 = (u64)v20;
    u64 v22 = v18 + v21;
    u64 v23 = v3 + v9;
    int v24 = v23 < v9;
    u64 v25 = (u64)v24;
    u64 v26 = v23 + v22;
    int v27 = v26 < v23;
    u64 v28 = (u64)v27;
    u64 v29 = v28 | v25;
    ST(u64, d, 2, v26);
    u64 v30 = v4 + 0x309ull;
    int v31 = v30 < 0x309ull;
    u64 v32 = (u64)v31;
    u64 v33 = v30 + v29;
    int v34 = v33 < v30;
    u64 v35 = (u64)v34;
    u64 v36 = v32 | v35;
    ST(u64, d, 3, v33);
    u64 v37 = v5 + v11;
    int v38 = v37 < v11;
    u64 v39 = (u64)v38;
    u64 v40 = v37 + v36;
    int v41 = v40 < v37;
    u64 v42 = (u64)v41;
    u64 v43 = v39 + v42;
    u64 v44 = v6 + v12;
    u64 v45 = v44 + v43;
    ST(u64, d, 5, v45);
    u64 v46 = v13 + v7;
    int v47 = v46 < v7;
    u64 v48 = (u64)v47;
    u64 v49 = v19 + 0x8000000000000000ull;
    int v50 = v49 < 0x8000000000000000ull;
    u64 v51 = (u64)v50;
    u64 v52 = v49 + v48;
    int v53 = v52 < v48;
    int v54 = v52 < v19;
    u64 v55 = (u64)v54;
    u64 v56 = v55 | v51;
    u64 v57 = v9 + v26;
    int v58 = v57 < v26;
    u64 v59 = (u64)v58;
    u64 v60 = v57 + v56;
    int v61 = v60 < v56;
    u64 v62 = (u64)v61;
    u64 v63 = v59 + v62;
    u64 v64 = v33 + 0x8000000000000000ull;
    int v65 = v64 < 0x8000000000000000ull;
    u64 v66 = (u64)v65;
    u64 v67 = v64 + v63;
    int v68 = v67 < v63;
    u64 v69 = (u64)v68;
    u64 v70 = v66 ^ v69;
    ST(u64, d, 3, v67);
    u64 v71 = v40 + v11;
    int v72 = v71 < v11;
    u64 v73 = (u64)v72;
    u64 v74 = v71 + v70;
    int v75 = v74 < v70;
    u64 v76 = (u64)v75;
    u64 v77 = v76 + v73;
    u64 v78 = v74 * 7;
    u64 v79 = v45 + v12;
    u64 v80 = v79 + v77;
    u64 v81 = (v13 << 7 | v13 >> 57);
    u64 v82 = v81 ^ v19;
    u64 v83 = (v82 << 7 | v82 >> 57);
    u64 v84 = v83 ^ v26;
    u64 v85 = (v84 << 7 | v84 >> 57);
    u64 v86 = v85 ^ v33;
    u64 v87 = (v86 << 7 | v86 >> 57);
    u64 v88 = v87 ^ v40;
    u64 v89 = (v88 << 7 | v88 >> 57);
    u64 v90 = v89 ^ v45;
    u64 v91 = (v90 << 7 | v90 >> 57);
    u64 v92 = v91 ^ v78;
    u64 v93 = (v92 << 7 | v92 >> 57);
    u64 v94 = v93 ^ v46;
    u64 v95 = (v94 << 7 | v94 >> 57);
    u64 v96 = v95 ^ v52;
    u64 v97 = (v96 << 7 | v96 >> 57);
    u64 v98 = v97 ^ v60;
    u64 v99 = (v98 << 7 | v98 >> 57);
    u64 v100 = v99 ^ v67;
    u64 v101 = (v100 << 7 | v100 >> 57);
    u64 v102 = v101 ^ v74;
    u64 v103 = (v102 << 7 | v102 >> 57);
    u64 v104 = v103 ^ v80;
    return (int64_t)v104;
}
int64_t mc_21(const void *, void *, intptr_t);
static int64_t ref_mc_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = (u32)s;
    u32 v2 = LD(u32, a, i);
    u32 v3 = LD(u32, d, 16);
    u32 v4 = LD(u32, d, 11);
    u64 v5 = (u64)v4;
    u64 v6 = s * 31;
    u64 v7 = v6 + v5;
    s = v7; }
    return (int64_t)s;
}
int64_t mc_22(const void *, void *, intptr_t);
static int64_t ref_mc_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    u64 v3 = LD(u64, d, 4);
    u64 v4 = (u64)(v3 * (u64)v2);
    ST(u64, d, 4, v4);
    u64 v5 = LD(u64, d, i + 8);
    u64 v6 = s * 31;
    u64 v7 = v6 + v5;
    s = v7; }
    return (int64_t)s;
}
int64_t ad_23(const void *, void *, intptr_t);
static int64_t ref_ad_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = LD(u64, a, 0) & 1, s = 0; for (; i < n - 3; i += 4) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v2 + v1;
    int v4 = v3 < v2;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < v3;
    u64 v8 = (u64)v7;
    u64 v9 = v5 ^ v8;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v10 + v11;
    int v13 = v12 < v11;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v9;
    int v16 = v15 < v12;
    u64 v17 = (u64)v16;
    u64 v18 = v17 + v14;
    ST(u64, d, i + 1, v15);
    u64 v19 = LD(u64, d, i + 2);
    u64 v20 = LD(u64, a, i + 2);
    u64 v21 = v19 + v20;
    int v22 = v21 < v19;
    u64 v23 = (u64)v22;
    u64 v24 = v21 + v18;
    int v25 = v24 < v18;
    u64 v26 = (u64)v25;
    u64 v27 = v26 | v23;
    u64 v28 = v24 ^ v21;
    ST(u64, d, i + 2, v28);
    u64 v29 = LD(u64, d, i + 3);
    u64 v30 = LD(u64, a, i + 3);
    u64 v31 = v30 + v29;
    int v32 = v31 < v29;
    u64 v33 = (u64)v32;
    u64 v34 = v31 + v27;
    int v35 = v34 < v31;
    u64 v36 = (u64)v35;
    u64 v37 = v33 | v36;
    ST(u64, d, i + 3, v34);
    cr = v37; } return (int64_t)cr;
}
int64_t ad_24(const void *, void *, intptr_t);
static int64_t ref_ad_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = LD(u64, a, 0), s = 0; for (; i < n - 0; i += 1) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 + v2;
    int v4 = v3 < v2;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < v3;
    u64 v8 = (u64)v7;
    u64 v9 = v5 + v8;
    u64 v10 = v6 ^ v8;
    ST(u64, d, i + 0, v10);
    cr = v9; } return (int64_t)cr;
}
int64_t mc_25(const void *, void *, intptr_t);
static int64_t ref_mc_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memmove((char *)d + 22, (char *)d + 54, 1);
    memcpy((char *)d + 12, (const char *)a + 19, 0);
    memset((char *)d + 0, -1, 65);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    u64 v3 = LD(u64, d, 17);
    u64 v4 = (u64)(v3 * (u64)v2);
    ST(u64, d, 17, v4);
    u64 v5 = LD(u64, d, 17);
    u64 v6 = (u64)(v5 ^ (u64)v1);
    ST(u64, d, 17, v6);
    u64 v7 = LD(u64, d, 18);
    u64 v8 = LD(u64, d, 20);
    u64 v9 = (u64)(v8 * (u64)v6);
    ST(u64, d, 20, v9);
    ST(u64, d, 10, v1);
    ST(u64, d, i + 24, v4);
    ST(u64, d, i + 24, v9);
    u64 v10 = LD(u64, d, 20);
    u64 v11 = (u64)(v10 * (u64)v6);
    ST(u64, d, 20, v11);
    u64 v12 = LD(u64, d, 17);
    u64 v13 = (u64)(v12 ^ (u64)v6);
    ST(u64, d, 17, v13);
    memset((char *)d + 52, 0, 5);
    u64 v14 = s * 31;
    u64 v15 = v14 + v13;
    s = v15; }
    return (int64_t)s;
}
int64_t mc_26(const void *, void *, intptr_t);
static int64_t ref_mc_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memset((char *)d + 16, 1, 24);
    memset((char *)d + 17, 1, 127);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = (u16)s;
    ST(u16, d, 15, v1);
    ST(u16, d, i + 0, v1);
    u16 v2 = LD(u16, d, 15);
    u16 v3 = LD(u16, d, 15);
    u16 v4 = (u16)(v3 * (u64)v1);
    ST(u16, d, 15, v4);
    u64 v5 = (u64)v4;
    u64 v6 = s * 31;
    u64 v7 = v6 + v5;
    s = v7; }
    return (int64_t)s;
}
int64_t mc_27(const void *, void *, intptr_t);
static int64_t ref_mc_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    ST(u64, d, i + 0, v2);
    u64 v3 = LD(u64, d, 8);
    u64 v4 = (u64)(v3 * (u64)v2);
    ST(u64, d, 8, v4);
    u64 v5 = s * 31;
    u64 v6 = v5 + v4;
    s = v6; }
    return (int64_t)s;
}
int64_t ad_28(const void *, void *, intptr_t);
static int64_t ref_ad_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = LD(u64, a, n + 6);
    u64 v8 = LD(u64, a, n + 7);
    u64 v9 = v1 - v5;
    int v10 = v1 < v5;
    u64 v11 = (u64)v10;
    u64 v12 = v2 - v6;
    int v13 = v2 < v6;
    u64 v14 = (u64)v13;
    u64 v15 = v12 - v11;
    int v16 = v12 < v11;
    u64 v17 = (u64)v16;
    u64 v18 = v17 ^ v14;
    ST(u64, d, 1, v15);
    u64 v19 = v3 - v7;
    int v20 = v3 < v7;
    u64 v21 = (u64)v20;
    u64 v22 = v19 - v18;
    int v23 = v19 < v18;
    u64 v24 = (u64)v23;
    u64 v25 = v21 | v24;
    u64 v26 = v4 - v8;
    u64 v27 = v26 - v25;
    ST(u64, d, 3, v27);
    u64 v28 = v9 - v5;
    int v29 = v9 < v5;
    u64 v30 = (u64)v29;
    u64 v31 = v15 - v6;
    int v32 = v15 < v6;
    u64 v33 = (u64)v32;
    u64 v34 = v31 - v30;
    int v35 = v31 < v30;
    u64 v36 = (u64)v35;
    u64 v37 = v33 ^ v36;
    ST(u64, d, 1, v34);
    u64 v38 = v22 - v7;
    int v39 = v22 < v7;
    u64 v40 = (u64)v39;
    u64 v41 = v38 - v37;
    int v42 = v38 < v37;
    u64 v43 = (u64)v42;
    u64 v44 = v40 + v43;
    ST(u64, d, 2, v41);
    u64 v45 = v27 - v8;
    int v46 = v27 < v8;
    u64 v47 = (u64)v46;
    u64 v48 = v45 - v44;
    int v49 = v45 < v44;
    u64 v50 = (u64)v49;
    u64 v51 = v47 + v50;
    ST(u64, d, 3, v48);
    u64 v52 = (v9 << 7 | v9 >> 57);
    u64 v53 = v52 ^ v15;
    u64 v54 = (v53 << 7 | v53 >> 57);
    u64 v55 = v54 ^ v22;
    u64 v56 = (v55 << 7 | v55 >> 57);
    u64 v57 = v56 ^ v27;
    u64 v58 = (v57 << 7 | v57 >> 57);
    u64 v59 = v58 ^ v51;
    u64 v60 = (v59 << 7 | v59 >> 57);
    u64 v61 = v60 ^ v28;
    u64 v62 = (v61 << 7 | v61 >> 57);
    u64 v63 = v62 ^ v34;
    u64 v64 = (v63 << 7 | v63 >> 57);
    u64 v65 = v64 ^ v41;
    u64 v66 = (v65 << 7 | v65 >> 57);
    u64 v67 = v66 ^ v48;
    return (int64_t)v67;
}
int64_t ad_29(const void *, void *, intptr_t);
static int64_t ref_ad_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = LD(u64, a, n + 6);
    u64 v8 = LD(u64, a, n + 7);
    u64 v9 = v1 - v5;
    int v10 = v1 < v5;
    u64 v11 = (u64)v10;
    u64 v12 = v2 - v6;
    int v13 = v2 < v6;
    int v14 = v6 < v2;
    u64 v15 = (u64)v14;
    u64 v16 = v12 - v11;
    int v17 = v12 < v11;
    u64 v18 = (u64)v17;
    u64 v19 = v18 | v15;
    ST(u64, d, 1, v16);
    u64 v20 = v3 - 0xffffffffffffffffull;
    int v21 = v3 < 0xffffffffffffffffull;
    u64 v22 = (u64)v21;
    u64 v23 = v20 - v19;
    int v24 = v20 < v19;
    u64 v25 = (u64)v24;
    u64 v26 = v22 ^ v25;
    ST(u64, d, 2, v23);
    u64 v27 = v4 - v8;
    int v28 = v4 < v8;
    u64 v29 = (u64)v28;
    u64 v30 = v27 - v26;
    int v31 = v27 < v26;
    u64 v32 = (u64)v31;
    u64 v33 = v29 ^ v32;
    ST(u64, d, 3, v30);
    u64 v34 = v30 * 7;
    u64 v35 = (v34 << 7 | v34 >> 57);
    u64 v36 = v35 ^ v33;
    u64 v37 = (v36 << 7 | v36 >> 57);
    u64 v38 = v37 ^ v9;
    u64 v39 = (v38 << 7 | v38 >> 57);
    u64 v40 = v39 ^ v16;
    u64 v41 = (v40 << 7 | v40 >> 57);
    u64 v42 = v41 ^ v23;
    u64 v43 = (v42 << 7 | v42 >> 57);
    u64 v44 = v43 ^ v30;
    return (int64_t)v44;
}
int64_t ad_30(const void *, void *, intptr_t);
static int64_t ref_ad_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = v1 + v4;
    int v8 = v7 < v1;
    int v9 = v1 < v7;
    u64 v10 = (u64)v9;
    u64 v11 = v5 + v2;
    int v12 = v11 < v2;
    u64 v13 = (u64)v12;
    u64 v14 = v11 + v10;
    int v15 = v14 < v11;
    u64 v16 = (u64)v15;
    u64 v17 = v13 + v16;
    u64 v18 = v6 + v3;
    int v19 = v18 < v3;
    u64 v20 = (u64)v19;
    u64 v21 = v18 + v17;
    int v22 = v21 < v17;
    u64 v23 = (u64)v22;
    u64 v24 = v23 ^ v20;
    ST(u64, d, 2, v21);
    u64 v25 = v21 * 7;
    u64 v26 = v14 & 1;
    u64 v27 = v7 + v4;
    int v28 = v27 < v7;
    u64 v29 = (u64)v28;
    u64 v30 = v27 + v7;
    int v31 = v30 < v7;
    u64 v32 = (u64)v31;
    u64 v33 = v29 | v32;
    u64 v34 = v30 * 7;
    u64 v35 = v14 + 0x1ull;
    int v36 = v35 < v14;
    u64 v37 = (u64)v36;
    u64 v38 = v35 + v33;
    int v39 = v38 < v33;
    u64 v40 = (u64)v39;
    u64 v41 = v37 + v40;
    u64 v42 = v38 * 7;
    u64 v43 = v21 + v6;
    int v44 = v43 < v21;
    u64 v45 = (u64)v44;
    u64 v46 = v43 + v41;
    int v47 = v46 < v41;
    u64 v48 = (u64)v47;
    u64 v49 = v45 | v48;
    u64 v50 = v46 ^ v45;
    u64 v51 = (v25 << 7 | v25 >> 57);
    u64 v52 = v51 ^ v24;
    u64 v53 = (v52 << 7 | v52 >> 57);
    u64 v54 = v53 ^ v7;
    u64 v55 = (v54 << 7 | v54 >> 57);
    u64 v56 = v55 ^ v14;
    u64 v57 = (v56 << 7 | v56 >> 57);
    u64 v58 = v57 ^ v21;
    u64 v59 = (v58 << 7 | v58 >> 57);
    u64 v60 = v59 ^ v34;
    u64 v61 = (v60 << 7 | v60 >> 57);
    u64 v62 = v61 ^ v42;
    u64 v63 = (v62 << 7 | v62 >> 57);
    u64 v64 = v63 ^ v49;
    u64 v65 = (v64 << 7 | v64 >> 57);
    u64 v66 = v65 ^ v30;
    u64 v67 = (v66 << 7 | v66 >> 57);
    u64 v68 = v67 ^ v38;
    u64 v69 = (v68 << 7 | v68 >> 57);
    u64 v70 = v69 ^ v50;
    return (int64_t)v70;
}
int64_t ad_31(const void *, void *, intptr_t);
static int64_t ref_ad_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 3; i += 4) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 + v2;
    int v4 = v3 < v1;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < v3;
    u64 v8 = (u64)v7;
    u64 v9 = v8 ^ v5;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v11 + v10;
    int v13 = v12 < v10;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v9;
    int v16 = v15 < v9;
    u64 v17 = (u64)v16;
    u64 v18 = v14 ^ v17;
    ST(u64, d, i + 1, v15);
    u64 v19 = LD(u64, d, i + 2);
    u64 v20 = LD(u64, a, i + 2);
    u64 v21 = v20 + v19;
    int v22 = v21 < v20;
    u64 v23 = (u64)v22;
    u64 v24 = v21 + v18;
    int v25 = v24 < v18;
    u64 v26 = (u64)v25;
    u64 v27 = v23 ^ v26;
    ST(u64, d, i + 2, v24);
    u64 v28 = LD(u64, d, i + 3);
    u64 v29 = LD(u64, a, i + 3);
    u64 v30 = v28 + v29;
    int v31 = v30 < v29;
    u64 v32 = (u64)v31;
    u64 v33 = v30 + v27;
    int v34 = v33 < v27;
    u64 v35 = (u64)v34;
    u64 v36 = v35 + v32;
    ST(u64, d, i + 3, v33);
    cr = v36; } return (int64_t)cr;
}
int64_t mc_32(const void *, void *, intptr_t);
static int64_t ref_mc_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, a, i);
    u64 v3 = LD(u64, d, 15);
    u64 v4 = (u64)(v3 ^ (u64)v1);
    ST(u64, d, 15, v4);
    u64 v5 = (u64)(v4 ^ v2);
    u64 v6 = LD(u64, d, 15);
    u64 v7 = (u64)(v6 * (u64)v5);
    ST(u64, d, 15, v7);
    u64 v8 = LD(u64, d, 15);
    u64 v9 = s * 31;
    u64 v10 = v9 + v8;
    s = v10; }
    return (int64_t)s;
}
int64_t ad_33(const void *, void *, intptr_t);
static int64_t ref_ad_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 0; i += 1) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 - v2;
    int v4 = v1 < v2;
    u64 v5 = (u64)v4;
    u64 v6 = v3 - cr;
    int v7 = v3 < cr;
    u64 v8 = (u64)v7;
    u64 v9 = v8 ^ v5;
    ST(u64, d, i + 0, v6);
    cr = v9; } return (int64_t)cr;
}
int64_t ad_34(const void *, void *, intptr_t);
static int64_t ref_ad_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = v1 + v2;
    int v4 = v3 < v1;
    u64 v5 = (u64)v4;
    u64 v6 = (v5 << 7 | v5 >> 57);
    u64 v7 = v6 ^ v3;
    return (int64_t)v7;
}
int64_t ad_35(const void *, void *, intptr_t);
static int64_t ref_ad_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = v2 & 1;
    u64 v8 = v1 + 0x1ull;
    int v9 = v8 < 0x1ull;
    int v10 = v1 < v8;
    u64 v11 = (u64)v10;
    u64 v12 = v8 + 0x1ull;
    int v13 = v12 < 0x1ull;
    u64 v14 = (u64)v13;
    u64 v15 = v11 | v14;
    u64 v16 = v12 * 7;
    u64 v17 = v2 + v5;
    int v18 = v17 < v2;
    u64 v19 = (u64)v18;
    u64 v20 = v17 + v15;
    int v21 = v20 < v15;
    u64 v22 = (u64)v21;
    u64 v23 = v19 ^ v22;
    u64 v24 = v3 + v6;
    int v25 = v24 < v3;
    u64 v26 = (u64)v25;
    u64 v27 = v24 + v23;
    int v28 = v27 < v23;
    u64 v29 = (u64)v28;
    u64 v30 = v29 + v26;
    u64 v31 = (v16 << 7 | v16 >> 57);
    u64 v32 = v31 ^ v30;
    u64 v33 = (v32 << 7 | v32 >> 57);
    u64 v34 = v33 ^ v12;
    u64 v35 = (v34 << 7 | v34 >> 57);
    u64 v36 = v35 ^ v20;
    u64 v37 = (v36 << 7 | v36 >> 57);
    u64 v38 = v37 ^ v27;
    return (int64_t)v38;
}
int64_t ad_36(const void *, void *, intptr_t);
static int64_t ref_ad_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = v1 + v3;
    int v6 = v5 < v3;
    u64 v7 = (u64)v6;
    u64 v8 = v5 * 7;
    u64 v9 = v2 + 0xffffffffffffffffull;
    u64 v10 = v9 + v7;
    ST(u64, d, 1, v10);
    u64 v11 = v3 + v5;
    int v12 = v11 < v5;
    u64 v13 = (u64)v12;
    ST(u64, d, 0, v11);
    u64 v14 = v4 + v10;
    int v15 = v14 < v10;
    u64 v16 = (u64)v15;
    u64 v17 = v14 + v13;
    int v18 = v17 < v14;
    u64 v19 = (u64)v18;
    u64 v20 = v19 | v16;
    ST(u64, d, 1, v17);
    u64 v21 = (v8 << 7 | v8 >> 57);
    u64 v22 = v21 ^ v5;
    u64 v23 = (v22 << 7 | v22 >> 57);
    u64 v24 = v23 ^ v10;
    u64 v25 = (v24 << 7 | v24 >> 57);
    u64 v26 = v25 ^ v20;
    u64 v27 = (v26 << 7 | v26 >> 57);
    u64 v28 = v27 ^ v11;
    u64 v29 = (v28 << 7 | v28 >> 57);
    u64 v30 = v29 ^ v17;
    return (int64_t)v30;
}
int64_t ad_37(const void *, void *, intptr_t);
static int64_t ref_ad_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 0; i += 1) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 - v2;
    int v4 = v1 < v2;
    u64 v5 = (u64)v4;
    u64 v6 = v3 - cr;
    int v7 = v3 < cr;
    u64 v8 = (u64)v7;
    u64 v9 = v5 + v8;
    ST(u64, d, i + 0, v6);
    cr = v9; } return (int64_t)cr;
}
int64_t mc_38(const void *, void *, intptr_t);
static int64_t ref_mc_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = (u64)s;
    u64 v2 = LD(u64, d, 14);
    u64 v3 = LD(u64, d, 14);
    u64 v4 = (u64)(v3 * (u64)v1);
    ST(u64, d, 14, v4);
    u64 v5 = LD(u64, d, 14);
    u64 v6 = LD(u64, d, 14);
    u64 v7 = (u64)(v6 ^ (u64)v5);
    ST(u64, d, 14, v7);
    u64 v8 = LD(u64, d, 14);
    u64 v9 = (u64)(v8 ^ (u64)v1);
    ST(u64, d, 14, v9);
    u64 v10 = LD(u64, d, 8);
    u64 v11 = (u64)(v10 ^ (u64)v7);
    ST(u64, d, 8, v11);
    u64 v12 = s * 31;
    u64 v13 = v12 + v11;
    s = v13; }
    return (int64_t)s;
}
int64_t mc_39(const void *, void *, intptr_t);
static int64_t ref_mc_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memcpy((char *)d + 42, (const char *)a + 58, 100);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = (u16)s;
    u16 v2 = LD(u16, a, i);
    u16 v3 = LD(u16, d, 8);
    u16 v4 = LD(u16, d, 8);
    ST(u16, d, 21, v2);
    ST(u16, d, 8, v4);
    u64 v5 = (u64)v4;
    u64 v6 = s * 31;
    u64 v7 = v6 + v5;
    s = v7; }
    return (int64_t)s;
}
int64_t ad_40(const void *, void *, intptr_t);
static int64_t ref_ad_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = LD(u64, a, n + 6);
    u64 v8 = LD(u64, a, n + 7);
    u64 v9 = v5 + v1;
    int v10 = v9 < v5;
    u64 v11 = (u64)v10;
    u64 v12 = v6 + v2;
    int v13 = v12 < v6;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v11;
    int v16 = v15 < v11;
    u64 v17 = (u64)v16;
    u64 v18 = v17 | v14;
    u64 v19 = v3 + 0x309ull;
    int v20 = v19 < 0x309ull;
    u64 v21 = (u64)v20;
    u64 v22 = v19 + v18;
    int v23 = v22 < v19;
    u64 v24 = (u64)v23;
    u64 v25 = v21 + v24;
    ST(u64, d, 2, v22);
    u64 v26 = v4 + v8;
    int v27 = v26 < v8;
    u64 v28 = (u64)v27;
    u64 v29 = v26 + v25;
    int v30 = v29 < v25;
    u64 v31 = (u64)v30;
    u64 v32 = v28 | v31;
    u64 v33 = v29 ^ v26;
    ST(u64, d, 3, v33);
    u64 v34 = v9 - 0x309ull;
    int v35 = v9 < 0x309ull;
    int v36 = 0x309ull < v9;
    u64 v37 = (u64)v36;
    u64 v38 = v34 * 7;
    u64 v39 = v15 - v6;
    int v40 = v15 < v6;
    u64 v41 = (u64)v40;
    u64 v42 = v39 - v37;
    int v43 = v39 < v37;
    u64 v44 = (u64)v43;
    u64 v45 = v44 | v41;
    u64 v46 = v42 * 7;
    u64 v47 = v22 - v7;
    int v48 = v22 < v7;
    u64 v49 = (u64)v48;
    u64 v50 = v47 - v45;
    int v51 = v47 < v45;
    u64 v52 = (u64)v51;
    u64 v53 = v52 + v49;
    u64 v54 = v33 - v8;
    u64 v55 = v54 - v53;
    ST(u64, d, 3, v55);
    u64 v56 = (v32 << 7 | v32 >> 57);
    u64 v57 = v56 ^ v9;
    u64 v58 = (v57 << 7 | v57 >> 57);
    u64 v59 = v58 ^ v15;
    u64 v60 = (v59 << 7 | v59 >> 57);
    u64 v61 = v60 ^ v22;
    u64 v62 = (v61 << 7 | v61 >> 57);
    u64 v63 = v62 ^ v33;
    u64 v64 = (v63 << 7 | v63 >> 57);
    u64 v65 = v64 ^ v38;
    u64 v66 = (v65 << 7 | v65 >> 57);
    u64 v67 = v66 ^ v46;
    u64 v68 = (v67 << 7 | v67 >> 57);
    u64 v69 = v68 ^ v34;
    u64 v70 = (v69 << 7 | v69 >> 57);
    u64 v71 = v70 ^ v42;
    u64 v72 = (v71 << 7 | v71 >> 57);
    u64 v73 = v72 ^ v50;
    u64 v74 = (v73 << 7 | v73 >> 57);
    u64 v75 = v74 ^ v55;
    return (int64_t)v75;
}
int64_t ad_41(const void *, void *, intptr_t);
static int64_t ref_ad_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = LD(u64, a, n + 6);
    u64 v8 = LD(u64, a, n + 7);
    u64 v9 = v2 & 1;
    u64 v10 = v5 + v1;
    int v11 = v10 < v1;
    u64 v12 = (u64)v11;
    u64 v13 = v10 + v1;
    int v14 = v13 < v10;
    u64 v15 = (u64)v14;
    u64 v16 = v12 | v15;
    u64 v17 = v13 ^ v15;
    u64 v18 = v2 + v6;
    int v19 = v18 < v2;
    u64 v20 = (u64)v19;
    u64 v21 = v18 + v16;
    int v22 = v21 < v18;
    u64 v23 = (u64)v22;
    u64 v24 = v20 | v23;
    u64 v25 = v21 ^ v20;
    u64 v26 = v25 * 7;
    u64 v27 = v3 + 0x8000000000000000ull;
    int v28 = v27 < 0x8000000000000000ull;
    u64 v29 = (u64)v28;
    u64 v30 = v27 + v24;
    int v31 = v30 < v27;
    u64 v32 = (u64)v31;
    u64 v33 = v29 | v32;
    u64 v34 = v4 + v8;
    int v35 = v34 < v8;
    u64 v36 = (u64)v35;
    u64 v37 = v34 + v33;
    int v38 = v37 < v34;
    u64 v39 = (u64)v38;
    u64 v40 = v36 | v39;
    u64 v41 = v17 + v5;
    int v42 = v41 < v5;
    u64 v43 = (u64)v42;
    ST(u64, d, 0, v41);
    u64 v44 = v25 + v6;
    int v45 = v44 < v25;
    u64 v46 = (u64)v45;
    u64 v47 = v44 + v43;
    int v48 = v47 < v43;
    u64 v49 = (u64)v48;
    u64 v50 = v46 + v49;
    u64 v51 = v30 + 0x309ull;
    int v52 = v51 < 0x309ull;
    u64 v53 = (u64)v52;
    u64 v54 = v51 + v50;
    int v55 = v54 < v50;
    u64 v56 = (u64)v55;
    u64 v57 = v56 + v53;
    u64 v58 = v54 ^ v56;
    u64 v59 = v37 + v8;
    u64 v60 = v59 + v57;
    u64 v61 = (v26 << 7 | v26 >> 57);
    u64 v62 = v61 ^ v40;
    u64 v63 = (v62 << 7 | v62 >> 57);
    u64 v64 = v63 ^ v17;
    u64 v65 = (v64 << 7 | v64 >> 57);
    u64 v66 = v65 ^ v25;
    u64 v67 = (v66 << 7 | v66 >> 57);
    u64 v68 = v67 ^ v30;
    u64 v69 = (v68 << 7 | v68 >> 57);
    u64 v70 = v69 ^ v37;
    u64 v71 = (v70 << 7 | v70 >> 57);
    u64 v72 = v71 ^ v41;
    u64 v73 = (v72 << 7 | v72 >> 57);
    u64 v74 = v73 ^ v47;
    u64 v75 = (v74 << 7 | v74 >> 57);
    u64 v76 = v75 ^ v58;
    u64 v77 = (v76 << 7 | v76 >> 57);
    u64 v78 = v77 ^ v60;
    return (int64_t)v78;
}
int64_t ad_42(const void *, void *, intptr_t);
static int64_t ref_ad_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = v2 & 1;
    u64 v6 = v1 + v3;
    int v7 = v6 < v3;
    u64 v8 = (u64)v7;
    u64 v9 = v6 + v5;
    int v10 = v9 < v5;
    u64 v11 = (u64)v10;
    u64 v12 = v8 ^ v11;
    u64 v13 = v2 + 0x1ull;
    u64 v14 = v13 + v12;
    u64 v15 = v14 & 1;
    u64 v16 = v9 + v3;
    int v17 = v16 < v3;
    u64 v18 = (u64)v17;
    u64 v19 = v16 + v9;
    int v20 = v19 < v16;
    int v21 = v19 < v9;
    u64 v22 = (u64)v21;
    u64 v23 = v18 | v22;
    u64 v24 = v4 + v14;
    int v25 = v24 < v14;
    u64 v26 = (u64)v25;
    u64 v27 = v24 + v23;
    int v28 = v27 < v24;
    u64 v29 = (u64)v28;
    u64 v30 = v26 ^ v29;
    u64 v31 = (v9 << 7 | v9 >> 57);
    u64 v32 = v31 ^ v14;
    u64 v33 = (v32 << 7 | v32 >> 57);
    u64 v34 = v33 ^ v30;
    u64 v35 = (v34 << 7 | v34 >> 57);
    u64 v36 = v35 ^ v19;
    u64 v37 = (v36 << 7 | v36 >> 57);
    u64 v38 = v37 ^ v27;
    return (int64_t)v38;
}
int64_t ad_43(const void *, void *, intptr_t);
static int64_t ref_ad_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = LD(u64, a, n + 6);
    u64 v8 = LD(u64, a, n + 7);
    u64 v9 = v5 + v1;
    int v10 = v9 < v1;
    u64 v11 = (u64)v10;
    u64 v12 = v2 + v6;
    int v13 = v12 < v2;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v11;
    int v16 = v15 < v11;
    u64 v17 = (u64)v16;
    u64 v18 = v14 + v17;
    u64 v19 = v3 + v7;
    int v20 = v19 < v7;
    u64 v21 = (u64)v20;
    u64 v22 = v19 + v18;
    int v23 = v22 < v18;
    u64 v24 = (u64)v23;
    u64 v25 = v21 | v24;
    ST(u64, d, 2, v22);
    u64 v26 = v4 + v8;
    int v27 = v26 < v8;
    u64 v28 = (u64)v27;
    u64 v29 = v26 + v25;
    int v30 = v29 < v25;
    u64 v31 = (u64)v30;
    u64 v32 = v28 | v31;
    u64 v33 = v9 - v5;
    int v34 = v9 < v5;
    u64 v35 = (u64)v34;
    ST(u64, d, 0, v33);
    u64 v36 = v33 * 7;
    u64 v37 = v15 - v6;
    int v38 = v15 < v6;
    u64 v39 = (u64)v38;
    u64 v40 = v37 - v35;
    int v41 = v37 < v35;
    u64 v42 = (u64)v41;
    u64 v43 = v39 | v42;
    ST(u64, d, 1, v40);
    u64 v44 = v22 - v7;
    int v45 = v22 < v7;
    u64 v46 = (u64)v45;
    u64 v47 = v44 - v43;
    int v48 = v44 < v43;
    u64 v49 = (u64)v48;
    u64 v50 = v46 | v49;
    u64 v51 = v29 - v8;
    u64 v52 = v51 - v50;
    ST(u64, d, 3, v52);
    u64 v53 = (v32 << 7 | v32 >> 57);
    u64 v54 = v53 ^ v9;
    u64 v55 = (v54 << 7 | v54 >> 57);
    u64 v56 = v55 ^ v15;
    u64 v57 = (v56 << 7 | v56 >> 57);
    u64 v58 = v57 ^ v22;
    u64 v59 = (v58 << 7 | v58 >> 57);
    u64 v60 = v59 ^ v29;
    u64 v61 = (v60 << 7 | v60 >> 57);
    u64 v62 = v61 ^ v36;
    u64 v63 = (v62 << 7 | v62 >> 57);
    u64 v64 = v63 ^ v33;
    u64 v65 = (v64 << 7 | v64 >> 57);
    u64 v66 = v65 ^ v40;
    u64 v67 = (v66 << 7 | v66 >> 57);
    u64 v68 = v67 ^ v47;
    u64 v69 = (v68 << 7 | v68 >> 57);
    u64 v70 = v69 ^ v52;
    return (int64_t)v70;
}
int64_t ad_44(const void *, void *, intptr_t);
static int64_t ref_ad_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 0; i += 1) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 - v2;
    int v4 = v1 < v2;
    u64 v5 = (u64)v4;
    u64 v6 = v3 - cr;
    int v7 = v3 < cr;
    u64 v8 = (u64)v7;
    u64 v9 = v5 | v8;
    ST(u64, d, i + 0, v6);
    cr = v9; } return (int64_t)cr;
}
int64_t mc_45(const void *, void *, intptr_t);
static int64_t ref_mc_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    memset((char *)d + 3, 0, 16);
    memset((char *)d + 42, 0, 8);
    u64 s = 1; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = (u8)s;
    u8 v2 = LD(u8, a, i);
    ST(u8, d, 2, v1);
    u8 v3 = LD(u8, d, 7);
    u8 v4 = (u8)(v3 * (u64)v2);
    ST(u8, d, 7, v4);
    u8 v5 = (u8)(v2 ^ v1);
    u8 v6 = LD(u8, d, 23);
    u64 v7 = (u64)v6;
    u64 v8 = s * 31;
    u64 v9 = v8 + v7;
    s = v9; }
    return (int64_t)s;
}
int64_t ad_46(const void *, void *, intptr_t);
static int64_t ref_ad_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 1; i += 2) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 + v2;
    int v4 = v3 < v1;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < cr;
    u64 v8 = (u64)v7;
    u64 v9 = v8 | v5;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v11 + v10;
    int v13 = v12 < v11;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v9;
    int v16 = v15 < v12;
    u64 v17 = (u64)v16;
    u64 v18 = v14 ^ v17;
    ST(u64, d, i + 1, v15);
    cr = v18; } return (int64_t)cr;
}
int64_t ad_47(const void *, void *, intptr_t);
static int64_t ref_ad_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = LD(u64, a, 0), s = 0; for (; i < n - 1; i += 2) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 - v2;
    int v4 = v1 < v2;
    u64 v5 = (u64)v4;
    u64 v6 = v3 - cr;
    int v7 = v3 < cr;
    u64 v8 = (u64)v7;
    u64 v9 = v5 | v8;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v10 - 0x0ull;
    int v13 = v10 < 0x0ull;
    u64 v14 = (u64)v13;
    u64 v15 = v12 - v9;
    int v16 = v12 < v9;
    u64 v17 = (u64)v16;
    u64 v18 = v14 ^ v17;
    ST(u64, d, i + 1, v15);
    cr = v18; } return (int64_t)cr;
}
int64_t ad_48(const void *, void *, intptr_t);
static int64_t ref_ad_48(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v1 = LD(u64, a, n + 0);
    u64 v2 = LD(u64, a, n + 1);
    u64 v3 = LD(u64, a, n + 2);
    u64 v4 = LD(u64, a, n + 3);
    u64 v5 = LD(u64, a, n + 4);
    u64 v6 = LD(u64, a, n + 5);
    u64 v7 = LD(u64, a, n + 6);
    u64 v8 = LD(u64, a, n + 7);
    u64 v9 = v5 + v1;
    int v10 = v9 < v5;
    u64 v11 = (u64)v10;
    u64 v12 = v2 + v6;
    int v13 = v12 < v2;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v11;
    int v16 = v15 < v11;
    u64 v17 = (u64)v16;
    u64 v18 = v14 | v17;
    u64 v19 = v7 + v3;
    int v20 = v19 < v3;
    u64 v21 = (u64)v20;
    u64 v22 = v19 + v18;
    int v23 = v22 < v19;
    u64 v24 = (u64)v23;
    u64 v25 = v24 + v21;
    u64 v26 = v8 + v4;
    int v27 = v26 < v4;
    u64 v28 = (u64)v27;
    u64 v29 = v26 + v25;
    int v30 = v29 < v26;
    u64 v31 = (u64)v30;
    u64 v32 = v28 + v31;
    ST(u64, d, 3, v29);
    u64 v33 = v9 + 0x0ull;
    int v34 = v33 < v9;
    u64 v35 = (u64)v34;
    u64 v36 = v15 + v6;
    int v37 = v36 < v15;
    u64 v38 = (u64)v37;
    u64 v39 = v36 + v35;
    int v40 = v39 < v36;
    u64 v41 = (u64)v40;
    u64 v42 = v38 ^ v41;
    ST(u64, d, 1, v39);
    u64 v43 = v22 + v7;
    int v44 = v43 < v22;
    u64 v45 = (u64)v44;
    u64 v46 = v43 + v42;
    int v47 = v46 < v42;
    u64 v48 = (u64)v47;
    u64 v49 = v45 | v48;
    u64 v50 = v46 ^ v48;
    u64 v51 = v29 + 0xffffffffffffffffull;
    u64 v52 = v51 + v49;
    ST(u64, d, 3, v52);
    u64 v53 = (v32 << 7 | v32 >> 57);
    u64 v54 = v53 ^ v9;
    u64 v55 = (v54 << 7 | v54 >> 57);
    u64 v56 = v55 ^ v15;
    u64 v57 = (v56 << 7 | v56 >> 57);
    u64 v58 = v57 ^ v22;
    u64 v59 = (v58 << 7 | v58 >> 57);
    u64 v60 = v59 ^ v29;
    u64 v61 = (v60 << 7 | v60 >> 57);
    u64 v62 = v61 ^ v33;
    u64 v63 = (v62 << 7 | v62 >> 57);
    u64 v64 = v63 ^ v39;
    u64 v65 = (v64 << 7 | v64 >> 57);
    u64 v66 = v65 ^ v50;
    u64 v67 = (v66 << 7 | v66 >> 57);
    u64 v68 = v67 ^ v52;
    return (int64_t)v68;
}
int64_t ad_49(const void *, void *, intptr_t);
static int64_t ref_ad_49(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    intptr_t i = 0; u64 cr = 0, s = 0; for (; i < n - 1; i += 2) {
    u64 v1 = LD(u64, d, i + 0);
    u64 v2 = LD(u64, a, i + 0);
    u64 v3 = v1 + 0x3039ull;
    int v4 = v3 < 0x3039ull;
    u64 v5 = (u64)v4;
    u64 v6 = v3 + cr;
    int v7 = v6 < cr;
    u64 v8 = (u64)v7;
    u64 v9 = v5 | v8;
    ST(u64, d, i + 0, v6);
    u64 v10 = LD(u64, d, i + 1);
    u64 v11 = LD(u64, a, i + 1);
    u64 v12 = v10 + v11;
    int v13 = v12 < v10;
    u64 v14 = (u64)v13;
    u64 v15 = v12 + v9;
    int v16 = v15 < v9;
    u64 v17 = (u64)v16;
    u64 v18 = v14 | v17;
    ST(u64, d, i + 1, v15);
    cr = v18; } return (int64_t)cr;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"ad_0", ad_0, ref_ad_0},
    {"mc_1", mc_1, ref_mc_1},
    {"ad_2", ad_2, ref_ad_2},
    {"mc_3", mc_3, ref_mc_3},
    {"mc_4", mc_4, ref_mc_4},
    {"ad_5", ad_5, ref_ad_5},
    {"ad_6", ad_6, ref_ad_6},
    {"ad_7", ad_7, ref_ad_7},
    {"mc_8", mc_8, ref_mc_8},
    {"ad_9", ad_9, ref_ad_9},
    {"mc_10", mc_10, ref_mc_10},
    {"mc_11", mc_11, ref_mc_11},
    {"ad_12", ad_12, ref_ad_12},
    {"ad_13", ad_13, ref_ad_13},
    {"mc_14", mc_14, ref_mc_14},
    {"mc_15", mc_15, ref_mc_15},
    {"mc_16", mc_16, ref_mc_16},
    {"mc_17", mc_17, ref_mc_17},
    {"ad_18", ad_18, ref_ad_18},
    {"ad_19", ad_19, ref_ad_19},
    {"ad_20", ad_20, ref_ad_20},
    {"mc_21", mc_21, ref_mc_21},
    {"mc_22", mc_22, ref_mc_22},
    {"ad_23", ad_23, ref_ad_23},
    {"ad_24", ad_24, ref_ad_24},
    {"mc_25", mc_25, ref_mc_25},
    {"mc_26", mc_26, ref_mc_26},
    {"mc_27", mc_27, ref_mc_27},
    {"ad_28", ad_28, ref_ad_28},
    {"ad_29", ad_29, ref_ad_29},
    {"ad_30", ad_30, ref_ad_30},
    {"ad_31", ad_31, ref_ad_31},
    {"mc_32", mc_32, ref_mc_32},
    {"ad_33", ad_33, ref_ad_33},
    {"ad_34", ad_34, ref_ad_34},
    {"ad_35", ad_35, ref_ad_35},
    {"ad_36", ad_36, ref_ad_36},
    {"ad_37", ad_37, ref_ad_37},
    {"mc_38", mc_38, ref_mc_38},
    {"mc_39", mc_39, ref_mc_39},
    {"ad_40", ad_40, ref_ad_40},
    {"ad_41", ad_41, ref_ad_41},
    {"ad_42", ad_42, ref_ad_42},
    {"ad_43", ad_43, ref_ad_43},
    {"ad_44", ad_44, ref_ad_44},
    {"mc_45", mc_45, ref_mc_45},
    {"ad_46", ad_46, ref_ad_46},
    {"ad_47", ad_47, ref_ad_47},
    {"ad_48", ad_48, ref_ad_48},
    {"ad_49", ad_49, ref_ad_49},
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
    printf("carry_chain: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
