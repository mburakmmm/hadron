/* Reference functions and checks of lane_shifts.hir (generated file). */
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
int64_t il_v0(const void *, void *, intptr_t);
static int64_t ref_il_v0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 kk = LD(u16, a, 0), acc = 1; (void)kk;
    u16 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = LD(u16, a, i + 0);
    u16 v2 = LD(u16, a, i);
    u16 v3 = (u16)i;
    u16 v4 = (u16)(v3 & 15);
    u16 v5 = (u16)((u64)v2 << v4);
    u16 v6 = (u16)(acc + v5);
    acc = v6;
    ST(u16, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v1(const void *, void *, intptr_t);
static int64_t ref_il_v1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 3);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)((u64)v3 << ki);
    u64 v5 = (u64)(v4 ^ v1);
    ST(u64, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v2(const void *, void *, intptr_t);
static int64_t ref_il_v2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 kk = LD(u16, a, 0), acc = 1; (void)kk;
    u16 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = LD(u16, a, i + 3);
    u16 v2 = LD(u16, a, i);
    u16 v3 = (u16)i;
    u16 v4 = (u16)(v3 & 7);
    u16 v5 = (u16)((int16_t)v1 >> v4);
    u16 v6 = (u16)(v2 & 7);
    u16 v7 = (u16)((u16)v1 >> v6);
    ST(u16, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v3(const void *, void *, intptr_t);
static int64_t ref_il_v3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 0);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)(v3 & 31);
    u32 v5 = (u32)((int32_t)v1 >> v4);
    u32 v6 = (u32)(v1 & 15);
    u32 v7 = (u32)((u64)v1 << v6);
    u32 v8 = (u32)(acc + v7);
    acc = v8;
    ST(u32, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v4(const void *, void *, intptr_t);
static int64_t ref_il_v4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 1);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v2 & 63);
    u64 v5 = (u64)((u64)v3 >> v4);
    u64 v6 = (u64)(v1 & 1);
    u64 v7 = (u64)((int64_t)v1 >> v6);
    u64 v8 = (u64)(v5 & 1);
    u64 v9 = (u64)((u64)v3 >> v8);
    u64 v10 = (u64)(v9 ^ v1);
    u64 v11 = (u64)((u64)v1 << ki);
    u64 v12 = (u64)(v11 ^ v10);
    u64 v13 = (u64)(v3 & 7);
    u64 v14 = (u64)((u64)v2 << v13);
    ST(u64, d, i, v14);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v5(const void *, void *, intptr_t);
static int64_t ref_il_v5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 1);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)((int64_t)v1 >> ki);
    u64 v5 = (u64)(v4 | v2);
    u64 v6 = (u64)((u64)v2 >> ki);
    ST(u64, d, i, v6);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v6(const void *, void *, intptr_t);
static int64_t ref_il_v6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 kk = LD(u16, a, 0), acc = 1; (void)kk;
    u16 ki = kk & 7; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = LD(u16, a, i + 3);
    u16 v2 = LD(u16, a, i);
    u16 v3 = (u16)i;
    u16 v4 = (u16)(v3 & 7);
    u16 v5 = (u16)((u64)v2 << v4);
    ST(u16, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v7(const void *, void *, intptr_t);
static int64_t ref_il_v7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 kk = LD(u8, a, 0), acc = 1; (void)kk;
    u8 ki = kk & 7; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = LD(u8, a, i + 0);
    u8 v2 = LD(u8, a, i);
    u8 v3 = (u8)((u64)v1 << ki);
    u8 v4 = (u8)(v1 & 7);
    u8 v5 = (u8)((u64)v3 << v4);
    u8 v6 = (u8)(acc + v5);
    acc = v6;
    ST(u8, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v8(const void *, void *, intptr_t);
static int64_t ref_il_v8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 1);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)(v2 & 7);
    u32 v5 = (u32)((u64)v2 << v4);
    ST(u32, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v9(const void *, void *, intptr_t);
static int64_t ref_il_v9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 0);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)((int32_t)v1 >> ki);
    ST(u32, d, i, v4);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v10(const void *, void *, intptr_t);
