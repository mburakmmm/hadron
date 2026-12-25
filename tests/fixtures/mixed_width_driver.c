/* Reference functions and checks of mixed_width.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
static inline float BF32(u32 v) { float r; memcpy(&r, &v, 4); return r; }
static inline double BF64(u64 v) { double r; memcpy(&r, &v, 8); return r; }
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
int64_t wm_0(const void *, void *, intptr_t);
static int64_t ref_wm_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 1 + 0);
        u32 v4 = (u32)x3;
        u16 x7 = LD(u16, a, i + 3);
        u32 v8 = (u32)x7;
        u32 v9 = (u32)((u64)v8 & (u64)v8);
        ST(u16, d, i, v9);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_1(const void *, void *, intptr_t);
static int64_t ref_wm_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 3 + 0);
        u64 v4 = (u64)x3;
        u32 x7 = LD(u32, a, i * 3 + 1);
        u64 v8 = (u64)x7;
        u32 x11 = LD(u32, a, i * 3 + 2);
        u64 v12 = (u64)x11;
        u64 v13 = (u64)((u64)v4 - (u64)v4);
        u64 v14 = (u64)((u64)v12 * (u64)(-3));
        u64 v15 = (u64)((u64)v14 + (u64)v14);
        u64 v16 = v14 == v4 ? v14 : v4;
        ST(u8, d, i, v16);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_2(const void *, void *, intptr_t);
static int64_t ref_wm_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 2 + 0);
        u16 x7 = LD(u16, a, i * 2 + 1);
        u16 v9 = (u16)((u64)x7 | (u64)x3);
        u16 v10 = (u16)((u64)x3 | (u64)x7);
        u16 v11 = (u16)((u64)v9 | (u64)v9);
        u16 v12 = (u16)(v11 >> 7);
        u16 v13 = v10 < (1) ? (u16)(1) : v10;
        ST(u8, d, i, v13);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_3(const void *, void *, intptr_t);
static int64_t ref_wm_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 4 + 0);
        u16 v4 = (u16)x3;
        u8 x7 = LD(u8, a, i * 4 + 1);
        u16 v8 = (u16)x7;
        u8 x11 = LD(u8, a, i * 4 + 2);
        u16 v12 = (u16)x11;
        u8 x15 = LD(u8, a, i * 4 + 3);
        u16 v16 = (u16)x15;
        u16 v17 = (u16)((u64)v12 * (u64)(2));
        u16 v18 = (u16)((u64)v12 ^ (u64)v8);
        u16 v19 = (u16)(v17 << 2);
        acc = (u16)(acc + v19);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_4(const void *, void *, intptr_t);
static int64_t ref_wm_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 1 + 0);
        u32 v4 = (u32)(int32_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i + 3);
        u32 v8 = (u32)(int32_t)(int8_t)x7;
        u32 v9 = (u32)((u64)v4 * (u64)(5));
        u32 v10 = (int32_t)v4 > (int32_t)v9 ? v4 : v9;
        acc = v10 > acc ? v10 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_5(const void *, void *, intptr_t);
static int64_t ref_wm_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 1 + 0);
        u32 v4 = (u32)x3;
        u16 x7 = LD(u16, a, i + 3);
        u32 v8 = (u32)x7;
        u32 v9 = v4 < (0) ? (u32)(0) : v4;
        u32 v12 = (u32)((u64)v9 * (u64)(29));
        u32 v13 = v8 == (127) ? (u32)(127) : v8;
        u32 v16 = (u32)((u64)v13 + (u64)v8);
        u32 v17 = (u32)((u64)v13 + (u64)v4);
        u32 v18 = v16 > (0) ? (u32)(0) : v16;
        acc = (u32)(acc + v18);
        ST(u8, d, i, v18);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_6(const void *, void *, intptr_t);
static int64_t ref_wm_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 2 + 0);
        u32 v4 = (u32)(int32_t)(int16_t)x3;
        u16 x7 = LD(u16, a, i * 2 + 1);
        u32 v8 = (u32)(int32_t)(int16_t)x7;
        u32 v9 = v8 == (1) ? (u32)(1) : v8;
        u32 v12 = (u32)((u64)v8 | (u64)v4);
        u32 v13 = v9 > (127) ? (u32)(127) : v9;
        u32 v16 = (u32)((u64)v8 + (u64)v8);
        u32 v17 = (u32)((u64)v8 & (u64)v16);
        u32 v18 = (u32)((u64)v9 * (u64)(-1));
        ST(u8, d, i, v18);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_7(const void *, void *, intptr_t);
static int64_t ref_wm_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 2 + 0);
        u32 v4 = (u32)(int32_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i * 2 + 1);
        u32 v8 = (u32)(int32_t)(int8_t)x7;
        u32 v9 = (u32)((u64)v4 * (u64)(-3));
        u32 v10 = v9 > (0) ? (u32)(0) : v9;
        u32 v13 = (int32_t)v8 > (int32_t)v9 ? v8 : v9;
        u32 v16 = (u32)((u64)v10 * (u64)(3));
        acc = (int32_t)v16 < (int32_t)acc ? v16 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_8(const void *, void *, intptr_t);
static int64_t ref_wm_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 1 + 0);
        u64 v4 = (u64)x3;
        u32 x7 = LD(u32, a, i + 1);
        u64 v8 = (u64)x7;
        u64 v9 = (u64)(v8 << 4);
        u64 v10 = v8 < (127) ? (u64)(127) : v8;
        u64 v13 = (int64_t)v4 >= (int64_t)(1) ? (u64)(1) : v4;
        u64 v16 = (u64)((u64)v9 * (u64)(77));
        acc = (u64)(acc + v16);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_9(const void *, void *, intptr_t);
static int64_t ref_wm_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 3 + 0);
        u16 v4 = (u16)x3;
        u8 x7 = LD(u8, a, i * 3 + 1);
        u16 v8 = (u16)x7;
        u8 x11 = LD(u8, a, i * 3 + 2);
        u16 v12 = (u16)x11;
        u16 v13 = (u16)((u64)v12 * (u64)(100));
        u16 v14 = (int16_t)v13 >= (int16_t)(100) ? (u16)(100) : v13;
        u16 v17 = (int16_t)v8 > (int16_t)v12 ? v8 : v12;
        u16 v20 = (u16)(v12 >> 7);
        u16 v21 = (u16)((u64)v12 * (u64)(77));
        ST(u8, d, i, v21);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_10(const void *, void *, intptr_t);
static int64_t ref_wm_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 3 + 0);
        u64 v4 = (u64)x3;
        u8 x7 = LD(u8, a, i * 3 + 1);
        u64 v8 = (u64)x7;
        u8 x11 = LD(u8, a, i * 3 + 2);
        u64 v12 = (u64)x11;
        u64 v13 = (u64)((u64)v8 * (u64)(-1));
        u64 v14 = (u64)((u64)v8 & (u64)v12);
        u64 v15 = (u64)((u64)v8 + (u64)v12);
        u64 v16 = (int64_t)v13 < (int64_t)v8 ? v13 : v8;
        u64 v19 = (int64_t)v16 >= (int64_t)(-128) ? (u64)(-128) : v16;
        ST(u8, d, i, v19);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_11(const void *, void *, intptr_t);
static int64_t ref_wm_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 1 + 0);
        u32 v4 = (u32)(int32_t)(int16_t)x3;
        u16 x7 = LD(u16, a, i + 3);
        u32 v8 = (u32)(int32_t)(int16_t)x7;
        u32 v9 = (u32)((u64)v8 * (u64)(-1));
        u32 v10 = (u32)((int32_t)v8 >> 8);
        u32 v11 = (u32)((u64)v4 * (u64)(100));
        u32 v12 = v4 > v9 ? v4 : v9;
        acc = (u32)(acc + v12);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_12(const void *, void *, intptr_t);
static int64_t ref_wm_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 3 + 0);
        u32 v4 = (u32)x3;
        u16 x7 = LD(u16, a, i * 3 + 1);
        u32 v8 = (u32)x7;
        u16 x11 = LD(u16, a, i * 3 + 2);
        u32 v12 = (u32)x11;
        u16 x15 = LD(u16, a, i + 400);
        u32 v16 = (u32)x15;
        u32 v17 = (u32)((u64)v4 * (u64)(-1));
        u32 v18 = (u32)((u64)v8 + (u64)v8);
        u32 v19 = (u32)((u64)v17 * (u64)(29));
        u32 v20 = (u32)((u64)v17 * (u64)v17);
        u32 v21 = (u32)(v20 << 4);
        u32 v22 = (u32)(v20 << 4);
        acc = (int32_t)v22 < (int32_t)acc ? v22 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_13(const void *, void *, intptr_t);
static int64_t ref_wm_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 3 + 0);
        u32 v4 = (u32)(int32_t)(int16_t)x3;
        u16 x7 = LD(u16, a, i * 3 + 1);
        u32 v8 = (u32)(int32_t)(int16_t)x7;
        u16 x11 = LD(u16, a, i * 3 + 2);
        u32 v12 = (u32)(int32_t)(int16_t)x11;
        u32 v13 = (u32)(v4 >> 2);
        u32 v14 = (u32)(v13 >> 1);
        u32 v15 = (u32)(v4 << 4);
        ST(u16, d, i, v15);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_14(const void *, void *, intptr_t);
static int64_t ref_wm_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 4 + 0);
        u64 v4 = (u64)(int64_t)(int32_t)x3;
        u32 x7 = LD(u32, a, i * 4 + 1);
        u64 v8 = (u64)(int64_t)(int32_t)x7;
        u32 x11 = LD(u32, a, i * 4 + 2);
        u64 v12 = (u64)(int64_t)(int32_t)x11;
        u32 x15 = LD(u32, a, i * 4 + 3);
        u64 v16 = (u64)(int64_t)(int32_t)x15;
        u64 v17 = (u64)((u64)v16 & (u64)v12);
        u64 v18 = (u64)((u64)v12 - (u64)v16);
        u64 v19 = (u64)((u64)v18 + (u64)v17);
        acc = (int64_t)v19 > (int64_t)acc ? v19 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_15(const void *, void *, intptr_t);
static int64_t ref_wm_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 3 + 0);
        u64 v4 = (u64)(int64_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i * 3 + 1);
        u64 v8 = (u64)(int64_t)(int8_t)x7;
        u8 x11 = LD(u8, a, i * 3 + 2);
        u64 v12 = (u64)(int64_t)(int8_t)x11;
        u64 v13 = (u64)((u64)v8 ^ (u64)v12);
        u64 v14 = (u64)((int64_t)v13 >> 7);
        u64 v15 = (u64)((u64)v4 | (u64)v14);
        u64 v16 = (u64)((u64)v13 + (u64)v13);
        u64 v17 = (u64)((u64)v14 * (u64)(77));
        u64 v18 = (u64)((u64)v14 + (u64)v8);
        acc = v18 > acc ? v18 : acc;
        ST(u8, d, i, v18);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_16(const void *, void *, intptr_t);
static int64_t ref_wm_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 4 + 0);
        u64 v4 = (u64)x3;
        u16 x7 = LD(u16, a, i * 4 + 1);
        u64 v8 = (u64)x7;
        u16 x11 = LD(u16, a, i * 4 + 2);
        u64 v12 = (u64)x11;
        u16 x15 = LD(u16, a, i * 4 + 3);
        u64 v16 = (u64)x15;
        u16 x19 = LD(u16, a, i + 400);
        u64 v20 = (u64)x19;
        u64 v21 = (u64)((u64)v4 * (u64)(2));
        u64 v22 = (u64)((u64)v8 + (u64)v21);
        u64 v23 = (u64)((int64_t)v20 >> 4);
        u64 v24 = (u64)((u64)v21 * (u64)(-3));
        u64 v25 = (u64)((u64)v21 & (u64)v16);
        u64 v26 = (u64)((int64_t)v23 >> 4);
        acc = (u64)(acc + v26);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_17(const void *, void *, intptr_t);
static int64_t ref_wm_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 1 + 0);
        u64 v4 = (u64)x3;
        u16 x7 = LD(u16, a, i + 1);
        u64 v8 = (u64)x7;
        u64 v9 = (u64)((u64)v8 * (u64)v4);
        u64 v10 = (u64)((u64)v9 * (u64)(-3));
        u64 v11 = (u64)((u64)v4 + (u64)v8);
        u64 v12 = (int64_t)v10 >= (int64_t)v4 ? v10 : v4;
        u64 v15 = (u64)((u64)v11 & (u64)v9);
        ST(u8, d, i, v15);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_18(const void *, void *, intptr_t);
static int64_t ref_wm_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 1 + 0);
        u64 v4 = (u64)x3;
        u32 x7 = LD(u32, a, i + 3);
        u64 v8 = (u64)x7;
        u64 v9 = (int64_t)v4 >= (int64_t)(127) ? (u64)(127) : v4;
        u64 v12 = (int64_t)v9 >= (int64_t)(1) ? (u64)(1) : v9;
        u64 v15 = (int64_t)v4 < (int64_t)v9 ? v4 : v9;
        u64 v18 = (u64)((u64)v8 * (u64)(3));
        u64 v19 = (u64)((u64)v12 ^ (u64)v15);
        acc = v19 > acc ? v19 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_19(const void *, void *, intptr_t);
static int64_t ref_wm_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 1 + 0);
        u32 x7 = LD(u32, a, i + 1);
        u32 v9 = (u32)((u64)x7 * (u64)x3);
        u32 v10 = (u32)((u64)v9 * (u64)(100));
        u32 v11 = (u32)((u64)x3 ^ (u64)v10);
        u32 v12 = (u32)((u64)v11 * (u64)(29));
        u32 v13 = (u32)((u64)v12 * (u64)(100));
        u32 v14 = (u32)((u64)v11 * (u64)(5));
        acc = (int32_t)v14 > (int32_t)acc ? v14 : acc;
        ST(u8, d, i, v14);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_20(const void *, void *, intptr_t);
static int64_t ref_wm_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 1 + 0);
        u64 v4 = (u64)x3;
        u32 x7 = LD(u32, a, i + 3);
        u64 v8 = (u64)x7;
        u64 v9 = (u64)((u64)v4 * (u64)(77));
        acc = (u64)(acc + v9);
        ST(u8, d, i, v9);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_21(const void *, void *, intptr_t);
static int64_t ref_wm_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 1 + 0);
        u64 v4 = (u64)x3;
        u16 x7 = LD(u16, a, i + 3);
        u64 v8 = (u64)x7;
        u64 v9 = (u64)((int64_t)v8 >> 1);
        u64 v10 = (int64_t)v4 >= (int64_t)(255) ? (u64)(255) : v4;
        acc = (int64_t)v10 > (int64_t)acc ? v10 : acc;
        ST(u32, d, i, v10);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_22(const void *, void *, intptr_t);
static int64_t ref_wm_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 3 + 0);
        u32 v4 = (u32)(int32_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i * 3 + 1);
        u32 v8 = (u32)(int32_t)(int8_t)x7;
        u8 x11 = LD(u8, a, i * 3 + 2);
        u32 v12 = (u32)(int32_t)(int8_t)x11;
        u32 v13 = (u32)((u64)v4 * (u64)(-3));
        acc = (u32)(acc + v13);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_23(const void *, void *, intptr_t);
static int64_t ref_wm_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 1 + 0);
        u64 v4 = (u64)x3;
        u32 x7 = LD(u32, a, i + 3);
        u64 v8 = (u64)x7;
        u64 v9 = (int64_t)v8 < (int64_t)(0) ? (u64)(0) : v8;
        u64 v12 = (u64)((u64)v4 - (u64)v8);
        acc = (int64_t)v12 > (int64_t)acc ? v12 : acc;
        ST(u16, d, i, v12);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_24(const void *, void *, intptr_t);
static int64_t ref_wm_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 1 + 0);
        u32 x7 = LD(u32, a, i + 1);
        u32 v9 = (u32)((u64)x3 * (u64)x7);
        u32 v10 = x3 > (1) ? (u32)(1) : x3;
        u32 v13 = (u32)(x3 >> 7);
        acc = (int32_t)v13 > (int32_t)acc ? v13 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_25(const void *, void *, intptr_t);
static int64_t ref_wm_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 1 + 0);
        u32 v4 = (u32)(int32_t)(int16_t)x3;
        u16 x7 = LD(u16, a, i + 400);
        u32 v8 = (u32)(int32_t)(int16_t)x7;
        u32 v9 = (u32)(v8 >> 7);
        acc = (u32)(acc + v9);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_26(const void *, void *, intptr_t);
static int64_t ref_wm_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 4 + 0);
        u64 v4 = (u64)x3;
        u8 x7 = LD(u8, a, i * 4 + 1);
        u64 v8 = (u64)x7;
        u8 x11 = LD(u8, a, i * 4 + 2);
        u64 v12 = (u64)x11;
        u8 x15 = LD(u8, a, i * 4 + 3);
        u64 v16 = (u64)x15;
        u8 x19 = LD(u8, a, i + 400);
        u64 v20 = (u64)x19;
        u64 v21 = v16 > (255) ? (u64)(255) : v16;
        u64 v24 = (u64)((u64)v16 * (u64)(29));
        u64 v25 = (u64)((u64)v20 * (u64)(7));
        u64 v26 = (u64)((u64)v20 * (u64)(77));
        acc = v26 > acc ? v26 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_27(const void *, void *, intptr_t);
static int64_t ref_wm_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 3 + 0);
        u32 v4 = (u32)x3;
        u16 x7 = LD(u16, a, i * 3 + 1);
        u32 v8 = (u32)x7;
        u16 x11 = LD(u16, a, i * 3 + 2);
        u32 v12 = (u32)x11;
        u16 x15 = LD(u16, a, i + 400);
        u32 v16 = (u32)x15;
        u32 v17 = v8 < v4 ? v8 : v4;
        u32 v20 = (u32)((u64)v8 + (u64)v8);
        u32 v21 = (u32)((u64)v12 * (u64)(-3));
        u32 v22 = (u32)(v17 >> 4);
        u32 v23 = (int32_t)v22 > (int32_t)(0) ? (u32)(0) : v22;
        u32 v26 = (u32)(v20 >> 2);
        acc = (int32_t)v26 > (int32_t)acc ? v26 : acc;
        ST(u8, d, i, v26);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_28(const void *, void *, intptr_t);
static int64_t ref_wm_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 1 + 0);
        u32 v4 = (u32)x3;
        u8 x7 = LD(u8, a, i + 400);
        u32 v8 = (u32)x7;
        u32 v9 = (u32)((u64)v8 - (u64)v8);
        ST(u8, d, i, v9);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_29(const void *, void *, intptr_t);
static int64_t ref_wm_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 3 + 0);
        u32 v4 = (u32)x3;
        u8 x7 = LD(u8, a, i * 3 + 1);
        u32 v8 = (u32)x7;
        u8 x11 = LD(u8, a, i * 3 + 2);
        u32 v12 = (u32)x11;
        u8 x15 = LD(u8, a, i + 400);
        u32 v16 = (u32)x15;
        u32 v17 = (u32)((int32_t)v12 >> 4);
        u32 v18 = (u32)((int32_t)v4 >> 8);
        acc = (int32_t)v18 < (int32_t)acc ? v18 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_30(const void *, void *, intptr_t);
static int64_t ref_wm_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 4 + 0);
        u32 v4 = (u32)(int32_t)(int16_t)x3;
        u16 x7 = LD(u16, a, i * 4 + 1);
        u32 v8 = (u32)(int32_t)(int16_t)x7;
        u16 x11 = LD(u16, a, i * 4 + 2);
        u32 v12 = (u32)(int32_t)(int16_t)x11;
        u16 x15 = LD(u16, a, i * 4 + 3);
        u32 v16 = (u32)(int32_t)(int16_t)x15;
        u16 x19 = LD(u16, a, i + 400);
        u32 v20 = (u32)(int32_t)(int16_t)x19;
        u32 v21 = (u32)((u64)v20 * (u64)v16);
        u32 v22 = (int32_t)v8 < (int32_t)v20 ? v8 : v20;
        acc = v22 > acc ? v22 : acc;
        ST(u16, d, i, v22);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_31(const void *, void *, intptr_t);
static int64_t ref_wm_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 1 + 0);
        u64 v4 = (u64)(int64_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i + 3);
        u64 v8 = (u64)(int64_t)(int8_t)x7;
        u64 v9 = (u64)(v8 << 7);
        u64 v10 = (u64)((u64)v9 * (u64)(150));
        u64 v11 = (u64)(v8 << 1);
        u64 v12 = (u64)((u64)v10 + (u64)v9);
        u64 v13 = (int64_t)v12 < (int64_t)v9 ? v12 : v9;
        u64 v16 = v9 < v10 ? v9 : v10;
        ST(u8, d, i, v16);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_32(const void *, void *, intptr_t);
static int64_t ref_wm_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 4 + 0);
        u64 v4 = (u64)x3;
        u32 x7 = LD(u32, a, i * 4 + 1);
        u64 v8 = (u64)x7;
        u32 x11 = LD(u32, a, i * 4 + 2);
        u64 v12 = (u64)x11;
        u32 x15 = LD(u32, a, i * 4 + 3);
        u64 v16 = (u64)x15;
        u32 x19 = LD(u32, a, i + 400);
        u64 v20 = (u64)x19;
        u64 v21 = (u64)((u64)v12 + (u64)v20);
        u64 v22 = (u64)((u64)v16 ^ (u64)v4);
        u64 v23 = (u64)((u64)v21 * (u64)(2));
        u64 v24 = (u64)((u64)v16 + (u64)v21);
        u64 v25 = (u64)((u64)v22 & (u64)v20);
        ST(u8, d, i, v25);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_33(const void *, void *, intptr_t);
static int64_t ref_wm_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 1 + 0);
        u32 v4 = (u32)(int32_t)(int16_t)x3;
        u16 x7 = LD(u16, a, i + 3);
        u32 v8 = (u32)(int32_t)(int16_t)x7;
        u32 v9 = (u32)(v4 << 4);
        u32 v10 = (u32)((u64)v8 - (u64)v8);
        u32 v11 = (int32_t)v9 >= (int32_t)v10 ? v9 : v10;
        u32 v14 = (int32_t)v11 >= (int32_t)v9 ? v11 : v9;
        u32 v17 = (u32)((u64)v10 + (u64)v4);
        ST(u16, d, i, v17);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_34(const void *, void *, intptr_t);
static int64_t ref_wm_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 3 + 0);
        u32 x7 = LD(u32, a, i * 3 + 1);
        u32 x11 = LD(u32, a, i * 3 + 2);
        u32 x15 = LD(u32, a, i + 400);
        u32 v17 = (u32)((u64)x11 - (u64)x15);
        u32 v18 = (u32)((int32_t)v17 >> 4);
        acc = (int32_t)v18 > (int32_t)acc ? v18 : acc;
        ST(u8, d, i, v18);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_35(const void *, void *, intptr_t);
static int64_t ref_wm_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 1 + 0);
        u16 v4 = (u16)(int16_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i + 1);
        u16 v8 = (u16)(int16_t)(int8_t)x7;
        u16 v9 = (u16)((u64)v4 ^ (u64)v4);
        u16 v10 = (u16)((int16_t)v8 >> 4);
        u16 v11 = (u16)((int16_t)v8 >> 2);
        u16 v12 = v4 == v11 ? v4 : v11;
        u16 v15 = v9 < v9 ? v9 : v9;
        acc = (int16_t)v15 > (int16_t)acc ? v15 : acc;
    }
    return (int64_t)(u64)acc;
}
int64_t wm_36(const void *, void *, intptr_t);
static int64_t ref_wm_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 3 + 0);
        u32 v4 = (u32)(int32_t)(int16_t)x3;
        u16 x7 = LD(u16, a, i * 3 + 1);
        u32 v8 = (u32)(int32_t)(int16_t)x7;
        u16 x11 = LD(u16, a, i * 3 + 2);
        u32 v12 = (u32)(int32_t)(int16_t)x11;
        u32 v13 = (int32_t)v4 < (int32_t)(255) ? (u32)(255) : v4;
        u32 v16 = (u32)((u64)v13 * (u64)(77));
        u32 v17 = (u32)((u64)v13 | (u64)v12);
        u32 v18 = (u32)((u64)v12 ^ (u64)v13);
        u32 v19 = (u32)((u64)v13 * (u64)(7));
        u32 v20 = (u32)((u64)v19 * (u64)v8);
        acc = (int32_t)v20 > (int32_t)acc ? v20 : acc;
        ST(u32, d, i, v20);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_37(const void *, void *, intptr_t);
static int64_t ref_wm_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 3 + 0);
        u64 v4 = (u64)x3;
        u16 x7 = LD(u16, a, i * 3 + 1);
        u64 v8 = (u64)x7;
        u16 x11 = LD(u16, a, i * 3 + 2);
        u64 v12 = (u64)x11;
        u64 v13 = (u64)((int64_t)v4 >> 4);
        u64 v14 = (u64)(v12 << 1);
        u64 v15 = v4 < (0) ? (u64)(0) : v4;
        acc = (u64)(acc + v15);
        ST(u16, d, i, v15);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_38(const void *, void *, intptr_t);
static int64_t ref_wm_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 1 + 0);
        u16 v4 = (u16)x3;
        u8 x7 = LD(u8, a, i + 400);
        u16 v8 = (u16)x7;
        u16 v9 = (u16)(v8 << 2);
        u16 v10 = (u16)((u64)v9 * (u64)(29));
        u16 v11 = (u16)((u64)v10 ^ (u64)v8);
        u16 v12 = (u16)((u64)v9 + (u64)v11);
        u16 v13 = (u16)((u64)v12 * (u64)(2));
        ST(u8, d, i, v13);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_39(const void *, void *, intptr_t);
static int64_t ref_wm_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u32 x3 = LD(u32, a, i * 2 + 0);
        u32 x7 = LD(u32, a, i * 2 + 1);
        u32 x11 = LD(u32, a, i + 400);
        u32 v13 = (u32)((u64)x11 * (u64)(7));
        u32 v14 = (u32)(v13 << 1);
        u32 v15 = (int32_t)v14 < (int32_t)(0) ? (u32)(0) : v14;
        u32 v18 = (u32)(v15 >> 4);
        u32 v19 = (int32_t)x11 >= (int32_t)(255) ? (u32)(255) : x11;
        u32 v22 = (int32_t)v15 < (int32_t)(-128) ? (u32)(-128) : v15;
        ST(u8, d, i, v22);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_40(const void *, void *, intptr_t);
static int64_t ref_wm_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 1 + 0);
        u32 v4 = (u32)x3;
        u8 x7 = LD(u8, a, i + 1);
        u32 v8 = (u32)x7;
        u32 v9 = (u32)((u64)v8 * (u64)(150));
        acc = (u32)(acc + v9);
        ST(u16, d, i, v9);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_41(const void *, void *, intptr_t);
static int64_t ref_wm_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 1 + 0);
        u32 v4 = (u32)(int32_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i + 3);
        u32 v8 = (u32)(int32_t)(int8_t)x7;
        u32 v9 = v8 > v4 ? v8 : v4;
        u32 v12 = (u32)((u64)v8 * (u64)v9);
        u32 v13 = (u32)(v4 >> 2);
        acc = (int32_t)v13 < (int32_t)acc ? v13 : acc;
        ST(u8, d, i, v13);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_42(const void *, void *, intptr_t);
static int64_t ref_wm_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 1 + 0);
        u16 x7 = LD(u16, a, i + 3);
        u16 v9 = (u16)((u64)x7 | (u64)x7);
        u16 v10 = (int16_t)x3 > (int16_t)x3 ? x3 : x3;
        u16 v13 = (u16)((u64)x7 ^ (u64)v9);
        u16 v14 = (int16_t)v9 > (int16_t)(1) ? (u16)(1) : v9;
        u16 v17 = (u16)((u64)v13 * (u64)v13);
        u16 v18 = (u16)((u64)v9 * (u64)(77));
        acc = (int16_t)v18 < (int16_t)acc ? v18 : acc;
        ST(u16, d, i, v18);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_43(const void *, void *, intptr_t);
static int64_t ref_wm_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 1 + 0);
        u32 v4 = (u32)(int32_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i + 1);
        u32 v8 = (u32)(int32_t)(int8_t)x7;
        u32 v9 = (u32)(v8 >> 4);
        u32 v10 = v9 > v8 ? v9 : v8;
        u32 v13 = (u32)((u64)v4 * (u64)(3));
        u32 v14 = v13 > (255) ? (u32)(255) : v13;
        u32 v17 = (u32)((u64)v9 * (u64)(-3));
        u32 v18 = (u32)((u64)v9 + (u64)v9);
        ST(u8, d, i, v18);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_44(const void *, void *, intptr_t);
static int64_t ref_wm_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 4 + 0);
        u32 v4 = (u32)x3;
        u8 x7 = LD(u8, a, i * 4 + 1);
        u32 v8 = (u32)x7;
        u8 x11 = LD(u8, a, i * 4 + 2);
        u32 v12 = (u32)x11;
        u8 x15 = LD(u8, a, i * 4 + 3);
        u32 v16 = (u32)x15;
        u32 v17 = (u32)((u64)v4 - (u64)v4);
        u32 v18 = (u32)((u64)v17 * (u64)(7));
        u32 v19 = (u32)(v8 >> 4);
        u32 v20 = (u32)((u64)v18 ^ (u64)v16);
        u32 v21 = (u32)((u64)v19 & (u64)v8);
        acc = (u32)(acc + v21);
        ST(u8, d, i, v21);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_45(const void *, void *, intptr_t);
static int64_t ref_wm_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 4 + 0);
        u32 v4 = (u32)x3;
        u16 x7 = LD(u16, a, i * 4 + 1);
        u32 v8 = (u32)x7;
        u16 x11 = LD(u16, a, i * 4 + 2);
        u32 v12 = (u32)x11;
        u16 x15 = LD(u16, a, i * 4 + 3);
        u32 v16 = (u32)x15;
        u32 v17 = (u32)((u64)v4 + (u64)v8);
        acc = (u32)(acc + v17);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_46(const void *, void *, intptr_t);
static int64_t ref_wm_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u16 x3 = LD(u16, a, i * 3 + 0);
        u32 v4 = (u32)(int32_t)(int16_t)x3;
        u16 x7 = LD(u16, a, i * 3 + 1);
        u32 v8 = (u32)(int32_t)(int16_t)x7;
        u16 x11 = LD(u16, a, i * 3 + 2);
        u32 v12 = (u32)(int32_t)(int16_t)x11;
        u32 v13 = (u32)((u64)v4 - (u64)v12);
        u32 v14 = (u32)((u64)v12 * (u64)(29));
        u32 v15 = (u32)((u64)v12 * (u64)v12);
        acc = (u32)(acc + v15);
        ST(u16, d, i, v15);
    }
    return (int64_t)(u64)acc;
}
int64_t wm_47(const void *, void *, intptr_t);
static int64_t ref_wm_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0; for (intptr_t i = 0; i < n; i++) {
        u8 x3 = LD(u8, a, i * 2 + 0);
        u64 v4 = (u64)(int64_t)(int8_t)x3;
        u8 x7 = LD(u8, a, i * 2 + 1);
        u64 v8 = (u64)(int64_t)(int8_t)x7;
        u64 v9 = (u64)((u64)v8 * (u64)(29));
        u64 v10 = (u64)((u64)v8 | (u64)v9);
        u64 v11 = (u64)((u64)v10 * (u64)(3));
        ST(u32, d, i, v11);
    }
    return (int64_t)(u64)acc;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"wm_0", wm_0, ref_wm_0},
    {"wm_1", wm_1, ref_wm_1},
    {"wm_2", wm_2, ref_wm_2},
    {"wm_3", wm_3, ref_wm_3},
    {"wm_4", wm_4, ref_wm_4},
    {"wm_5", wm_5, ref_wm_5},
    {"wm_6", wm_6, ref_wm_6},
    {"wm_7", wm_7, ref_wm_7},
    {"wm_8", wm_8, ref_wm_8},
    {"wm_9", wm_9, ref_wm_9},
    {"wm_10", wm_10, ref_wm_10},
    {"wm_11", wm_11, ref_wm_11},
    {"wm_12", wm_12, ref_wm_12},
    {"wm_13", wm_13, ref_wm_13},
    {"wm_14", wm_14, ref_wm_14},
    {"wm_15", wm_15, ref_wm_15},
    {"wm_16", wm_16, ref_wm_16},
    {"wm_17", wm_17, ref_wm_17},
    {"wm_18", wm_18, ref_wm_18},
    {"wm_19", wm_19, ref_wm_19},
    {"wm_20", wm_20, ref_wm_20},
    {"wm_21", wm_21, ref_wm_21},
    {"wm_22", wm_22, ref_wm_22},
    {"wm_23", wm_23, ref_wm_23},
    {"wm_24", wm_24, ref_wm_24},
    {"wm_25", wm_25, ref_wm_25},
    {"wm_26", wm_26, ref_wm_26},
    {"wm_27", wm_27, ref_wm_27},
    {"wm_28", wm_28, ref_wm_28},
    {"wm_29", wm_29, ref_wm_29},
    {"wm_30", wm_30, ref_wm_30},
    {"wm_31", wm_31, ref_wm_31},
    {"wm_32", wm_32, ref_wm_32},
    {"wm_33", wm_33, ref_wm_33},
    {"wm_34", wm_34, ref_wm_34},
    {"wm_35", wm_35, ref_wm_35},
    {"wm_36", wm_36, ref_wm_36},
    {"wm_37", wm_37, ref_wm_37},
    {"wm_38", wm_38, ref_wm_38},
    {"wm_39", wm_39, ref_wm_39},
    {"wm_40", wm_40, ref_wm_40},
    {"wm_41", wm_41, ref_wm_41},
    {"wm_42", wm_42, ref_wm_42},
    {"wm_43", wm_43, ref_wm_43},
    {"wm_44", wm_44, ref_wm_44},
    {"wm_45", wm_45, ref_wm_45},
    {"wm_46", wm_46, ref_wm_46},
    {"wm_47", wm_47, ref_wm_47},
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
    printf("mixed_width: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
