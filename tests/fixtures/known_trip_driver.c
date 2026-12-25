/* Reference functions and checks of known_trip.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
static inline float BF32(u32 v) { float r; memcpy(&r, &v, 4); return r; }
static inline double BF64(u64 v) { double r; memcpy(&r, &v, 8); return r; }
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
int64_t kt_0(const void *, void *, intptr_t);
static int64_t ref_kt_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u64 s0 = (u64)0; intptr_t i0;
    for (i0 = 0; i0 < 8; i0++) { u64 x = LD(u64, a, i0 + 0), y = (u64)(x ^ 3u); s0 = (u64)(s0 ^ y);
        ST(u64, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u64 s1 = (u64)0; intptr_t i1;
    u64 w1[160];
    for (i1 = 0; i1 < 64; i1++) { u64 x = LD(u64, a, i1 + 1), y = (u64)(x ^ 77u); s1 = (u64)(s1 ^ y);
        ST(u64, w1, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    z += w1[63];
    return (int64_t)z;
}
int64_t kt_1(const void *, void *, intptr_t);
static int64_t ref_kt_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u8 s0 = (u8)0; intptr_t i0;
    for (i0 = 2; i0 < 6; i0++) { u8 x = LD(u8, a, i0 + j * 3), y = (u8)(x ^ 3u); s0 = (u8)(s0 | y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u32 s1 = (u32)0; intptr_t i1;
    for (i1 = 1; i1 < 49; i1++) { u32 x = LD(u32, a, i1 + j * 3), y = (u32)(x * 77u); s1 = (u32)(s1 + y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u8 s2 = (u8)5; intptr_t i2;
    for (i2 = 0; i2 < 24; i2++) { u8 x = LD(u8, a, i2 + j * 3), y = (u8)(x ^ 77u); s2 = (u8)(s2 ^ y);
        ST(u8, d, i2, y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_2(const void *, void *, intptr_t);
static int64_t ref_kt_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)0; intptr_t i0;
    for (i0 = 0; i0 < 32; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 3u); s0 = (u32)(s0 | y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u16 s1 = (u16)5; intptr_t i1;
    for (i1 = 1; i1 < 37; i1++) { u16 x = LD(u16, a, i1 + j * 3), y = (u16)(x * 1u); s1 = (u16)(s1 + y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u8 s2 = (u8)0; intptr_t i2;
    for (i2 = 2; i2 < 66; i2++) { u8 x = LD(u8, a, i2 + j * 3), y = (u8)(x ^ 77u); s2 = (u8)(s2 + y);
        ST(u8, d, i2, y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_3(const void *, void *, intptr_t);
static int64_t ref_kt_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u8 s0 = (u8)5; intptr_t i0;
    for (i0 = 0; i0 < 64; i0++) { u8 x = LD(u8, a, i0 + j * 3), y = (u8)(x ^ 1u); s0 = (u8)(s0 ^ y);
        ST(u8, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_4(const void *, void *, intptr_t);
static int64_t ref_kt_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u16 s0 = (u16)0; intptr_t i0;
    for (i0 = 2; i0 < 42; i0++) { u16 x = LD(u16, a, i0 + j * 3), y = (u16)(x * 77u); s0 = (u16)(s0 + y);
        ST(u16, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u8 s1 = (u8)5; intptr_t i1;
    for (i1 = 0; i1 < 32; i1++) { u8 x = LD(u8, a, i1 + j * 3), y = (u8)(x ^ 1u); s1 = (u8)(s1 + y);
        ST(u8, d, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_5(const void *, void *, intptr_t);
static int64_t ref_kt_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u64 s0 = (u64)0; intptr_t i0;
    for (i0 = 0; i0 < 24; i0++) { u64 x = LD(u64, a, i0 + 0), y = (u64)(x ^ 3u); s0 = (u64)(s0 ^ y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u16 s1 = (u16)0; intptr_t i1;
    u16 w1[160];
    for (i1 = 0; i1 < 30; i1++) { u16 x = LD(u16, a, i1 + 1), y = (u16)(x * 77u); s1 = (u16)(s1 + y);
        ST(u16, w1, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    z += w1[29];
    u16 s2 = (u16)0; intptr_t i2;
    for (i2 = 1; i2 < 5; i2++) { u16 x = LD(u16, a, i2 + 2), y = (u16)(x * 3u); s2 = (u16)(s2 ^ y);
        ST(u16, d, i2, y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_6(const void *, void *, intptr_t);
static int64_t ref_kt_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u16 s0 = (u16)0; intptr_t i0;
    for (i0 = 0; i0 < 17; i0++) { u16 x = LD(u16, a, i0 + j * 3), y = (u16)(x * 77u); s0 = (u16)(s0 | y);
        ST(u16, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_7(const void *, void *, intptr_t);
static int64_t ref_kt_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u64 s0 = (u64)0; intptr_t i0;
    for (i0 = 0; i0 < 48; i0++) { u64 x = LD(u64, a, i0 + 0), y = (u64)(x ^ 77u); s0 = (u64)(s0 ^ y);
        ST(u64, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u32 s1 = (u32)0; intptr_t i1;
    for (i1 = 2; i1 < 130; i1++) { u32 x = LD(u32, a, i1 + 1), y = (u32)(x * 3u); s1 = (u32)(s1 + y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u64 s2 = (u64)0; intptr_t i2;
    u64 w2[160];
    for (i2 = 0; i2 < 64; i2++) { u64 x = LD(u64, a, i2 + 2), y = (u64)(x ^ 77u); s2 = (u64)(s2 ^ y);
        ST(u64, w2, i2, y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    z += w2[63];
    return (int64_t)z;
}
int64_t kt_8(const void *, void *, intptr_t);
static int64_t ref_kt_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u64 s0 = (u64)0; intptr_t i0;
    u64 w0[160];
    for (i0 = 0; i0 < 48; i0++) { u64 x = LD(u64, a, i0 + 0), y = (u64)(x ^ 3u); s0 = (u64)(s0 + y);
        ST(u64, w0, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    z += w0[47];
    u8 s1 = (u8)5; intptr_t i1;
    for (i1 = 0; i1 < 48; i1++) { u8 x = LD(u8, a, i1 + 1), y = (u8)(x ^ 3u); s1 = (u8)(s1 + y);
        ST(u8, d, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_9(const void *, void *, intptr_t);
static int64_t ref_kt_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)0; intptr_t i0;
    u16 w0[160];
    for (i0 = 0; i0 < 0; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 77u); s0 = (u16)(s0 + y);
        ST(u16, w0, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u32 s1 = (u32)0; intptr_t i1;
    u32 w1[160];
    for (i1 = 2; i1 < 50; i1++) { u32 x = LD(u32, a, i1 + 1), y = (u32)(x * 77u); s1 = (u32)(s1 ^ y);
        ST(u32, w1, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    z += w1[49];
    return (int64_t)z;
}
int64_t kt_10(const void *, void *, intptr_t);
static int64_t ref_kt_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 2; i0 < 66; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 77u); s0 = (u32)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u16 s1 = (u16)5; intptr_t i1;
    for (i1 = 0; i1 < 0; i1++) { u16 x = LD(u16, a, i1 + j * 3), y = (u16)(x * 77u); s1 = (u16)(s1 + y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_11(const void *, void *, intptr_t);
static int64_t ref_kt_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u32 s0 = (u32)0; intptr_t i0;
    for (i0 = 0; i0 < 32; i0++) { u32 x = LD(u32, a, i0 + 0), y = (u32)(x * 77u); s0 = (u32)(s0 + y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u8 s1 = (u8)0; intptr_t i1;
    for (i1 = 0; i1 < 17; i1++) { u8 x = LD(u8, a, i1 + 1), y = (u8)(x ^ 3u); s1 = (u8)(s1 | y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_12(const void *, void *, intptr_t);
static int64_t ref_kt_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)0; intptr_t i0;
    for (i0 = 0; i0 < 16; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 3u); s0 = (u32)(s0 + y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_13(const void *, void *, intptr_t);
static int64_t ref_kt_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u64 s0 = (u64)5; intptr_t i0;
    for (i0 = 2; i0 < 50; i0++) { u64 x = LD(u64, a, i0 + j * 3), y = (u64)(x ^ 3u); s0 = (u64)(s0 + y);
        ST(u64, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_14(const void *, void *, intptr_t);
static int64_t ref_kt_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 0; i0 < 16; i0++) { u32 x = LD(u32, a, i0 + 0), y = (u32)(x * 3u); s0 = (u32)(s0 | y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u8 s1 = (u8)5; intptr_t i1;
    for (i1 = 2; i1 < 2; i1++) { u8 x = LD(u8, a, i1 + 1), y = (u8)(x ^ 77u); s1 = (u8)(s1 | y);
        ST(u8, d, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u64 s2 = (u64)5; intptr_t i2;
    for (i2 = 0; i2 < 40; i2++) { u64 x = LD(u64, a, i2 + 2), y = (u64)(x ^ 77u); s2 = (u64)(s2 + y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_15(const void *, void *, intptr_t);
static int64_t ref_kt_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u32 s0 = (u32)0; intptr_t i0;
    for (i0 = 2; i0 < 50; i0++) { u32 x = LD(u32, a, i0 + 0), y = (u32)(x * 1u); s0 = (u32)(s0 + y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_16(const void *, void *, intptr_t);
static int64_t ref_kt_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u64 s0 = (u64)0; intptr_t i0;
    for (i0 = 0; i0 < 1; i0++) { u64 x = LD(u64, a, i0 + j * 3), y = (u64)(x ^ 1u); s0 = (u64)(s0 ^ y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u8 s1 = (u8)0; intptr_t i1;
    for (i1 = 0; i1 < 64; i1++) { u8 x = LD(u8, a, i1 + j * 3), y = (u8)(x ^ 3u); s1 = (u8)(s1 + y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u32 s2 = (u32)0; intptr_t i2;
    for (i2 = 0; i2 < 48; i2++) { u32 x = LD(u32, a, i2 + j * 3), y = (u32)(x * 3u); s2 = (u32)(s2 ^ y);
        ST(u32, d, i2, y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_17(const void *, void *, intptr_t);
static int64_t ref_kt_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 1; i0 < 17; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 1u); s0 = (u32)(s0 + y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_18(const void *, void *, intptr_t);
static int64_t ref_kt_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u64 s0 = (u64)5; intptr_t i0;
    for (i0 = 0; i0 < 40; i0++) { u64 x = LD(u64, a, i0 + 0), y = (u64)(x ^ 3u); s0 = (u64)(s0 | y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u8 s1 = (u8)5; intptr_t i1;
    for (i1 = 0; i1 < 16; i1++) { u8 x = LD(u8, a, i1 + 1), y = (u8)(x ^ 3u); s1 = (u8)(s1 + y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u16 s2 = (u16)0; intptr_t i2;
    for (i2 = 0; i2 < 36; i2++) { u16 x = LD(u16, a, i2 + 2), y = (u16)(x * 1u); s2 = (u16)(s2 ^ y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_19(const void *, void *, intptr_t);
static int64_t ref_kt_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)5; intptr_t i0;
    for (i0 = 1; i0 < 129; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 77u); s0 = (u16)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u64 s1 = (u64)z; intptr_t i1;
    u64 w1[160];
    for (i1 = 2; i1 < 10; i1++) { u64 x = LD(u64, a, i1 + 1), y = (u64)(x ^ 77u); s1 = (u64)(s1 + y);
        ST(u64, w1, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    z += w1[9];
    u64 s2 = (u64)5; intptr_t i2;
    for (i2 = 0; i2 < 32; i2++) { u64 x = LD(u64, a, i2 + 2), y = (u64)(x ^ 3u); s2 = (u64)(s2 ^ y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_20(const void *, void *, intptr_t);
static int64_t ref_kt_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 0; i0 < 1; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 1u); s0 = (u32)(s0 ^ y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_21(const void *, void *, intptr_t);
static int64_t ref_kt_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)0; intptr_t i0;
    for (i0 = 0; i0 < 17; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 77u); s0 = (u32)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_22(const void *, void *, intptr_t);
static int64_t ref_kt_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u64 s0 = (u64)0; intptr_t i0;
    for (i0 = 1; i0 < 49; i0++) { u64 x = LD(u64, a, i0 + 0), y = (u64)(x ^ 3u); s0 = (u64)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_23(const void *, void *, intptr_t);
static int64_t ref_kt_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 1; i0 < 25; i0++) { u32 x = LD(u32, a, i0 + 0), y = (u32)(x * 1u); s0 = (u32)(s0 + y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_24(const void *, void *, intptr_t);
static int64_t ref_kt_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u8 s0 = (u8)0; intptr_t i0;
    for (i0 = 0; i0 < 4; i0++) { u8 x = LD(u8, a, i0 + 0), y = (u8)(x ^ 77u); s0 = (u8)(s0 ^ y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_25(const void *, void *, intptr_t);
static int64_t ref_kt_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u32 s0 = (u32)0; intptr_t i0;
    u32 w0[160];
    for (i0 = 0; i0 < 36; i0++) { u32 x = LD(u32, a, i0 + 0), y = (u32)(x * 3u); s0 = (u32)(s0 + y);
        ST(u32, w0, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    z += w0[35];
    return (int64_t)z;
}
int64_t kt_26(const void *, void *, intptr_t);
static int64_t ref_kt_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u16 s0 = (u16)0; intptr_t i0;
    for (i0 = 0; i0 < 16; i0++) { u16 x = LD(u16, a, i0 + j * 3), y = (u16)(x * 3u); s0 = (u16)(s0 + y);
        ST(u16, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u32 s1 = (u32)0; intptr_t i1;
    for (i1 = 0; i1 < 0; i1++) { u32 x = LD(u32, a, i1 + j * 3), y = (u32)(x * 1u); s1 = (u32)(s1 ^ y);
        ST(u32, d, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u32 s2 = (u32)0; intptr_t i2;
    for (i2 = 2; i2 < 130; i2++) { u32 x = LD(u32, a, i2 + j * 3), y = (u32)(x * 1u); s2 = (u32)(s2 ^ y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_27(const void *, void *, intptr_t);
static int64_t ref_kt_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)0; intptr_t i0;
    for (i0 = 1; i0 < 5; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 1u); s0 = (u16)(s0 + y);
        ST(u16, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u32 s1 = (u32)0; intptr_t i1;
    u32 w1[160];
    for (i1 = 1; i1 < 129; i1++) { u32 x = LD(u32, a, i1 + 1), y = (u32)(x * 77u); s1 = (u32)(s1 ^ y);
        ST(u32, w1, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    z += w1[128];
    return (int64_t)z;
}
int64_t kt_28(const void *, void *, intptr_t);
static int64_t ref_kt_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u32 s0 = (u32)0; intptr_t i0;
    for (i0 = 0; i0 < 64; i0++) { u32 x = LD(u32, a, i0 + 0), y = (u32)(x * 77u); s0 = (u32)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_29(const void *, void *, intptr_t);
static int64_t ref_kt_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)0; intptr_t i0;
    for (i0 = 2; i0 < 42; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 1u); s0 = (u32)(s0 | y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_30(const void *, void *, intptr_t);
static int64_t ref_kt_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 0; i0 < 17; i0++) { u32 x = LD(u32, a, i0 + 0), y = (u32)(x * 3u); s0 = (u32)(s0 ^ y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_31(const void *, void *, intptr_t);
static int64_t ref_kt_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u64 s0 = (u64)5; intptr_t i0;
    for (i0 = 0; i0 < 16; i0++) { u64 x = LD(u64, a, i0 + 0), y = (u64)(x ^ 77u); s0 = (u64)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u8 s1 = (u8)5; intptr_t i1;
    u8 w1[160];
    for (i1 = 0; i1 < 4; i1++) { u8 x = LD(u8, a, i1 + 1), y = (u8)(x ^ 1u); s1 = (u8)(s1 ^ y);
        ST(u8, w1, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    z += w1[3];
    return (int64_t)z;
}
int64_t kt_32(const void *, void *, intptr_t);
static int64_t ref_kt_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)5; intptr_t i0;
    u16 w0[160];
    for (i0 = 1; i0 < 25; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 77u); s0 = (u16)(s0 ^ y);
        ST(u16, w0, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    z += w0[24];
    u64 s1 = (u64)z; intptr_t i1;
    u64 w1[160];
    for (i1 = 0; i1 < 40; i1++) { u64 x = LD(u64, a, i1 + 1), y = (u64)(x ^ 3u); s1 = (u64)(s1 + y);
        ST(u64, w1, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    z += w1[39];
    u16 s2 = (u16)0; intptr_t i2;
    for (i2 = 0; i2 < 0; i2++) { u16 x = LD(u16, a, i2 + 2), y = (u16)(x * 3u); s2 = (u16)(s2 + y);
        ST(u16, d, i2, y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_33(const void *, void *, intptr_t);
static int64_t ref_kt_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 0; i0 < 16; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 77u); s0 = (u32)(s0 | y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_34(const void *, void *, intptr_t);
static int64_t ref_kt_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u64 s0 = (u64)5; intptr_t i0;
    for (i0 = 2; i0 < 66; i0++) { u64 x = LD(u64, a, i0 + j * 3), y = (u64)(x ^ 1u); s0 = (u64)(s0 + y);
        ST(u64, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u32 s1 = (u32)0; intptr_t i1;
    for (i1 = 0; i1 < 24; i1++) { u32 x = LD(u32, a, i1 + j * 3), y = (u32)(x * 77u); s1 = (u32)(s1 ^ y);
        ST(u32, d, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_35(const void *, void *, intptr_t);
static int64_t ref_kt_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u64 s0 = (u64)z; intptr_t i0;
    for (i0 = 0; i0 < 8; i0++) { u64 x = LD(u64, a, i0 + j * 3), y = (u64)(x ^ 3u); s0 = (u64)(s0 ^ y);
        ST(u64, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_36(const void *, void *, intptr_t);
static int64_t ref_kt_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u64 s0 = (u64)0; intptr_t i0;
    for (i0 = 0; i0 < 17; i0++) { u64 x = LD(u64, a, i0 + 0), y = (u64)(x ^ 3u); s0 = (u64)(s0 + y);
        ST(u64, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u64 s1 = (u64)5; intptr_t i1;
    for (i1 = 0; i1 < 4; i1++) { u64 x = LD(u64, a, i1 + 1), y = (u64)(x ^ 3u); s1 = (u64)(s1 | y);
        ST(u64, d, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_37(const void *, void *, intptr_t);
static int64_t ref_kt_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u8 s0 = (u8)0; intptr_t i0;
    for (i0 = 1; i0 < 49; i0++) { u8 x = LD(u8, a, i0 + j * 3), y = (u8)(x ^ 3u); s0 = (u8)(s0 | y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_38(const void *, void *, intptr_t);
static int64_t ref_kt_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)0; intptr_t i0;
    u16 w0[160];
    for (i0 = 2; i0 < 26; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 77u); s0 = (u16)(s0 + y);
        ST(u16, w0, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    z += w0[25];
    return (int64_t)z;
}
int64_t kt_39(const void *, void *, intptr_t);
static int64_t ref_kt_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u16 s0 = (u16)0; intptr_t i0;
    for (i0 = 0; i0 < 4; i0++) { u16 x = LD(u16, a, i0 + j * 3), y = (u16)(x * 1u); s0 = (u16)(s0 ^ y);
        ST(u16, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u64 s1 = (u64)z; intptr_t i1;
    for (i1 = 1; i1 < 129; i1++) { u64 x = LD(u64, a, i1 + j * 3), y = (u64)(x ^ 3u); s1 = (u64)(s1 + y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u8 s2 = (u8)5; intptr_t i2;
    for (i2 = 0; i2 < 8; i2++) { u8 x = LD(u8, a, i2 + j * 3), y = (u8)(x ^ 77u); s2 = (u8)(s2 + y);
        ST(u8, d, i2, y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_40(const void *, void *, intptr_t);
static int64_t ref_kt_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)0; intptr_t i0;
    for (i0 = 0; i0 < 64; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 1u); s0 = (u16)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_41(const void *, void *, intptr_t);
static int64_t ref_kt_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)0; intptr_t i0;
    for (i0 = 0; i0 < 30; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 3u); s0 = (u16)(s0 + y);
        ST(u16, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_42(const void *, void *, intptr_t);
static int64_t ref_kt_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 2; i0 < 18; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 3u); s0 = (u32)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u8 s1 = (u8)0; intptr_t i1;
    for (i1 = 2; i1 < 34; i1++) { u8 x = LD(u8, a, i1 + j * 3), y = (u8)(x ^ 3u); s1 = (u8)(s1 ^ y);
        ST(u8, d, i1, y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_43(const void *, void *, intptr_t);
static int64_t ref_kt_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 0; i0 < 64; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 3u); s0 = (u32)(s0 + y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_44(const void *, void *, intptr_t);
static int64_t ref_kt_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t j = 0; j < n; j++) {
    u32 s0 = (u32)5; intptr_t i0;
    for (i0 = 0; i0 < 48; i0++) { u32 x = LD(u32, a, i0 + j * 3), y = (u32)(x * 77u); s0 = (u32)(s0 ^ y);
        ST(u32, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    }
    return (int64_t)z;
}
int64_t kt_45(const void *, void *, intptr_t);
static int64_t ref_kt_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u32 s0 = (u32)0; intptr_t i0;
    for (i0 = 1; i0 < 65; i0++) { u32 x = LD(u32, a, i0 + 0), y = (u32)(x * 3u); s0 = (u32)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
int64_t kt_46(const void *, void *, intptr_t);
static int64_t ref_kt_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)5; intptr_t i0;
    for (i0 = 0; i0 < 36; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 77u); s0 = (u16)(s0 ^ y);
        ST(u16, d, i0, y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    u16 s1 = (u16)0; intptr_t i1;
    for (i1 = 0; i1 < 4; i1++) { u16 x = LD(u16, a, i1 + 1), y = (u16)(x * 77u); s1 = (u16)(s1 + y);
    }
    z = ((u64)s1 + (u64)i1 * 1000003) ^ z;
    u8 s2 = (u8)0; intptr_t i2;
    u8 w2[160];
    for (i2 = 0; i2 < 8; i2++) { u8 x = LD(u8, a, i2 + 2), y = (u8)(x ^ 1u); s2 = (u8)(s2 | y);
        ST(u8, w2, i2, y);
    }
    z = ((u64)s2 + (u64)i2 * 1000003) ^ z;
    z += w2[7];
    return (int64_t)z;
}
int64_t kt_47(const void *, void *, intptr_t);
static int64_t ref_kt_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    u16 s0 = (u16)0; intptr_t i0;
    for (i0 = 0; i0 < 64; i0++) { u16 x = LD(u16, a, i0 + 0), y = (u16)(x * 1u); s0 = (u16)(s0 + y);
    }
    z = ((u64)s0 + (u64)i0 * 1000003) ^ z;
    return (int64_t)z;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"kt_0", kt_0, ref_kt_0},
    {"kt_1", kt_1, ref_kt_1},
    {"kt_2", kt_2, ref_kt_2},
    {"kt_3", kt_3, ref_kt_3},
    {"kt_4", kt_4, ref_kt_4},
    {"kt_5", kt_5, ref_kt_5},
    {"kt_6", kt_6, ref_kt_6},
    {"kt_7", kt_7, ref_kt_7},
    {"kt_8", kt_8, ref_kt_8},
    {"kt_9", kt_9, ref_kt_9},
    {"kt_10", kt_10, ref_kt_10},
    {"kt_11", kt_11, ref_kt_11},
    {"kt_12", kt_12, ref_kt_12},
    {"kt_13", kt_13, ref_kt_13},
    {"kt_14", kt_14, ref_kt_14},
    {"kt_15", kt_15, ref_kt_15},
    {"kt_16", kt_16, ref_kt_16},
    {"kt_17", kt_17, ref_kt_17},
    {"kt_18", kt_18, ref_kt_18},
    {"kt_19", kt_19, ref_kt_19},
    {"kt_20", kt_20, ref_kt_20},
    {"kt_21", kt_21, ref_kt_21},
    {"kt_22", kt_22, ref_kt_22},
    {"kt_23", kt_23, ref_kt_23},
    {"kt_24", kt_24, ref_kt_24},
    {"kt_25", kt_25, ref_kt_25},
    {"kt_26", kt_26, ref_kt_26},
    {"kt_27", kt_27, ref_kt_27},
    {"kt_28", kt_28, ref_kt_28},
    {"kt_29", kt_29, ref_kt_29},
    {"kt_30", kt_30, ref_kt_30},
    {"kt_31", kt_31, ref_kt_31},
    {"kt_32", kt_32, ref_kt_32},
    {"kt_33", kt_33, ref_kt_33},
    {"kt_34", kt_34, ref_kt_34},
    {"kt_35", kt_35, ref_kt_35},
    {"kt_36", kt_36, ref_kt_36},
    {"kt_37", kt_37, ref_kt_37},
    {"kt_38", kt_38, ref_kt_38},
    {"kt_39", kt_39, ref_kt_39},
    {"kt_40", kt_40, ref_kt_40},
    {"kt_41", kt_41, ref_kt_41},
    {"kt_42", kt_42, ref_kt_42},
    {"kt_43", kt_43, ref_kt_43},
    {"kt_44", kt_44, ref_kt_44},
    {"kt_45", kt_45, ref_kt_45},
    {"kt_46", kt_46, ref_kt_46},
    {"kt_47", kt_47, ref_kt_47},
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
    printf("known_trip: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