static int64_t ref_il_v10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 3);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v1 & 31);
    u64 v5 = (u64)((int64_t)v2 >> v4);
    u64 v6 = (u64)(v5 + v1);
    u64 v7 = (u64)(v2 & 63);
    u64 v8 = (u64)((u64)v5 << v7);
    ST(u64, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v11(const void *, void *, intptr_t);
static int64_t ref_il_v11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 3);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)(v3 & 31);
    u32 v5 = (u32)((u64)v2 << v4);
    u32 v6 = (u32)(v5 + v2);
    u32 v7 = (u32)(v2 & 7);
    u32 v8 = (u32)((u64)v3 << v7);
    u32 v9 = (u32)((int32_t)v8 >> ki);
    u32 v10 = (u32)(v9 | v5);
    u32 v11 = (u32)(acc + v10);
    acc = v11;
    }
    return (int64_t)(u64)acc;
}
int64_t il_v12(const void *, void *, intptr_t);
static int64_t ref_il_v12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 kk = LD(u16, a, 0), acc = 1; (void)kk;
    u16 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = LD(u16, a, i + 3);
    u16 v2 = LD(u16, a, i);
    u16 v3 = (u16)i;
    u16 v4 = (u16)(v2 & 7);
    u16 v5 = (u16)((int16_t)v3 >> v4);
    u16 v6 = (u16)(v5 + v1);
    ST(u16, d, i, v6);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v13(const void *, void *, intptr_t);
static int64_t ref_il_v13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 3);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)((u64)v1 << ki);
    u64 v5 = (u64)(v2 & 7);
    u64 v6 = (u64)((u64)v1 << v5);
    u64 v7 = (u64)(v6 ^ v2);
    u64 v8 = (u64)(v2 & 31);
    u64 v9 = (u64)((u64)v6 << v8);
    u64 v10 = (u64)(v9 ^ v7);
    ST(u64, d, i, v10);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v14(const void *, void *, intptr_t);
static int64_t ref_il_v14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 3);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v3 & 63);
    u64 v5 = (u64)((int64_t)v3 >> v4);
    u64 v6 = (u64)(v5 + v1);
    u64 v7 = (u64)(v5 & 31);
    u64 v8 = (u64)((u64)v2 >> v7);
    ST(u64, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v15(const void *, void *, intptr_t);
static int64_t ref_il_v15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 kk = LD(u8, a, 0), acc = 1; (void)kk;
    u8 ki = kk & 7; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = LD(u8, a, i + 0);
    u8 v2 = LD(u8, a, i);
    u8 v3 = (u8)(v1 & 7);
    u8 v4 = (u8)((u64)v2 << v3);
    u8 v5 = (u8)(v4 & 3);
    u8 v6 = (u8)((u8)v4 >> v5);
    ST(u8, d, i, v6);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v16(const void *, void *, intptr_t);
static int64_t ref_il_v16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 3);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)((u64)v2 >> ki);
    u64 v5 = (u64)(v4 + v3);
    u64 v6 = (u64)(v1 & 63);
    u64 v7 = (u64)((u64)v4 << v6);
    ST(u64, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v17(const void *, void *, intptr_t);
static int64_t ref_il_v17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 kk = LD(u16, a, 0), acc = 1; (void)kk;
    u16 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = LD(u16, a, i + 0);
    u16 v2 = LD(u16, a, i);
    u16 v3 = (u16)i;
    u16 v4 = (u16)(v1 & 7);
    u16 v5 = (u16)((int16_t)v3 >> v4);
    u16 v6 = (u16)(v5 & 7);
    u16 v7 = (u16)((u16)v2 >> v6);
    u16 v8 = (u16)(v7 + v3);
    u16 v9 = (u16)(acc + v8);
    acc = v9;
    ST(u16, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v18(const void *, void *, intptr_t);
static int64_t ref_il_v18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 1);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)(v1 & 31);
    u32 v5 = (u32)((u64)v3 << v4);
    u32 v6 = (u32)(v5 + v2);
    u32 v7 = (u32)(v3 & 31);
    u32 v8 = (u32)((int32_t)v2 >> v7);
    u32 v9 = (u32)(v5 & 31);
    u32 v10 = (u32)((u32)v3 >> v9);
    ST(u32, d, i, v10);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v19(const void *, void *, intptr_t);
