/* Reference functions and checks of div_chain.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
static inline float BF32(u32 v) { float r; memcpy(&r, &v, 4); return r; }
static inline double BF64(u64 v) { double r; memcpy(&r, &v, 8); return r; }
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
int64_t dc_0(const void *, void *, intptr_t);
static int64_t ref_dc_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)((int32_t)x >> 7);
        u32 v1 = (u32)(v0 + (u32)946919ll);
        u32 v2 = (u32)((int32_t)x % (int32_t)3ll);
        u32 v3 = (u32)(v1 * (u32)-7ll);
        u32 v4 = (u32)(v1 / (u32)60ull);
        u32 v5 = (u32)(v4 * (u32)60ll);
        u32 v6 = (u32)(v1 - v5);
        u32 v7 = (u32)(v5 * (u32)1000003ll);
        u32 v8 = (u32)((int32_t)v5 % (int32_t)5ll);
        z = z * 1000003 ^ (u64)v5;
        z = z * 1000003 ^ (u64)v6;
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
    }
    return (int64_t)z;
}
int64_t dc_1(const void *, void *, intptr_t);
static int64_t ref_dc_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)((int32_t)x >> 1);
        u32 v1 = (u32)(v0 + (u32)719468ll);
        u32 v2 = (u32)((int32_t)v1 % (int32_t)100ll);
        u32 v3 = (u32)((int32_t)v1 / (int32_t)97ll);
        u32 v4 = (u32)((int32_t)v1 / (int32_t)36524ll);
        u32 v5 = (u32)(v4 * (u32)5ll);
        u32 v6 = (u32)(v1 - v5);
        u32 v7 = (u32)((int32_t)v5 / (int32_t)153ll);
        u32 v8 = (u32)(v5 / (u32)5ull);
        u32 v9 = (u32)((int32_t)v6 / (int32_t)153ll);
        u32 v10 = (u32)((int32_t)v7 / (int32_t)400ll);
        u32 v11 = (u32)((int32_t)v8 / (int32_t)7ll);
        u32 v12 = (u32)(v11 * (u32)7ll);
        u32 v13 = (u32)(v8 - v12);
        u32 v14 = (u32)((int32_t)v13 / (int32_t)1000ll);
        u32 v15 = (u32)((int32_t)v14 % (int32_t)100ll);
        u32 v16 = (u32)(v15 / (u32)1048576ull);
        u32 v17 = (u32)((int32_t)v14 / (int32_t)4ll);
        z = z * 1000003 ^ (u64)v14;
        z = z * 1000003 ^ (u64)v15;
        z = z * 1000003 ^ (u64)v16;
        z = z * 1000003 ^ (u64)v17;
    }
    return (int64_t)z;
}
int64_t dc_2(const void *, void *, intptr_t);
static int64_t ref_dc_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483648ull);
        u64 v1 = (u64)(v0 + (u64)1ll);
        u64 v2 = (u64)((int64_t)v1 >> 45);
        u64 v3 = (u64)((int64_t)v2 <= 0 ? v2 : x);
        u64 v4 = (u64)(v2 * (u64)-7ll);
        u64 v5 = (u64)(v4 * (u64)365ll);
        u64 v6 = (u64)(v4 - x);
        u64 v7 = (u64)((int64_t)v5 / (int64_t)100ll);
        u64 v8 = (u64)(v7 * (u64)100ll);
        u64 v9 = (u64)(v5 - v8);
        u64 v10 = (u64)((int64_t)v9 / (int64_t)-34359738368ll);
        u64 v11 = (u64)(v10 * (u64)-34359738368ll);
        u64 v12 = (u64)(v9 - v11);
        u64 v13 = (u64)(v10 >> 1);
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
        z = z * 1000003 ^ (u64)v12;
        z = z * 1000003 ^ (u64)v13;
    }
    return (int64_t)z;
}
int64_t dc_3(const void *, void *, intptr_t);
static int64_t ref_dc_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)200000ull);
        u64 v1 = (u64)((int64_t)v0 >= 2 ? v0 : v0);
        u64 v2 = (u64)((int64_t)v0 / (int64_t)400ll);
        u64 v3 = (u64)(v2 * (u64)400ll);
        u64 v4 = (u64)(v0 - v3);
        u64 v5 = (u64)((int64_t)v3 / (int64_t)1460ll);
        u64 v6 = (u64)(v5 * (u64)1000003ll);
        u64 v7 = (u64)(v4 + v3);
        u64 v8 = (u64)((int64_t)v7 % (int64_t)7ll);
        u64 v9 = (u64)((int64_t)v8 % (int64_t)4ll);
        u64 v10 = (u64)(v7 / (u64)3ull);
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
    }
    return (int64_t)z;
}
int64_t dc_4(const void *, void *, intptr_t);
static int64_t ref_dc_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483647ull);
        u64 v1 = (u64)(v0 / (u64)36524ull);
        u64 v2 = (u64)(v0 / (u64)33554432ull);
        u64 v3 = (u64)(v2 * (u64)33554432ll);
        u64 v4 = (u64)(v0 - v3);
        u64 v5 = (u64)(v3 * (u64)5ll);
        u64 v6 = (u64)(v3 / (u64)2ull);
        u64 v7 = (u64)(v6 * (u64)2ll);
        u64 v8 = (u64)(v3 - v7);
        u64 v9 = (u64)((int64_t)v6 % (int64_t)60ll);
        z = z * 1000003 ^ (u64)v6;
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
    }
    return (int64_t)z;
}
int64_t dc_5(const void *, void *, intptr_t);
static int64_t ref_dc_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)(x % (u32)100ull);
        u32 v1 = (u32)(v0 + (u32)719468ll);
        u32 v2 = (u32)((int32_t)v1 / (int32_t)4ll);
        u32 v3 = (u32)(v2 * (u32)4ll);
        u32 v4 = (u32)(v1 - v3);
        u32 v5 = (u32)((int32_t)v4 / (int32_t)153ll);
        u32 v6 = (u32)(v5 * (u32)5ll);
        u32 v7 = (u32)(v4 - v6);
        u32 v8 = (u32)((int32_t)v6 >> 17);
        u32 v9 = (u32)(v8 / (u32)5ull);
        u32 v10 = (u32)(v8 * (u32)5ll);
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
    }
    return (int64_t)z;
}
int64_t dc_6(const void *, void *, intptr_t);
static int64_t ref_dc_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483648ull);
        u64 v1 = (u64)(v0 + (u64)-1073741824ll);
        u64 v2 = (u64)(v0 * (u64)-7ll);
        u64 v3 = (u64)((int64_t)v2 % (int64_t)5ll);
        u64 v4 = (u64)(v3 * (u64)365ll);
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
    }
    return (int64_t)z;
}
int64_t dc_7(const void *, void *, intptr_t);
static int64_t ref_dc_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)1884023548851676870ll);
        u64 v1 = (u64)(v0 + (u64)-1ll);
        u64 v2 = (u64)(x / (u64)60ull);
        u64 v3 = (u64)(v2 * (u64)5ll);
        u64 v4 = (u64)(x - v3);
        u64 v5 = (u64)(v2 * (u64)365ll);
        u64 v6 = (u64)((int64_t)v3 % (int64_t)400ll);
        u64 v7 = (u64)(v5 * (u64)5ll);
        u64 v8 = (u64)((int64_t)v5 / (int64_t)7ll);
        u64 v9 = (u64)((int64_t)v6 / (int64_t)3ll);
        u64 v10 = (u64)((int64_t)v9 / (int64_t)67108864ll);
        u64 v11 = (u64)((int64_t)v8 % (int64_t)1460ll);
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
    }
    return (int64_t)z;
}
int64_t dc_8(const void *, void *, intptr_t);
static int64_t ref_dc_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)((int32_t)x % (int32_t)200000ll);
        u32 v1 = (u32)(v0 + (u32)1ll);
        u32 v2 = (u32)((int32_t)v1 < 10 ? v1 : v1);
        u32 v3 = (u32)(v0 - v0);
        u32 v4 = (u32)((int32_t)v1 / (int32_t)146097ll);
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
    }
    return (int64_t)z;
}
int64_t dc_9(const void *, void *, intptr_t);
static int64_t ref_dc_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483647ull);
        u64 v1 = (u64)((int64_t)x / (int64_t)1000ll);
        u64 v2 = (u64)(v1 * (u64)1000ll);
        u64 v3 = (u64)(x - v2);
        u64 v4 = (u64)((int64_t)v3 / (int64_t)-1000ll);
        u64 v5 = (u64)((int64_t)v3 / (int64_t)34359738368ll);
        u64 v6 = (u64)((int64_t)v3 % (int64_t)3ll);
        u64 v7 = (u64)((int64_t)v4 / (int64_t)3ll);
        u64 v8 = (u64)(v7 * (u64)3ll);
        u64 v9 = (u64)(v4 - v8);
        z = z * 1000003 ^ (u64)v6;
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
    }
    return (int64_t)z;
}
int64_t dc_10(const void *, void *, intptr_t);
static int64_t ref_dc_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483647ull);
        u64 v1 = (u64)(v0 + (u64)140628ll);
        u64 v2 = (u64)(x - x);
        u64 v3 = (u64)(v2 / (u64)97ull);
        u64 v4 = (u64)(v2 / (u64)36524ull);
        u64 v5 = (u64)((int64_t)v2 / (int64_t)5ll);
        u64 v6 = (u64)(v5 * (u64)5ll);
        u64 v7 = (u64)(v2 - v6);
        u64 v8 = (u64)((int64_t)v5 % (int64_t)1460ll);
        u64 v9 = (u64)(v8 - v7);
        u64 v10 = (u64)(v9 + v8);
        u64 v11 = (u64)((int64_t)v8 / (int64_t)-3ll);
        u64 v12 = (u64)(v11 * (u64)-3ll);
        u64 v13 = (u64)(v8 - v12);
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
        z = z * 1000003 ^ (u64)v12;
        z = z * 1000003 ^ (u64)v13;
    }
    return (int64_t)z;
}
int64_t dc_11(const void *, void *, intptr_t);
static int64_t ref_dc_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483647ull);
        u64 v1 = (u64)(v0 + (u64)-1073741824ll);
        u64 v2 = (u64)((int64_t)v1 / (int64_t)7ll);
        u64 v3 = (u64)(v2 * (u64)7ll);
        u64 v4 = (u64)(v1 - v3);
        u64 v5 = (u64)(v3 - v3);
        u64 v6 = (u64)(v3 / (u64)1220063ull);
        u64 v7 = (u64)((int64_t)v6 % (int64_t)-365ll);
        u64 v8 = (u64)((int64_t)v5 / (int64_t)-2ll);
        u64 v9 = (u64)(v8 * (u64)-2ll);
        u64 v10 = (u64)(v5 - v9);
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
    }
    return (int64_t)z;
}
int64_t dc_12(const void *, void *, intptr_t);
static int64_t ref_dc_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)(x % (u32)2147483647ull);
        u32 v1 = (u32)(v0 + (u32)452152ll);
        u32 v2 = (u32)((int32_t)v0 % (int32_t)100ll);
        u32 v3 = (u32)((int32_t)v1 % (int32_t)1073741824ll);
        u32 v4 = (u32)((int32_t)v2 / (int32_t)60ll);
        u32 v5 = (u32)(v3 / (u32)4ull);
        u32 v6 = (u32)(v5 * (u32)4ll);
        u32 v7 = (u32)(v3 - v6);
        u32 v8 = (u32)((int32_t)v5 / (int32_t)2ll);
        u32 v9 = (u32)(v8 * (u32)2ll);
        u32 v10 = (u32)(v5 - v9);
        u32 v11 = (u32)((int32_t)v10 % (int32_t)5ll);
        u32 v12 = (u32)((int32_t)v9 / (int32_t)1460ll);
        u32 v13 = (u32)(v12 * (u32)1460ll);
        u32 v14 = (u32)(v9 - v13);
        u32 v15 = (u32)(v13 % (u32)146097ull);
        z = z * 1000003 ^ (u64)v12;
        z = z * 1000003 ^ (u64)v13;
        z = z * 1000003 ^ (u64)v14;
        z = z * 1000003 ^ (u64)v15;
    }
    return (int64_t)z;
}
int64_t dc_13(const void *, void *, intptr_t);
static int64_t ref_dc_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)100ull);
        u64 v1 = (u64)(x - v0);
        u64 v2 = (u64)(v1 - x);
        u64 v3 = (u64)((int64_t)v2 % (int64_t)3ll);
        u64 v4 = (u64)((int64_t)v3 % (int64_t)3ll);
        u64 v5 = (u64)(v2 / (u64)10ull);
        u64 v6 = (u64)(v5 * (u64)10ll);
        u64 v7 = (u64)(v2 - v6);
        u64 v8 = (u64)((int64_t)v7 / (int64_t)10ll);
        u64 v9 = (u64)(v8 * (u64)5ll);
        u64 v10 = (u64)(v7 - v9);
        u64 v11 = (u64)((int64_t)v9 < 2 ? v9 : v6);
        u64 v12 = (u64)((int64_t)v10 / (int64_t)4503599627370496ll);
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
        z = z * 1000003 ^ (u64)v12;
    }
    return (int64_t)z;
}
int64_t dc_14(const void *, void *, intptr_t);
static int64_t ref_dc_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x >> 56);
        u64 v1 = (u64)(v0 + (u64)719468ll);
        u64 v2 = (u64)((int64_t)v1 / (int64_t)100ll);
        u64 v3 = (u64)(v2 * (u64)100ll);
        u64 v4 = (u64)(v1 - v3);
        u64 v5 = (u64)((int64_t)v4 >> 53);
        u64 v6 = (u64)((int64_t)v3 % (int64_t)146097ll);
        u64 v7 = (u64)((int64_t)v4 / (int64_t)36524ll);
        u64 v8 = (u64)((int64_t)v7 / (int64_t)153ll);
        u64 v9 = (u64)(v8 * (u64)153ll);
        u64 v10 = (u64)(v7 - v9);
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
    }
    return (int64_t)z;
}
int64_t dc_15(const void *, void *, intptr_t);
static int64_t ref_dc_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)200000ull);
        u64 v1 = (u64)(v0 + (u64)888180ll);
        u64 v2 = (u64)((int64_t)v1 / (int64_t)153ll);
        u64 v3 = (u64)(v1 - x);
        u64 v4 = (u64)((int64_t)v3 <= 0 ? v3 : v2);
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
    }
    return (int64_t)z;
}
int64_t dc_16(const void *, void *, intptr_t);
static int64_t ref_dc_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)100ull);
        u64 v1 = (u64)(v0 - v0);
        u64 v2 = (u64)((int64_t)x / (int64_t)5ll);
        u64 v3 = (u64)(v2 * (u64)5ll);
        u64 v4 = (u64)(x - v3);
        u64 v5 = (u64)((int64_t)v3 / (int64_t)146097ll);
        u64 v6 = (u64)((int64_t)v4 / (int64_t)97ll);
        u64 v7 = (u64)((int64_t)v6 / (int64_t)933902986176ll);
        u64 v8 = (u64)(v7 - v4);
        u64 v9 = (u64)((int64_t)v8 % (int64_t)1024ll);
        u64 v10 = (u64)((int64_t)v9 / (int64_t)4ll);
        u64 v11 = (u64)(v10 * (u64)4ll);
        u64 v12 = (u64)(v9 - v11);
        u64 v13 = (u64)(v12 % (u64)5ull);
        u64 v14 = (u64)(v12 / (u64)6703275617ull);
        u64 v15 = (u64)((int64_t)v13 >= 0 ? v13 : v4);
        u64 v16 = (u64)((int64_t)v14 / (int64_t)761ll);
        z = z * 1000003 ^ (u64)v13;
        z = z * 1000003 ^ (u64)v14;
        z = z * 1000003 ^ (u64)v15;
        z = z * 1000003 ^ (u64)v16;
    }
    return (int64_t)z;
}
int64_t dc_17(const void *, void *, intptr_t);
static int64_t ref_dc_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)200000ull);
        u64 v1 = (u64)((int64_t)x / (int64_t)1000ll);
        u64 v2 = (u64)((int64_t)v1 / (int64_t)3ll);
        u64 v3 = (u64)(v0 >> 32);
        u64 v4 = (u64)(v3 - v2);
        u64 v5 = (u64)((int64_t)v3 % (int64_t)1000ll);
        u64 v6 = (u64)(v4 + v3);
        u64 v7 = (u64)((int64_t)v5 / (int64_t)97ll);
        u64 v8 = (u64)(v7 * (u64)5ll);
        u64 v9 = (u64)(v5 - v8);
        u64 v10 = (u64)((int64_t)v9 / (int64_t)5ll);
        u64 v11 = (u64)(v10 * (u64)5ll);
        u64 v12 = (u64)(v9 - v11);
        u64 v13 = (u64)((int64_t)v10 / (int64_t)-153ll);
        u64 v14 = (u64)(v13 * (u64)-153ll);
        u64 v15 = (u64)(v10 - v14);
        u64 v16 = (u64)((int64_t)v14 % (int64_t)-153ll);
        u64 v17 = (u64)((int64_t)v15 % (int64_t)60ll);
        u64 v18 = (u64)(v17 / (u64)10ull);
        z = z * 1000003 ^ (u64)v15;
        z = z * 1000003 ^ (u64)v16;
        z = z * 1000003 ^ (u64)v17;
        z = z * 1000003 ^ (u64)v18;
    }
    return (int64_t)z;
}
int64_t dc_18(const void *, void *, intptr_t);
static int64_t ref_dc_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)100ll);
        u64 v1 = (u64)(v0 + (u64)1ll);
        u64 v2 = (u64)(v1 % (u64)4ull);
        u64 v3 = (u64)(v0 - v0);
        u64 v4 = (u64)(v2 + v1);
        u64 v5 = (u64)((int64_t)v4 / (int64_t)4ll);
        u64 v6 = (u64)((int64_t)v5 / (int64_t)100ll);
        u64 v7 = (u64)(v6 * (u64)100ll);
        u64 v8 = (u64)(v5 - v7);
        u64 v9 = (u64)((int64_t)v7 / (int64_t)7ll);
        u64 v10 = (u64)(v7 / (u64)3ull);
        u64 v11 = (u64)(v10 * (u64)3ll);
        u64 v12 = (u64)(v7 - v11);
        u64 v13 = (u64)((int64_t)v11 / (int64_t)524288ll);
        u64 v14 = (u64)(v13 * (u64)524288ll);
        u64 v15 = (u64)(v11 - v14);
        u64 v16 = (u64)((int64_t)v13 / (int64_t)97ll);
        u64 v17 = (u64)(v16 + v6);
        u64 v18 = (u64)((int64_t)v16 / (int64_t)36524ll);
        u64 v19 = (u64)(v18 * (u64)5ll);
        u64 v20 = (u64)(v16 - v19);
        u64 v21 = (u64)((int64_t)v18 >= 10 ? v18 : v2);
        z = z * 1000003 ^ (u64)v18;
        z = z * 1000003 ^ (u64)v19;
        z = z * 1000003 ^ (u64)v20;
        z = z * 1000003 ^ (u64)v21;
    }
    return (int64_t)z;
}
int64_t dc_19(const void *, void *, intptr_t);
static int64_t ref_dc_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)2899413462513216179ll);
        u64 v1 = (u64)((int64_t)x % (int64_t)-36524ll);
        u64 v2 = (u64)((int64_t)v0 % (int64_t)146097ll);
        u64 v3 = (u64)((int64_t)v2 / (int64_t)97ll);
        u64 v4 = (u64)((int64_t)v3 / (int64_t)4ll);
        u64 v5 = (u64)(v4 + v4);
        u64 v6 = (u64)((int64_t)v4 / (int64_t)-60ll);
        u64 v7 = (u64)(v5 * (u64)5ll);
        u64 v8 = (u64)((int64_t)v5 % (int64_t)10ll);
        u64 v9 = (u64)((int64_t)v6 / (int64_t)36524ll);
        u64 v10 = (u64)((int64_t)v9 / (int64_t)-4ll);
        u64 v11 = (u64)((int64_t)v9 >> 37);
        u64 v12 = (u64)((int64_t)v10 % (int64_t)97ll);
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
        z = z * 1000003 ^ (u64)v12;
    }
    return (int64_t)z;
}
int64_t dc_20(const void *, void *, intptr_t);
static int64_t ref_dc_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483648ull);
        u64 v1 = (u64)(v0 + v0);
        u64 v2 = (u64)((int64_t)x / (int64_t)146097ll);
        u64 v3 = (u64)(v2 * (u64)146097ll);
        u64 v4 = (u64)(x - v3);
        u64 v5 = (u64)((int64_t)v3 / (int64_t)100ll);
        u64 v6 = (u64)(v5 * (u64)100ll);
        u64 v7 = (u64)(v3 - v6);
        u64 v8 = (u64)(v6 + v7);
        u64 v9 = (u64)(v8 / (u64)4ull);
        u64 v10 = (u64)(v9 * (u64)5ll);
        u64 v11 = (u64)(v8 - v10);
        u64 v12 = (u64)((int64_t)v11 % (int64_t)-100ll);
        u64 v13 = (u64)((int64_t)v11 % (int64_t)146097ll);
        u64 v14 = (u64)((int64_t)v11 <= 10 ? v11 : v1);
        u64 v15 = (u64)((int64_t)v13 / (int64_t)2ll);
        u64 v16 = (u64)(v15 * (u64)2ll);
        u64 v17 = (u64)(v13 - v16);
        u64 v18 = (u64)((int64_t)v16 / (int64_t)365ll);
        u64 v19 = (u64)((int64_t)v16 / (int64_t)10ll);
        u64 v20 = (u64)(v18 % (u64)60ull);
        z = z * 1000003 ^ (u64)v17;
        z = z * 1000003 ^ (u64)v18;
        z = z * 1000003 ^ (u64)v19;
        z = z * 1000003 ^ (u64)v20;
    }
    return (int64_t)z;
}
int64_t dc_21(const void *, void *, intptr_t);
static int64_t ref_dc_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)2147483648ll);
        u64 v1 = (u64)(v0 + (u64)719468ll);
        u64 v2 = (u64)((int64_t)v0 / (int64_t)146097ll);
        u64 v3 = (u64)((int64_t)v0 / (int64_t)-131072ll);
        u64 v4 = (u64)(v3 * (u64)-131072ll);
        u64 v5 = (u64)(v0 - v4);
        u64 v6 = (u64)(v3 / (u64)81943862965ull);
        u64 v7 = (u64)(v6 * (u64)5ll);
        u64 v8 = (u64)(v3 - v7);
        u64 v9 = (u64)((int64_t)v7 / (int64_t)1000ll);
        u64 v10 = (u64)((int64_t)v7 / (int64_t)400ll);
        u64 v11 = (u64)(v9 * (u64)153ll);
        u64 v12 = (u64)(v11 + v1);
        u64 v13 = (u64)(v11 - v7);
        u64 v14 = (u64)(v12 * (u64)2ll);
        u64 v15 = (u64)(v12 + v9);
        u64 v16 = (u64)(v15 + v7);
        u64 v17 = (u64)((int64_t)v15 / (int64_t)1000ll);
        z = z * 1000003 ^ (u64)v14;
        z = z * 1000003 ^ (u64)v15;
        z = z * 1000003 ^ (u64)v16;
        z = z * 1000003 ^ (u64)v17;
    }
    return (int64_t)z;
}
int64_t dc_22(const void *, void *, intptr_t);
static int64_t ref_dc_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x >> 13);
        u64 v1 = (u64)(v0 + (u64)719468ll);
        u64 v2 = (u64)(x - v1);
        u64 v3 = (u64)(v0 * (u64)-7ll);
        u64 v4 = (u64)((int64_t)v3 <= 2 ? v3 : v1);
        u64 v5 = (u64)((int64_t)v3 % (int64_t)400ll);
        u64 v6 = (u64)((int64_t)v5 / (int64_t)-4ll);
        u64 v7 = (u64)(v5 / (u64)3ull);
        u64 v8 = (u64)(v6 - v4);
        u64 v9 = (u64)(v6 / (u64)2ull);
        u64 v10 = (u64)(v9 * (u64)5ll);
        u64 v11 = (u64)(v6 - v10);
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
    }
    return (int64_t)z;
}
int64_t dc_23(const void *, void *, intptr_t);
static int64_t ref_dc_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)221281243527033080ull);
        u64 v1 = (u64)(v0 + (u64)-1ll);
        u64 v2 = (u64)(v0 + x);
        u64 v3 = (u64)(v1 + v2);
        u64 v4 = (u64)(v2 * (u64)2ll);
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
    }
    return (int64_t)z;
}
int64_t dc_24(const void *, void *, intptr_t);
static int64_t ref_dc_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483647ull);
        u64 v1 = (u64)((int64_t)x / (int64_t)7ll);
        u64 v2 = (u64)(v1 * (u64)7ll);
        u64 v3 = (u64)(x - v2);
        u64 v4 = (u64)((int64_t)v1 % (int64_t)3987191ll);
        u64 v5 = (u64)((int64_t)v2 >= -1 ? v2 : x);
        u64 v6 = (u64)(v4 * (u64)2ll);
        u64 v7 = (u64)((int64_t)v4 / (int64_t)3ll);
        u64 v8 = (u64)(v7 * (u64)3ll);
        u64 v9 = (u64)(v4 - v8);
        z = z * 1000003 ^ (u64)v6;
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
    }
    return (int64_t)z;
}
int64_t dc_25(const void *, void *, intptr_t);
static int64_t ref_dc_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483648ull);
        u64 v1 = (u64)(v0 + (u64)-1073741824ll);
        u64 v2 = (u64)((int64_t)v0 / (int64_t)36524ll);
        u64 v3 = (u64)(v2 * (u64)36524ll);
        u64 v4 = (u64)(v0 - v3);
        u64 v5 = (u64)((int64_t)v3 / (int64_t)60ll);
        u64 v6 = (u64)(v5 * (u64)5ll);
        u64 v7 = (u64)(v3 - v6);
        u64 v8 = (u64)(v5 + v1);
        u64 v9 = (u64)((int64_t)v6 / (int64_t)365ll);
        u64 v10 = (u64)((int64_t)v8 / (int64_t)100ll);
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
    }
    return (int64_t)z;
}
int64_t dc_26(const void *, void *, intptr_t);
static int64_t ref_dc_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)2147483648ll);
        u64 v1 = (u64)(v0 + (u64)-40000ll);
        u64 v2 = (u64)((int64_t)x >> 22);
        u64 v3 = (u64)(v1 + v0);
        u64 v4 = (u64)((int64_t)v1 / (int64_t)55469374527942ll);
        u64 v5 = (u64)(v4 * (u64)55469374527942ll);
        u64 v6 = (u64)(v1 - v5);
        u64 v7 = (u64)(v5 + v4);
        u64 v8 = (u64)(v5 * (u64)153ll);
        u64 v9 = (u64)((int64_t)v8 % (int64_t)400ll);
        u64 v10 = (u64)((int64_t)v8 / (int64_t)1460ll);
        u64 v11 = (u64)((int64_t)v8 / (int64_t)146097ll);
        u64 v12 = (u64)(v10 - v0);
        u64 v13 = (u64)(v11 * (u64)153ll);
        u64 v14 = (u64)((int64_t)v12 >> 24);
        u64 v15 = (u64)((int64_t)v14 % (int64_t)5ll);
        z = z * 1000003 ^ (u64)v12;
        z = z * 1000003 ^ (u64)v13;
        z = z * 1000003 ^ (u64)v14;
        z = z * 1000003 ^ (u64)v15;
    }
    return (int64_t)z;
}
int64_t dc_27(const void *, void *, intptr_t);
static int64_t ref_dc_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)(x % (u32)200000ull);
        u32 v1 = (u32)(v0 + (u32)-40000ll);
        u32 v2 = (u32)((int32_t)x / (int32_t)4096ll);
        u32 v3 = (u32)(v2 * (u32)4096ll);
        u32 v4 = (u32)(x - v3);
        u32 v5 = (u32)((int32_t)v2 >> 2);
        u32 v6 = (u32)((int32_t)v4 % (int32_t)60ll);
        u32 v7 = (u32)(v4 / (u32)100ull);
        u32 v8 = (u32)(v7 + v6);
        u32 v9 = (u32)((int32_t)v6 % (int32_t)5ll);
        u32 v10 = (u32)((int32_t)v9 / (int32_t)32ll);
        u32 v11 = (u32)(v9 + v4);
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
    }
    return (int64_t)z;
}
int64_t dc_28(const void *, void *, intptr_t);
static int64_t ref_dc_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)((int32_t)x >> 17);
        u32 v1 = (u32)(v0 + (u32)719468ll);
        u32 v2 = (u32)(v0 / (u32)1000ull);
        u32 v3 = (u32)((int32_t)v0 / (int32_t)39421ll);
        u32 v4 = (u32)(v3 * (u32)39421ll);
        u32 v5 = (u32)(v0 - v4);
        u32 v6 = (u32)((int32_t)v4 / (int32_t)1460ll);
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
        z = z * 1000003 ^ (u64)v5;
        z = z * 1000003 ^ (u64)v6;
    }
    return (int64_t)z;
}
int64_t dc_29(const void *, void *, intptr_t);
static int64_t ref_dc_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x + (u64)719468ll);
        u64 v1 = (u64)((int64_t)v0 / (int64_t)400ll);
        u64 v2 = (u64)((int64_t)v0 / (int64_t)17179869184ll);
        u64 v3 = (u64)(v1 + v2);
        u64 v4 = (u64)((int64_t)v3 / (int64_t)2ll);
        u64 v5 = (u64)(v4 * (u64)2ll);
        u64 v6 = (u64)(v3 - v5);
        u64 v7 = (u64)(v5 - v4);
        u64 v8 = (u64)((int64_t)v5 / (int64_t)400ll);
        u64 v9 = (u64)(v7 * (u64)1000003ll);
        u64 v10 = (u64)((int64_t)v7 / (int64_t)4ll);
        u64 v11 = (u64)(v10 * (u64)5ll);
        u64 v12 = (u64)(v7 - v11);
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
        z = z * 1000003 ^ (u64)v12;
    }
    return (int64_t)z;
}
int64_t dc_30(const void *, void *, intptr_t);
static int64_t ref_dc_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483648ull);
        u64 v1 = (u64)(x % (u64)1460ull);
        u64 v2 = (u64)(x % (u64)400ull);
        u64 v3 = (u64)(v2 * (u64)2ll);
        z = z * 1000003 ^ (u64)v0;
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
    }
    return (int64_t)z;
}
int64_t dc_31(const void *, void *, intptr_t);
static int64_t ref_dc_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483647ull);
        u64 v1 = (u64)(v0 + (u64)719468ll);
        u64 v2 = (u64)((int64_t)v1 <= 2 ? v1 : v1);
        u64 v3 = (u64)((int64_t)v2 / (int64_t)2048ll);
        u64 v4 = (u64)((int64_t)v2 / (int64_t)1000ll);
        u64 v5 = (u64)(v4 * (u64)1000ll);
        u64 v6 = (u64)(v2 - v5);
        u64 v7 = (u64)((int64_t)v6 % (int64_t)4ll);
        u64 v8 = (u64)((int64_t)v6 / (int64_t)10ll);
        z = z * 1000003 ^ (u64)v5;
        z = z * 1000003 ^ (u64)v6;
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
    }
    return (int64_t)z;
}
int64_t dc_32(const void *, void *, intptr_t);
static int64_t ref_dc_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)(x % (u32)100ull);
        u32 v1 = (u32)((int32_t)v0 / (int32_t)146097ll);
        u32 v2 = (u32)((int32_t)x >> 26);
        u32 v3 = (u32)(v0 + v0);
        z = z * 1000003 ^ (u64)v0;
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
    }
    return (int64_t)z;
}
int64_t dc_33(const void *, void *, intptr_t);
static int64_t ref_dc_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)2147483647ll);
        u64 v1 = (u64)((int64_t)x % (int64_t)153ll);
        u64 v2 = (u64)((int64_t)v1 / (int64_t)100ll);
        u64 v3 = (u64)(v0 / (u64)4ull);
        u64 v4 = (u64)((int64_t)v3 / (int64_t)100ll);
        u64 v5 = (u64)(v4 * (u64)100ll);
        u64 v6 = (u64)(v3 - v5);
        u64 v7 = (u64)((int64_t)v6 / (int64_t)8388608ll);
        u64 v8 = (u64)(v7 * (u64)8388608ll);
        u64 v9 = (u64)(v6 - v8);
        u64 v10 = (u64)(v7 / (u64)2ull);
        u64 v11 = (u64)((int64_t)v8 >> 43);
        u64 v12 = (u64)((int64_t)v9 % (int64_t)288230376151711744ll);
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
        z = z * 1000003 ^ (u64)v12;
    }
    return (int64_t)z;
}
int64_t dc_34(const void *, void *, intptr_t);
static int64_t ref_dc_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)2147483647ll);
        u64 v1 = (u64)((int64_t)v0 / (int64_t)-5ll);
        u64 v2 = (u64)(v1 * (u64)5ll);
        u64 v3 = (u64)(v0 - v2);
        u64 v4 = (u64)(v2 * (u64)1000003ll);
        u64 v5 = (u64)(v3 / (u64)365ull);
        u64 v6 = (u64)(v5 * (u64)5ll);
        u64 v7 = (u64)(v3 - v6);
        z = z * 1000003 ^ (u64)v4;
        z = z * 1000003 ^ (u64)v5;
        z = z * 1000003 ^ (u64)v6;
        z = z * 1000003 ^ (u64)v7;
    }
    return (int64_t)z;
}
int64_t dc_35(const void *, void *, intptr_t);
static int64_t ref_dc_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x >> 62);
        u64 v1 = (u64)(x + x);
        u64 v2 = (u64)(x + v0);
        u64 v3 = (u64)((int64_t)v1 / (int64_t)36524ll);
        u64 v4 = (u64)(v3 * (u64)5ll);
        u64 v5 = (u64)(v1 - v4);
        u64 v6 = (u64)((int64_t)v3 / (int64_t)365ll);
        u64 v7 = (u64)((int64_t)v6 / (int64_t)153ll);
        u64 v8 = (u64)(v7 * (u64)153ll);
        u64 v9 = (u64)(v6 - v8);
        u64 v10 = (u64)(v9 * (u64)-1ll);
        u64 v11 = (u64)((int64_t)v9 / (int64_t)-400ll);
        u64 v12 = (u64)((int64_t)v9 >> 19);
        u64 v13 = (u64)((int64_t)v11 >= 2 ? v11 : v12);
        u64 v14 = (u64)((int64_t)v11 / (int64_t)7ll);
        u64 v15 = (u64)((int64_t)v12 >> 47);
        u64 v16 = (u64)((int64_t)v14 < 2 ? v14 : v3);
        z = z * 1000003 ^ (u64)v13;
        z = z * 1000003 ^ (u64)v14;
        z = z * 1000003 ^ (u64)v15;
        z = z * 1000003 ^ (u64)v16;
    }
    return (int64_t)z;
}
int64_t dc_36(const void *, void *, intptr_t);
static int64_t ref_dc_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x >> 29);
        u64 v1 = (u64)(x * (u64)2ll);
        u64 v2 = (u64)((int64_t)v1 / (int64_t)146097ll);
        u64 v3 = (u64)((int64_t)v0 >> 35);
        u64 v4 = (u64)((int64_t)v2 / (int64_t)-2ll);
        u64 v5 = (u64)((int64_t)v3 / (int64_t)2ll);
        u64 v6 = (u64)(v5 * (u64)5ll);
        u64 v7 = (u64)(v3 - v6);
        u64 v8 = (u64)((int64_t)v6 % (int64_t)400ll);
        u64 v9 = (u64)((int64_t)v8 / (int64_t)365ll);
        u64 v10 = (u64)(v9 * (u64)365ll);
        u64 v11 = (u64)(v8 - v10);
        u64 v12 = (u64)(v10 / (u64)365ull);
        u64 v13 = (u64)(v12 * (u64)365ll);
        u64 v14 = (u64)(v10 - v13);
        z = z * 1000003 ^ (u64)v11;
        z = z * 1000003 ^ (u64)v12;
        z = z * 1000003 ^ (u64)v13;
        z = z * 1000003 ^ (u64)v14;
    }
    return (int64_t)z;
}
int64_t dc_37(const void *, void *, intptr_t);
static int64_t ref_dc_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)100ll);
        u64 v1 = (u64)(v0 + (u64)-1073741824ll);
        u64 v2 = (u64)((int64_t)v0 < -1 ? v0 : v1);
        u64 v3 = (u64)((int64_t)v0 % (int64_t)2ll);
        u64 v4 = (u64)(v2 / (u64)3ull);
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
    }
    return (int64_t)z;
}
int64_t dc_38(const void *, void *, intptr_t);
static int64_t ref_dc_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)5840104058314017525ull);
        u64 v1 = (u64)(v0 + (u64)-40000ll);
        u64 v2 = (u64)(v0 / (u64)60ull);
        u64 v3 = (u64)(v2 * (u64)365ll);
        u64 v4 = (u64)(v2 + v1);
        u64 v5 = (u64)(v4 % (u64)4ull);
        u64 v6 = (u64)(v5 / (u64)100ull);
        u64 v7 = (u64)(v4 >> 27);
        u64 v8 = (u64)((int64_t)v5 >> 57);
        u64 v9 = (u64)((int64_t)v7 / (int64_t)1460ll);
        u64 v10 = (u64)((int64_t)v8 / (int64_t)365ll);
        u64 v11 = (u64)((int64_t)v8 / (int64_t)3ll);
        u64 v12 = (u64)(v11 * (u64)3ll);
        u64 v13 = (u64)(v8 - v12);
        u64 v14 = (u64)(v11 / (u64)16ull);
        u64 v15 = (u64)((int64_t)v12 / (int64_t)-1000ll);
        z = z * 1000003 ^ (u64)v12;
        z = z * 1000003 ^ (u64)v13;
        z = z * 1000003 ^ (u64)v14;
        z = z * 1000003 ^ (u64)v15;
    }
    return (int64_t)z;
}
int64_t dc_39(const void *, void *, intptr_t);
static int64_t ref_dc_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)4859916424823235570ull);
        u64 v1 = (u64)(v0 + (u64)719468ll);
        u64 v2 = (u64)((int64_t)x % (int64_t)562949953421312ll);
        u64 v3 = (u64)(v1 >> 12);
        u64 v4 = (u64)(v3 * (u64)5ll);
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
    }
    return (int64_t)z;
}
int64_t dc_40(const void *, void *, intptr_t);
static int64_t ref_dc_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)((int32_t)x >> 2);
        u32 v1 = (u32)(v0 + (u32)1ll);
        u32 v2 = (u32)((int32_t)v1 % (int32_t)97ll);
        u32 v3 = (u32)(v2 * (u32)153ll);
        u32 v4 = (u32)((int32_t)v2 / (int32_t)5ll);
        u32 v5 = (u32)((int32_t)v2 / (int32_t)365ll);
        u32 v6 = (u32)(v5 * (u32)365ll);
        u32 v7 = (u32)(v2 - v6);
        u32 v8 = (u32)(v7 - v5);
        u32 v9 = (u32)((int32_t)v8 / (int32_t)1460ll);
        u32 v10 = (u32)((int32_t)v9 / (int32_t)1000ll);
        u32 v11 = (u32)(v10 * (u32)1000ll);
        u32 v12 = (u32)(v9 - v11);
        u32 v13 = (u32)(v12 * (u32)365ll);
        u32 v14 = (u32)((int32_t)v12 / (int32_t)-1000ll);
        u32 v15 = (u32)(v14 * (u32)-1000ll);
        u32 v16 = (u32)(v12 - v15);
        u32 v17 = (u32)((int32_t)v15 / (int32_t)60ll);
        u32 v18 = (u32)(v17 * (u32)60ll);
        u32 v19 = (u32)(v15 - v18);
        u32 v20 = (u32)(v19 - v0);
        u32 v21 = (u32)(v20 / (u32)10ull);
        z = z * 1000003 ^ (u64)v18;
        z = z * 1000003 ^ (u64)v19;
        z = z * 1000003 ^ (u64)v20;
        z = z * 1000003 ^ (u64)v21;
    }
    return (int64_t)z;
}
int64_t dc_41(const void *, void *, intptr_t);
static int64_t ref_dc_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)7200254985529116554ull);
        u64 v1 = (u64)((int64_t)v0 / (int64_t)146097ll);
        u64 v2 = (u64)(v1 * (u64)146097ll);
        u64 v3 = (u64)(v0 - v2);
        u64 v4 = (u64)((int64_t)v3 / (int64_t)36524ll);
        u64 v5 = (u64)((int64_t)v3 % (int64_t)10ll);
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
        z = z * 1000003 ^ (u64)v5;
    }
    return (int64_t)z;
}
int64_t dc_42(const void *, void *, intptr_t);
static int64_t ref_dc_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u32 x = LD(u32, a, i);
        u32 v0 = (u32)(x % (u32)2147483647ull);
        u32 v1 = (u32)(v0 + (u32)-1073741824ll);
        u32 v2 = (u32)(v0 % (u32)97ull);
        u32 v3 = (u32)(v0 / (u32)60ull);
        u32 v4 = (u32)((int32_t)v2 / (int32_t)153ll);
        u32 v5 = (u32)(v4 * (u32)153ll);
        u32 v6 = (u32)(v2 - v5);
        u32 v7 = (u32)(v6 % (u32)365ull);
        u32 v8 = (u32)((int32_t)v5 >= 2 ? v5 : v6);
        u32 v9 = (u32)((int32_t)v8 % (int32_t)36524ll);
        u32 v10 = (u32)((int32_t)v7 < 2 ? v7 : v1);
        u32 v11 = (u32)((int32_t)v9 / (int32_t)4ll);
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
        z = z * 1000003 ^ (u64)v10;
        z = z * 1000003 ^ (u64)v11;
    }
    return (int64_t)z;
}
int64_t dc_43(const void *, void *, intptr_t);
static int64_t ref_dc_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)408116869123630051ull);
        u64 v1 = (u64)(x % (u64)100ull);
        u64 v2 = (u64)((int64_t)x / (int64_t)153ll);
        u64 v3 = (u64)((int64_t)v0 / (int64_t)-100ll);
        u64 v4 = (u64)((int64_t)v2 % (int64_t)5ll);
        u64 v5 = (u64)(v4 % (u64)36524ull);
        u64 v6 = (u64)((int64_t)v5 / (int64_t)100ll);
        u64 v7 = (u64)(v6 * (u64)100ll);
        u64 v8 = (u64)(v5 - v7);
        u64 v9 = (u64)((int64_t)v7 / (int64_t)36524ll);
        u64 v10 = (u64)(v7 - v4);
        u64 v11 = (u64)((int64_t)v8 / (int64_t)-60ll);
        u64 v12 = (u64)(v11 * (u64)-60ll);
        u64 v13 = (u64)(v8 - v12);
        u64 v14 = (u64)((int64_t)v13 / (int64_t)400ll);
        u64 v15 = (u64)(v14 * (u64)400ll);
        u64 v16 = (u64)(v13 - v15);
        u64 v17 = (u64)(v14 - v3);
        u64 v18 = (u64)((int64_t)v17 / (int64_t)97ll);
        u64 v19 = (u64)(v18 * (u64)97ll);
        u64 v20 = (u64)(v17 - v19);
        z = z * 1000003 ^ (u64)v17;
        z = z * 1000003 ^ (u64)v18;
        z = z * 1000003 ^ (u64)v19;
        z = z * 1000003 ^ (u64)v20;
    }
    return (int64_t)z;
}
int64_t dc_44(const void *, void *, intptr_t);
static int64_t ref_dc_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)((int64_t)x % (int64_t)200000ll);
        u64 v1 = (u64)(v0 + (u64)1ll);
        u64 v2 = (u64)((int64_t)v1 / (int64_t)97ll);
        u64 v3 = (u64)(v0 / (u64)2ull);
        u64 v4 = (u64)((int64_t)v3 >= 0 ? v3 : v0);
        u64 v5 = (u64)(v4 + x);
        u64 v6 = (u64)(v4 * (u64)-7ll);
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
        z = z * 1000003 ^ (u64)v5;
        z = z * 1000003 ^ (u64)v6;
    }
    return (int64_t)z;
}
int64_t dc_45(const void *, void *, intptr_t);
static int64_t ref_dc_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483648ull);
        u64 v1 = (u64)((int64_t)v0 / (int64_t)4294967296ll);
        u64 v2 = (u64)(v1 * (u64)4294967296ll);
        u64 v3 = (u64)(v0 - v2);
        u64 v4 = (u64)((int64_t)v3 / (int64_t)10ll);
        u64 v5 = (u64)(v4 * (u64)10ll);
        u64 v6 = (u64)(v3 - v5);
        u64 v7 = (u64)((int64_t)v5 / (int64_t)7ll);
        u64 v8 = (u64)(v7 * (u64)7ll);
        u64 v9 = (u64)(v5 - v8);
        z = z * 1000003 ^ (u64)v6;
        z = z * 1000003 ^ (u64)v7;
        z = z * 1000003 ^ (u64)v8;
        z = z * 1000003 ^ (u64)v9;
    }
    return (int64_t)z;
}
int64_t dc_46(const void *, void *, intptr_t);
static int64_t ref_dc_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)100ull);
        u64 v1 = (u64)(v0 + (u64)-1ll);
        u64 v2 = (u64)(x + x);
        u64 v3 = (u64)((int64_t)v2 / (int64_t)-60ll);
        u64 v4 = (u64)(v3 / (u64)7ull);
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
        z = z * 1000003 ^ (u64)v4;
    }
    return (int64_t)z;
}
int64_t dc_47(const void *, void *, intptr_t);
static int64_t ref_dc_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 z = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = LD(u64, a, i);
        u64 v0 = (u64)(x % (u64)2147483648ull);
        u64 v1 = (u64)((int64_t)x <= 2 ? x : v0);
        u64 v2 = (u64)(x - v0);
        u64 v3 = (u64)(v1 / (u64)10ull);
        z = z * 1000003 ^ (u64)v0;
        z = z * 1000003 ^ (u64)v1;
        z = z * 1000003 ^ (u64)v2;
        z = z * 1000003 ^ (u64)v3;
    }
    return (int64_t)z;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"dc_0", dc_0, ref_dc_0},
    {"dc_1", dc_1, ref_dc_1},
    {"dc_2", dc_2, ref_dc_2},
    {"dc_3", dc_3, ref_dc_3},
    {"dc_4", dc_4, ref_dc_4},
    {"dc_5", dc_5, ref_dc_5},
    {"dc_6", dc_6, ref_dc_6},
    {"dc_7", dc_7, ref_dc_7},
    {"dc_8", dc_8, ref_dc_8},
    {"dc_9", dc_9, ref_dc_9},
    {"dc_10", dc_10, ref_dc_10},
    {"dc_11", dc_11, ref_dc_11},
    {"dc_12", dc_12, ref_dc_12},
    {"dc_13", dc_13, ref_dc_13},
    {"dc_14", dc_14, ref_dc_14},
    {"dc_15", dc_15, ref_dc_15},
    {"dc_16", dc_16, ref_dc_16},
    {"dc_17", dc_17, ref_dc_17},
    {"dc_18", dc_18, ref_dc_18},
    {"dc_19", dc_19, ref_dc_19},
    {"dc_20", dc_20, ref_dc_20},
    {"dc_21", dc_21, ref_dc_21},
    {"dc_22", dc_22, ref_dc_22},
    {"dc_23", dc_23, ref_dc_23},
    {"dc_24", dc_24, ref_dc_24},
    {"dc_25", dc_25, ref_dc_25},
    {"dc_26", dc_26, ref_dc_26},
    {"dc_27", dc_27, ref_dc_27},
    {"dc_28", dc_28, ref_dc_28},
    {"dc_29", dc_29, ref_dc_29},
    {"dc_30", dc_30, ref_dc_30},
    {"dc_31", dc_31, ref_dc_31},
    {"dc_32", dc_32, ref_dc_32},
    {"dc_33", dc_33, ref_dc_33},
    {"dc_34", dc_34, ref_dc_34},
    {"dc_35", dc_35, ref_dc_35},
    {"dc_36", dc_36, ref_dc_36},
    {"dc_37", dc_37, ref_dc_37},
    {"dc_38", dc_38, ref_dc_38},
    {"dc_39", dc_39, ref_dc_39},
    {"dc_40", dc_40, ref_dc_40},
    {"dc_41", dc_41, ref_dc_41},
    {"dc_42", dc_42, ref_dc_42},
    {"dc_43", dc_43, ref_dc_43},
    {"dc_44", dc_44, ref_dc_44},
    {"dc_45", dc_45, ref_dc_45},
    {"dc_46", dc_46, ref_dc_46},
    {"dc_47", dc_47, ref_dc_47},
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
    printf("div_chain: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