static int64_t ref_il_v19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 3);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)(v2 & 31);
    u32 v5 = (u32)((u64)v1 << v4);
    u32 v6 = (u32)(v1 & 31);
    u32 v7 = (u32)((u32)v2 >> v6);
    u32 v8 = (u32)((int32_t)v5 >> ki);
    u32 v9 = (u32)((u64)v1 << ki);
    u32 v10 = (u32)(v3 & 15);
    u32 v11 = (u32)((int32_t)v8 >> v10);
    u32 v12 = (u32)(acc + v11);
    acc = v12;
    ST(u32, d, i, v11);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v20(const void *, void *, intptr_t);
static int64_t ref_il_v20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 0);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)(v2 & 31);
    u32 v5 = (u32)((int32_t)v3 >> v4);
    u32 v6 = (u32)(v5 & 15);
    u32 v7 = (u32)((u64)v5 << v6);
    u32 v8 = (u32)(v7 ^ v2);
    u32 v9 = (u32)(acc + v8);
    acc = v9;
    }
    return (int64_t)(u64)acc;
}
int64_t il_v21(const void *, void *, intptr_t);
static int64_t ref_il_v21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 kk = LD(u16, a, 0), acc = 1; (void)kk;
    u16 ki = kk & 7; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = LD(u16, a, i + 3);
    u16 v2 = LD(u16, a, i);
    u16 v3 = (u16)i;
    u16 v4 = (u16)((u16)v2 >> ki);
    u16 v5 = (u16)(v2 & 1);
    u16 v6 = (u16)((u64)v3 << v5);
    u16 v7 = (u16)(v6 ^ v1);
    u16 v8 = (u16)(v3 & 7);
    u16 v9 = (u16)((u16)v3 >> v8);
    u16 v10 = (u16)(v9 + v2);
    u16 v11 = (u16)(acc + v10);
    acc = v11;
    ST(u16, d, i, v10);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v22(const void *, void *, intptr_t);
static int64_t ref_il_v22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 3);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)(v1 & 31);
    u32 v5 = (u32)((u32)v3 >> v4);
    u32 v6 = (u32)(v1 & 31);
    u32 v7 = (u32)((int32_t)v5 >> v6);
    u32 v8 = (u32)(acc + v7);
    acc = v8;
    }
    return (int64_t)(u64)acc;
}
int64_t il_v23(const void *, void *, intptr_t);
static int64_t ref_il_v23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 3);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v2 & 1);
    u64 v5 = (u64)((int64_t)v1 >> v4);
    u64 v6 = (u64)(v2 & 31);
    u64 v7 = (u64)((u64)v5 << v6);
    u64 v8 = (u64)((u64)v7 << ki);
    u64 v9 = (u64)(v5 & 7);
    u64 v10 = (u64)((int64_t)v1 >> v9);
    u64 v11 = (u64)((u64)v2 << ki);
    ST(u64, d, i, v11);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v24(const void *, void *, intptr_t);
static int64_t ref_il_v24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 3);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v2 & 63);
    u64 v5 = (u64)((int64_t)v1 >> v4);
    u64 v6 = (u64)((int64_t)v5 >> ki);
    u64 v7 = (u64)(v6 | v1);
    u64 v8 = (u64)((u64)v7 << ki);
    u64 v9 = (u64)(v8 | v7);
    ST(u64, d, i, v9);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v25(const void *, void *, intptr_t);
static int64_t ref_il_v25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 0);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v3 & 63);
    u64 v5 = (u64)((u64)v2 >> v4);
    u64 v6 = (u64)(v5 & 7);
    u64 v7 = (u64)((int64_t)v3 >> v6);
    u64 v8 = (u64)(v7 ^ v1);
    u64 v9 = (u64)((int64_t)v1 >> ki);
    u64 v10 = (u64)(v3 & 7);
    u64 v11 = (u64)((u64)v5 << v10);
    u64 v12 = (u64)(v11 + v1);
    u64 v13 = (u64)((int64_t)v12 >> ki);
    ST(u64, d, i, v13);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v26(const void *, void *, intptr_t);
static int64_t ref_il_v26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 1);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v1 & 7);
    u64 v5 = (u64)((int64_t)v1 >> v4);
    u64 v6 = (u64)(v5 ^ v2);
    u64 v7 = (u64)(acc + v6);
    acc = v7;
    ST(u64, d, i, v6);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v27(const void *, void *, intptr_t);
static int64_t ref_il_v27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 kk = LD(u8, a, 0), acc = 1; (void)kk;
    u8 ki = kk & 7; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = LD(u8, a, i + 1);
    u8 v2 = LD(u8, a, i);
    u8 v3 = (u8)(v1 & 1);
    u8 v4 = (u8)((u8)v1 >> v3);
    u8 v5 = (u8)(v4 ^ v1);
    u8 v6 = (u8)(acc + v5);
    acc = v6;
    }
    return (int64_t)(u64)acc;
}
int64_t il_v28(const void *, void *, intptr_t);
static int64_t ref_il_v28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 kk = LD(u8, a, 0), acc = 1; (void)kk;
    u8 ki = kk & 3; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = LD(u8, a, i + 0);
    u8 v2 = LD(u8, a, i);
    u8 v3 = (u8)(v1 & 7);
    u8 v4 = (u8)((u8)v1 >> v3);
    u8 v5 = (u8)(v1 & 1);
    u8 v6 = (u8)((int8_t)v2 >> v5);
    u8 v7 = (u8)(v1 & 1);
    u8 v8 = (u8)((u64)v1 << v7);
    u8 v9 = (u8)(acc + v8);
    acc = v9;
    ST(u8, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v29(const void *, void *, intptr_t);
static int64_t ref_il_v29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 1);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v2 & 1);
    u64 v5 = (u64)((u64)v2 >> v4);
    u64 v6 = (u64)(v5 & 31);
    u64 v7 = (u64)((int64_t)v3 >> v6);
    u64 v8 = (u64)(v7 | v2);
    u64 v9 = (u64)(v7 & 63);
    u64 v10 = (u64)((u64)v5 >> v9);
    u64 v11 = (u64)(acc + v10);
    acc = v11;
    }
    return (int64_t)(u64)acc;
}
int64_t il_v30(const void *, void *, intptr_t);
static int64_t ref_il_v30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 kk = LD(u8, a, 0), acc = 1; (void)kk;
    u8 ki = kk & 7; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = LD(u8, a, i + 3);
    u8 v2 = LD(u8, a, i);
    u8 v3 = (u8)(v2 & 7);
    u8 v4 = (u8)((u64)v1 << v3);
    u8 v5 = (u8)(v2 & 7);
    u8 v6 = (u8)((u8)v2 >> v5);
    u8 v7 = (u8)(v6 ^ v1);
    u8 v8 = (u8)((int8_t)v4 >> ki);
    u8 v9 = (u8)(acc + v8);
    acc = v9;
    }
    return (int64_t)(u64)acc;
}
int64_t il_v31(const void *, void *, intptr_t);
static int64_t ref_il_v31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 kk = LD(u8, a, 0), acc = 1; (void)kk;
    u8 ki = kk & 7; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = LD(u8, a, i + 0);
    u8 v2 = LD(u8, a, i);
    u8 v3 = (u8)(v2 & 7);
    u8 v4 = (u8)((u64)v2 << v3);
    u8 v5 = (u8)(v4 | v2);
    u8 v6 = (u8)((int8_t)v5 >> ki);
    u8 v7 = (u8)(v2 & 7);
    u8 v8 = (u8)((int8_t)v5 >> v7);
    u8 v9 = (u8)(v8 + v5);
    u8 v10 = (u8)((u64)v6 << ki);
    u8 v11 = (u8)(v10 | v1);
    u8 v12 = (u8)(v4 & 1);
    u8 v13 = (u8)((int8_t)v6 >> v12);
    u8 v14 = (u8)(acc + v13);
    acc = v14;
    ST(u8, d, i, v13);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v32(const void *, void *, intptr_t);
static int64_t ref_il_v32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 0);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v1 & 63);
    u64 v5 = (u64)((u64)v3 >> v4);
    u64 v6 = (u64)(v5 & 31);
    u64 v7 = (u64)((u64)v2 >> v6);
    ST(u64, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v33(const void *, void *, intptr_t);
static int64_t ref_il_v33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 kk = LD(u8, a, 0), acc = 1; (void)kk;
    u8 ki = kk & 3; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = LD(u8, a, i + 1);
    u8 v2 = LD(u8, a, i);
    u8 v3 = (u8)(v2 & 7);
    u8 v4 = (u8)((u64)v1 << v3);
    u8 v5 = (u8)(v2 & 1);
    u8 v6 = (u8)((u64)v4 << v5);
    u8 v7 = (u8)(v6 | v2);
    u8 v8 = (u8)(v1 & 7);
    u8 v9 = (u8)((u64)v7 << v8);
    u8 v10 = (u8)(v9 ^ v2);
    u8 v11 = (u8)(v4 & 7);
    u8 v12 = (u8)((u64)v10 << v11);
    u8 v13 = (u8)((int8_t)v12 >> ki);
    u8 v14 = (u8)(v13 + v10);
    u8 v15 = (u8)(acc + v14);
    acc = v15;
    ST(u8, d, i, v14);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v34(const void *, void *, intptr_t);
static int64_t ref_il_v34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 0);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)(v3 & 31);
    u32 v5 = (u32)((u64)v2 << v4);
    u32 v6 = (u32)(v5 | v1);
    u32 v7 = (u32)(v5 & 31);
    u32 v8 = (u32)((u32)v6 >> v7);
    u32 v9 = (u32)((u32)v5 >> ki);
    u32 v10 = (u32)(v9 + v5);
    u32 v11 = (u32)(v9 & 31);
    u32 v12 = (u32)((u32)v5 >> v11);
    u32 v13 = (u32)(v12 + v10);
    u32 v14 = (u32)((u32)v8 >> ki);
    u32 v15 = (u32)(acc + v14);
    acc = v15;
    ST(u32, d, i, v14);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v35(const void *, void *, intptr_t);
static int64_t ref_il_v35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 kk = LD(u16, a, 0), acc = 1; (void)kk;
    u16 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = LD(u16, a, i + 1);
    u16 v2 = LD(u16, a, i);
    u16 v3 = (u16)i;
    u16 v4 = (u16)(v2 & 15);
    u16 v5 = (u16)((u64)v1 << v4);
    u16 v6 = (u16)(v3 & 15);
    u16 v7 = (u16)((u64)v3 << v6);
    u16 v8 = (u16)(v7 ^ v3);
    u16 v9 = (u16)(v1 & 1);
    u16 v10 = (u16)((int16_t)v3 >> v9);
    u16 v11 = (u16)((int16_t)v1 >> ki);
    u16 v12 = (u16)(v7 & 7);
    u16 v13 = (u16)((u16)v10 >> v12);
    u16 v14 = (u16)(v13 | v7);
    ST(u16, d, i, v14);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v36(const void *, void *, intptr_t);
static int64_t ref_il_v36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 kk = LD(u64, a, 0), acc = 1; (void)kk;
    u64 ki = kk & 63; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u64 v1 = LD(u64, a, i + 1);
    u64 v2 = LD(u64, a, i);
    u64 v3 = (u64)i;
    u64 v4 = (u64)(v1 & 7);
    u64 v5 = (u64)((u64)v3 << v4);
    u64 v6 = (u64)(acc + v5);
    acc = v6;
    ST(u64, d, i, v5);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v37(const void *, void *, intptr_t);
static int64_t ref_il_v37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 kk = LD(u16, a, 0), acc = 1; (void)kk;
    u16 ki = kk & 15; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u16 v1 = LD(u16, a, i + 0);
    u16 v2 = LD(u16, a, i);
    u16 v3 = (u16)i;
    u16 v4 = (u16)((u16)v3 >> ki);
    u16 v5 = (u16)((u16)v4 >> ki);
    u16 v6 = (u16)(v5 & 1);
    u16 v7 = (u16)((u16)v2 >> v6);
    u16 v8 = (u16)(v7 ^ v5);
    ST(u16, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v38(const void *, void *, intptr_t);
static int64_t ref_il_v38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 kk = LD(u32, a, 0), acc = 1; (void)kk;
    u32 ki = kk & 31; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u32 v1 = LD(u32, a, i + 0);
    u32 v2 = LD(u32, a, i);
    u32 v3 = (u32)i;
    u32 v4 = (u32)((int32_t)v1 >> ki);
    u32 v5 = (u32)(v4 ^ v1);
    u32 v6 = (u32)(v2 & 15);
    u32 v7 = (u32)((u64)v3 << v6);
    ST(u32, d, i, v7);
    }
    return (int64_t)(u64)acc;
}
int64_t il_v39(const void *, void *, intptr_t);
static int64_t ref_il_v39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 kk = LD(u8, a, 0), acc = 1; (void)kk;
    u8 ki = kk & 7; (void)ki; for (intptr_t i = 0; i < n; i++) {
    u8 v1 = LD(u8, a, i + 0);
    u8 v2 = LD(u8, a, i);
    u8 v3 = (u8)((u64)v1 << ki);
    u8 v4 = (u8)(v1 & 7);
    u8 v5 = (u8)((u8)v3 >> v4);
    u8 v6 = (u8)(v1 & 1);
    u8 v7 = (u8)((u64)v1 << v6);
    u8 v8 = (u8)(v7 + v3);
    u8 v9 = (u8)(acc + v8);
    acc = v9;
    ST(u8, d, i, v8);
    }
    return (int64_t)(u64)acc;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"il_v0", il_v0, ref_il_v0},
    {"il_v1", il_v1, ref_il_v1},
    {"il_v2", il_v2, ref_il_v2},
    {"il_v3", il_v3, ref_il_v3},
    {"il_v4", il_v4, ref_il_v4},
    {"il_v5", il_v5, ref_il_v5},
    {"il_v6", il_v6, ref_il_v6},
    {"il_v7", il_v7, ref_il_v7},
    {"il_v8", il_v8, ref_il_v8},
    {"il_v9", il_v9, ref_il_v9},
    {"il_v10", il_v10, ref_il_v10},
    {"il_v11", il_v11, ref_il_v11},
    {"il_v12", il_v12, ref_il_v12},
    {"il_v13", il_v13, ref_il_v13},
    {"il_v14", il_v14, ref_il_v14},
    {"il_v15", il_v15, ref_il_v15},
    {"il_v16", il_v16, ref_il_v16},
    {"il_v17", il_v17, ref_il_v17},
    {"il_v18", il_v18, ref_il_v18},
    {"il_v19", il_v19, ref_il_v19},
    {"il_v20", il_v20, ref_il_v20},
    {"il_v21", il_v21, ref_il_v21},
    {"il_v22", il_v22, ref_il_v22},
    {"il_v23", il_v23, ref_il_v23},
    {"il_v24", il_v24, ref_il_v24},
    {"il_v25", il_v25, ref_il_v25},
    {"il_v26", il_v26, ref_il_v26},
    {"il_v27", il_v27, ref_il_v27},
    {"il_v28", il_v28, ref_il_v28},
    {"il_v29", il_v29, ref_il_v29},
    {"il_v30", il_v30, ref_il_v30},
    {"il_v31", il_v31, ref_il_v31},
    {"il_v32", il_v32, ref_il_v32},
    {"il_v33", il_v33, ref_il_v33},
    {"il_v34", il_v34, ref_il_v34},
    {"il_v35", il_v35, ref_il_v35},
    {"il_v36", il_v36, ref_il_v36},
    {"il_v37", il_v37, ref_il_v37},
    {"il_v38", il_v38, ref_il_v38},
    {"il_v39", il_v39, ref_il_v39},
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
    printf("lane_shifts: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
