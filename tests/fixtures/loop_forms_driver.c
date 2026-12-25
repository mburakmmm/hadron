/* Reference functions and checks of loop_forms.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
int64_t sw_0(const void *, void *, intptr_t);
static int64_t ref_sw_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint16_t x = (uint16_t)(r % 27 + 97ull);
        u64 v, g;
        switch (x) {
        case 0x6cull: acc = r; continue;
        case 0x72ull: goto b1;
        case 0x79ull: acc = r; continue;
        case 0x73ull: return 3;
        case 0x71ull: v = r; g = 3; break;
        case 0x78ull: acc = r; continue;
        case 0x67ull: v = (u64)0ll; g = (u64)i; break;
        case 0x7aull: return 7;
        case 0x77ull: v = r; g = 3; break;
        case 0x6full: acc = r; continue;
        case 0x64ull: goto b7;
        case 0x63ull: acc = r; continue;
        case 0x74ull: v = r; g = 3; break;
        case 0x6dull: v = (u64)1ll; g = (u64)i; break;
        case 0x62ull: goto b3;
        case 0x75ull: v = (u64)-1ll; g = (u64)i; break;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        b1: v = acc * 96; g = r; goto join;
        b7: v = acc - 39; g = r; goto join;
        b3: v = acc + 18; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t st_1(const void *, void *, intptr_t);
static int64_t ref_st_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 5);
        __int128 z0 = (__int128)(uint32_t)v0 - (uint32_t)((int32_t)(1073741823ll)); int32_t v1 = (int32_t)(uint32_t)(z0 < 0 ? 0 : z0 > UINT32_MAX ? UINT32_MAX : z0);
        __int128 z1 = (__int128)(int32_t)v1 - (int32_t)((int32_t)(1ll)); int32_t v2 = (int32_t)(int32_t)(z1 < INT32_MIN ? INT32_MIN : z1 > INT32_MAX ? INT32_MAX : z1);
        ST(int32_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t sw_2(const void *, void *, intptr_t);
static int64_t ref_sw_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint32_t x = (uint32_t)(r % 5 + 96ull);
        u64 v, g;
        switch (x) {
        case 0x61ull: v = (u64)77ll; g = (u64)i; break;
        case 0x62ull: v = r; g = 3; break;
        case 0x63ull: return 2;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t rg_3(const void *, void *, intptr_t);
static int64_t ref_rg_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 >> 62;
    ST(u64, d, k, 8ull); ST(u64, d, k + 1, 7);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 0; i < n + 0; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 0, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t sw_4(const void *, void *, intptr_t);
static int64_t ref_sw_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint64_t x = (uint64_t)(r % 9 + 9223372036854775806ull);
        u64 v, g;
        switch (x) {
        case 0x7fffffffffffffffull: v = (u64)1ll; g = (u64)i; break;
        case 0x8000000000000004ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x8000000000000000ull: v = (u64)-1ll; g = (u64)i; break;
        case 0x8000000000000002ull: v = (u64)77ll; g = (u64)i; break;
        case 0x8000000000000001ull: acc = r; continue;
        case 0x8000000000000003ull: return 5;
        case 0x8000000000000005ull: v = (u64)1ll; g = (u64)i; break;
        default: v = acc; g = 9; break;
        }
        goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t sw_5(const void *, void *, intptr_t);
static int64_t ref_sw_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        u64 m = r % 18, q = r;
        if (m == 0) q = 0x64e50cad66237a04ull;
        if (m == 1) q = 0x66836886a260cd0bull;
        if (m == 2) q = 0xf2ee4e4519f9919cull;
        if (m == 3) q = 0x1200339d068739faull;
        if (m == 4) q = 0x353c631cdfd43f37ull;
        if (m == 5) q = 0x30cbc97d0fef7928ull;
        if (m == 6) q = 0x1c2442f9298cb3a5ull;
        if (m == 7) q = 0x1a358ca00d75985dull;
        if (m == 8) q = 0x7b45145c1a81682cull;
        if (m == 9) q = 0x99c94309570dc195ull;
        if (m == 10) q = 0x9d1de2a05d158a2full;
        if (m == 11) q = 0x9118bb16000f49c8ull;
        if (m == 12) q = 0x70ccec313571810aull;
        if (m == 13) q = 0x6050914a9d33a01cull;
        if (m == 14) q = 0x895fd7b326b94c7full;
        if (m == 15) q = 0xfc132d0d113db17dull;
        uint64_t x = (uint64_t)q;
        u64 v, g;
        switch (x) {
        case 0x64e50cad66237a04ull: goto b7;
        case 0x66836886a260cd0bull: goto b2;
        case 0xf2ee4e4519f9919cull: acc = r; continue;
        case 0x1200339d068739faull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x353c631cdfd43f37ull: v = r; g = 3; break;
        case 0x30cbc97d0fef7928ull: goto b0;
        case 0x1c2442f9298cb3a5ull: goto b4;
        case 0x1a358ca00d75985dull: goto b1;
        case 0x7b45145c1a81682cull: goto b4;
        case 0x99c94309570dc195ull: acc = r; continue;
        case 0x9d1de2a05d158a2full: goto b5;
        case 0x9118bb16000f49c8ull: goto b8;
        case 0x70ccec313571810aull: acc = r; continue;
        case 0x6050914a9d33a01cull: acc = r; continue;
        case 0x895fd7b326b94c7full: return 14;
        case 0xfc132d0d113db17dull: return 15;
        default: acc = 5; continue;
        }
        goto join;
        b7: v = acc ^ 54; g = r; goto join;
        b2: v = acc ^ 28; g = r; goto join;
        b0: v = acc - 48; g = r; goto join;
        b4: v = acc + 6; g = r; goto join;
        b1: v = acc * 63; g = r; goto join;
        b5: v = acc * 27; g = r; goto join;
        b8: v = acc * 60; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t st_6(const void *, void *, intptr_t);
static int64_t ref_st_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        __int128 z0 = (__int128)(int32_t)v0 + (int32_t)((int32_t)(3ll)); int32_t v1 = (int32_t)(int32_t)(z0 < INT32_MIN ? INT32_MIN : z0 > INT32_MAX ? INT32_MAX : z0);
        __int128 z1 = (__int128)(int32_t)v1 + (int32_t)((int32_t)(657035705ll)); int32_t v2 = (int32_t)(int32_t)(z1 < INT32_MIN ? INT32_MIN : z1 > INT32_MAX ? INT32_MAX : z1);
        ST(int32_t, d, i, v2);
        acc += (u64)(int64_t)v2;
    }
    return (int64_t)acc;
}
int64_t st_7(const void *, void *, intptr_t);
static int64_t ref_st_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int8_t v0 = LD(int8_t, a, i);
        __int128 z0 = (__int128)(int8_t)v0 + (int8_t)((int8_t)(1ll)); int8_t v1 = (int8_t)(int8_t)(z0 < INT8_MIN ? INT8_MIN : z0 > INT8_MAX ? INT8_MAX : z0);
        __int128 z1 = (__int128)(uint8_t)v1 - (uint8_t)((int8_t)(-1ll)); int8_t v2 = (int8_t)(uint8_t)(z1 < 0 ? 0 : z1 > UINT8_MAX ? UINT8_MAX : z1);
        ST(int8_t, d, i, v2);
        acc += (u64)(int64_t)v2;
    }
    return (int64_t)acc;
}
int64_t rg_8(const void *, void *, intptr_t);
static int64_t ref_rg_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 % 5;
    ST(u32, d, k, 4294967295ull); ST(u32, d, k + 1, 0);
    for (intptr_t i = -4; i < n + -4; i++) { u32 x = LD(u32, a, i + 4), s = LD(u32, d, k), o = LD(u32, d, k + 1), y = (u32)((u64)x * s + o); ST(u32, d, i + 8, y);
        if (x > 9) ST(u32, d, k + 1, x);
        acc++; }
    return (int64_t)acc;
}
int64_t sw_9(const void *, void *, intptr_t);
static int64_t ref_sw_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint16_t x = (uint16_t)(r % 6 + 9223372036854775807ull);
        u64 v, g;
        switch (x) {
        case 0x1ull: v = (u64)1ll; g = (u64)i; break;
        case 0x3ull: v = (u64)1ll; g = (u64)i; break;
        case 0x2ull: goto b1;
        case 0x0ull: v = (u64)77ll; g = (u64)i; break;
        default: acc = 5; continue;
        }
        goto join;
        b1: v = acc + 97; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t sw_10(const void *, void *, intptr_t);
static int64_t ref_sw_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        u64 m = r % 8, q = r;
        if (m == 0) q = 0x80000000ull;
        if (m == 1) q = 0xffffffffull;
        if (m == 2) q = 0x7fffffffull;
        if (m == 3) q = 0xfffffffeull;
        if (m == 4) q = 0x1ull;
        if (m == 5) q = 0x0ull;
        uint32_t x = (uint32_t)q;
        u64 v, g;
        switch (x) {
        case 0x80000000ull: v = (u64)1ll; g = (u64)i; break;
        case 0xffffffffull: v = (u64)77ll; g = (u64)i; break;
        case 0x7fffffffull: return 2;
        case 0xfffffffeull: v = (u64)0ll; g = (u64)i; break;
        case 0x1ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x0ull: acc = r; continue;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t rg_11(const void *, void *, intptr_t);
static int64_t ref_rg_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 % 5;
    ST(u32, d, k, 8ull); ST(u32, d, k + 1, 12);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 0; i < n + 0; i++) { u32 x = LD(u32, a, i + 0), s = LD(u32, d, k), o = LD(u32, d, k + 1), y = (u32)((u64)x * s + o); ST(u32, d, i + 5, y);
        if (x > 9) ST(u32, d, k + 1, x);
        acc += s; }
    return (int64_t)acc;
}
int64_t rg_12(const void *, void *, intptr_t);
static int64_t ref_rg_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 >> 62;
    ST(u16, d, k, 7ull); ST(u16, d, k + 1, 0);
    for (intptr_t i = -4; i < n + -4; i++) { u16 x = LD(u16, a, i + 4), s = LD(u16, d, k), o = LD(u16, d, k + 1), y = (u16)((u64)x * s + o); ST(u16, d, i + 5, y);
        if (x > 9) ST(u16, d, k + 1, x);
        acc++; }
    return (int64_t)acc;
}
int64_t sw_13(const void *, void *, intptr_t);
static int64_t ref_sw_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint64_t x = (uint64_t)(r % 14 + 102ull);
        u64 v, g;
        switch (x) {
        case 0x72ull: v = r; g = 3; break;
        case 0x6full: v = (u64)-1ll; g = (u64)i; break;
        case 0x71ull: goto b0;
        case 0x67ull: goto b1;
        case 0x69ull: v = (u64)1ll; g = (u64)i; break;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        b0: v = acc ^ 98; g = r; goto join;
        b1: v = acc + 53; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t sw_14(const void *, void *, intptr_t);
static int64_t ref_sw_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint16_t x = (uint16_t)(r % 7 + 32766ull);
        u64 v, g;
        switch (x) {
        case 0x7fffull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x8001ull: v = r; g = 3; break;
        case 0x8000ull: goto b1;
        case 0x8002ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x8003ull: v = (u64)0ll; g = (u64)i; break;
        default: v = acc; g = 9; break;
        }
        goto join;
        b1: v = acc ^ 16; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t rg_15(const void *, void *, intptr_t);
static int64_t ref_rg_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 >> 62;
    ST(u64, d, k, 8ull); ST(u64, d, k + 1, 12);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 0; i < n + 0; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 5, y);
        if (x > 9) ST(u64, d, k + 1, x);
        acc++; }
    return (int64_t)acc;
}
int64_t sw_16(const void *, void *, intptr_t);
static int64_t ref_sw_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        u64 m = r % 6, q = r;
        if (m == 0) q = 0xffffffffull;
        if (m == 1) q = 0x0ull;
        if (m == 2) q = 0x7fffffffull;
        if (m == 3) q = 0x80000000ull;
        uint32_t x = (uint32_t)q;
        u64 v, g;
        switch (x) {
        case 0xffffffffull: v = r; g = 3; break;
        case 0x0ull: v = (u64)0ll; g = (u64)i; break;
        case 0x7fffffffull: return 2;
        case 0x80000000ull: goto b0;
        default: acc = 5; continue;
        }
        goto join;
        b0: v = acc + 36; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t rg_17(const void *, void *, intptr_t);
static int64_t ref_rg_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 & 7;
    ST(u16, d, k, 65535ull); ST(u16, d, k + 1, 7);
    for (intptr_t i = 1; i < n + 1; i++) { u16 x = LD(u16, a, i + 0), s = LD(u16, d, k), o = LD(u16, d, k + 1), y = (u16)((u64)x * s + o); ST(u16, d, i + 3, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t st_18(const void *, void *, intptr_t);
static int64_t ref_st_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int16_t v0 = LD(int16_t, a, i);
        __int128 z0 = (__int128)(int16_t)v0 + (int16_t)((int16_t)(8125ll)); int16_t v1 = (int16_t)(int16_t)(z0 < INT16_MIN ? INT16_MIN : z0 > INT16_MAX ? INT16_MAX : z0);
        __int128 z1 = (__int128)(int16_t)v1 + (int16_t)((int16_t)(-7ll)); int16_t v2 = (int16_t)(int16_t)(z1 < INT16_MIN ? INT16_MIN : z1 > INT16_MAX ? INT16_MAX : z1);
        ST(int16_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t rg_19(const void *, void *, intptr_t);
static int64_t ref_rg_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 & 7;
    ST(u64, d, k, 5ull); ST(u64, d, k + 1, 12);
    for (intptr_t i = 0; i < n + 0; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 9, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t sw_20(const void *, void *, intptr_t);
static int64_t ref_sw_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint8_t x = (uint8_t)(r % 26 + 96ull);
        u64 v, g;
        switch (x) {
        case 0x65ull: v = r; g = 3; break;
        case 0x71ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x67ull: v = (u64)0ll; g = (u64)i; break;
        case 0x61ull: goto b4;
        case 0x63ull: v = (u64)1ll; g = (u64)i; break;
        case 0x66ull: v = (u64)77ll; g = (u64)i; break;
        case 0x6bull: v = (u64)-1ll; g = (u64)i; break;
        case 0x6aull: acc = r; continue;
        case 0x62ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x6eull: goto b1;
        case 0x78ull: v = (u64)0ll; g = (u64)i; break;
        case 0x72ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x70ull: v = (u64)0ll; g = (u64)i; break;
        case 0x6dull: v = (u64)1ll; g = (u64)i; break;
        case 0x68ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x75ull: goto b2;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        b4: v = acc * 95; g = r; goto join;
        b1: v = acc - 22; g = r; goto join;
        b2: v = acc * 95; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t st_21(const void *, void *, intptr_t);
static int64_t ref_st_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t v0 = LD(int64_t, a, i);
        int64_t w0 = LD(int64_t, a, i + 5);
        __int128 z0 = (__int128)(uint64_t)v0 + (uint64_t)w0; int64_t v1 = (int64_t)(uint64_t)(z0 < 0 ? 0 : z0 > UINT64_MAX ? UINT64_MAX : z0);
        __int128 z1 = (__int128)(int64_t)v1 + (int64_t)((int64_t)(9223372036854775807ll)); int64_t v2 = (int64_t)(int64_t)(z1 < INT64_MIN ? INT64_MIN : z1 > INT64_MAX ? INT64_MAX : z1);
        ST(int64_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t st_22(const void *, void *, intptr_t);
static int64_t ref_st_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int8_t v0 = LD(int8_t, a, i);
        __int128 z0 = (__int128)(int8_t)v0 + (int8_t)((int8_t)(63ll)); int8_t v1 = (int8_t)(int8_t)(z0 < INT8_MIN ? INT8_MIN : z0 > INT8_MAX ? INT8_MAX : z0);
        __int128 z1 = (__int128)(uint8_t)v1 + (uint8_t)v0; int8_t v2 = (int8_t)(uint8_t)(z1 < 0 ? 0 : z1 > UINT8_MAX ? UINT8_MAX : z1);
        ST(int8_t, d, i, v2);
        acc += (u64)(int64_t)v2;
    }
    return (int64_t)acc;
}
int64_t st_23(const void *, void *, intptr_t);
static int64_t ref_st_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 1);
        __int128 z0 = (__int128)(int32_t)v0 + (int32_t)((int32_t)(2147483647ll)); int32_t v1 = (int32_t)(int32_t)(z0 < INT32_MIN ? INT32_MIN : z0 > INT32_MAX ? INT32_MAX : z0);
        __int128 z1 = (__int128)(int32_t)v1 - (int32_t)w0; int32_t v2 = (int32_t)(int32_t)(z1 < INT32_MIN ? INT32_MIN : z1 > INT32_MAX ? INT32_MAX : z1);
        ST(int32_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t st_24(const void *, void *, intptr_t);
static int64_t ref_st_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int16_t v0 = LD(int16_t, a, i);
        int16_t w0 = LD(int16_t, a, i + 1);
        __int128 z0 = (__int128)(int16_t)v0 - (int16_t)w0; int16_t v1 = (int16_t)(int16_t)(z0 < INT16_MIN ? INT16_MIN : z0 > INT16_MAX ? INT16_MAX : z0);
        __int128 z1 = (__int128)(int16_t)v1 - (int16_t)((int16_t)(2460ll)); int16_t v2 = (int16_t)(int16_t)(z1 < INT16_MIN ? INT16_MIN : z1 > INT16_MAX ? INT16_MAX : z1);
        ST(int16_t, d, i, v2);
        acc += (u64)(int64_t)v2;
    }
    return (int64_t)acc;
}
int64_t rg_25(const void *, void *, intptr_t);
static int64_t ref_rg_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 >> 62;
    ST(u16, d, k, 3ull); ST(u16, d, k + 1, 12);
    for (intptr_t i = -4; i < n + -4; i++) { u16 x = LD(u16, a, i + 4), s = LD(u16, d, k), o = LD(u16, d, k + 1), y = (u16)((u64)x * s + o); ST(u16, d, i + 8, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t rg_26(const void *, void *, intptr_t);
static int64_t ref_rg_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 & 7;
    ST(u16, d, k, 8ull); ST(u16, d, k + 1, 0);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 1; i < n + 1; i++) { u16 x = LD(u16, a, i + 0), s = LD(u16, d, k), o = LD(u16, d, k + 1), y = (u16)((u64)x * s + o); ST(u16, d, i + 6, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t rg_27(const void *, void *, intptr_t);
static int64_t ref_rg_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = (s0 & 7) + 3;
    ST(u32, d, k, 7ull); ST(u32, d, k + 1, 7);
    for (intptr_t i = 0; i < n + 0; i++) { u32 x = LD(u32, a, i + 0), s = LD(u32, d, k), o = LD(u32, d, k + 1), y = (u32)((u64)x * s + o); ST(u32, d, i + 12, y);
        acc++; }
    return (int64_t)acc;
}
int64_t st_28(const void *, void *, intptr_t);
static int64_t ref_st_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 1);
        __int128 z0 = (__int128)(int32_t)v0 - (int32_t)((int32_t)(-2147483648ll)); int32_t v1 = (int32_t)(int32_t)(z0 < INT32_MIN ? INT32_MIN : z0 > INT32_MAX ? INT32_MAX : z0);
        __int128 z1 = (__int128)(int32_t)v1 - (int32_t)((int32_t)(100ll)); int32_t v2 = (int32_t)(int32_t)(z1 < INT32_MIN ? INT32_MIN : z1 > INT32_MAX ? INT32_MAX : z1);
        ST(int32_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t rg_29(const void *, void *, intptr_t);
static int64_t ref_rg_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 & 7;
    ST(u64, d, k, 5ull); ST(u64, d, k + 1, 12);
    for (intptr_t i = 1; i < n + 1; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 7, y);
        if (x > 9) ST(u64, d, k + 1, x);
        acc += s; }
    return (int64_t)acc;
}
int64_t st_30(const void *, void *, intptr_t);
static int64_t ref_st_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 1);
        __int128 z0 = (__int128)(int32_t)v0 + (int32_t)((int32_t)(1ll)); int32_t v1 = (int32_t)(int32_t)(z0 < INT32_MIN ? INT32_MIN : z0 > INT32_MAX ? INT32_MAX : z0);
        __int128 z1 = (__int128)(int32_t)v1 - (int32_t)w0; int32_t v2 = (int32_t)(int32_t)(z1 < INT32_MIN ? INT32_MIN : z1 > INT32_MAX ? INT32_MAX : z1);
        __int128 z2 = (__int128)(int32_t)v2 - (int32_t)((int32_t)(100ll)); int32_t v3 = (int32_t)(int32_t)(z2 < INT32_MIN ? INT32_MIN : z2 > INT32_MAX ? INT32_MAX : z2);
        ST(int32_t, d, i, v3);
        acc++;
    }
    return (int64_t)acc;
}
int64_t sw_31(const void *, void *, intptr_t);
static int64_t ref_sw_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        u64 m = r % 8, q = r;
        if (m == 0) q = 0x7full;
        if (m == 1) q = 0xfeull;
        if (m == 2) q = 0x80ull;
        if (m == 3) q = 0xffull;
        if (m == 4) q = 0x0ull;
        if (m == 5) q = 0x1ull;
        uint8_t x = (uint8_t)q;
        u64 v, g;
        switch (x) {
        case 0x7full: goto b3;
        case 0xfeull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x80ull: v = (u64)77ll; g = (u64)i; break;
        case 0xffull: v = r; g = 3; break;
        case 0x0ull: v = (u64)-1ll; g = (u64)i; break;
        case 0x1ull: goto b5;
        default: return (int64_t)r;
        }
        goto join;
        b3: v = acc - 86; g = r; goto join;
        b5: v = acc ^ 41; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t sw_32(const void *, void *, intptr_t);
static int64_t ref_sw_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint64_t x = (uint64_t)(r % 18 + 1ull);
        u64 v, g;
        switch (x) {
        case 0x6ull: v = (u64)-1ll; g = (u64)i; break;
        case 0x2ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x4ull: v = (u64)0ll; g = (u64)i; break;
        case 0x10ull: goto b1;
        case 0xcull: v = r; g = 3; break;
        case 0xbull: goto b0;
        case 0x8ull: v = r; g = 3; break;
        case 0x11ull: v = (u64)0ll; g = (u64)i; break;
        case 0xdull: v = r; g = 3; break;
        case 0xfull: acc = r; continue;
        case 0xeull: v = r; g = 3; break;
        case 0x9ull: goto b2;
        case 0xaull: return 12;
        case 0x5ull: goto b0;
        case 0x3ull: v = (u64)1ll; g = (u64)i; break;
        case 0x7ull: v = r; g = 3; break;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        b1: v = acc - 42; g = r; goto join;
        b0: v = acc + 19; g = r; goto join;
        b2: v = acc + 57; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t st_33(const void *, void *, intptr_t);
static int64_t ref_st_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t v0 = LD(int64_t, a, i);
        __int128 z0 = (__int128)(uint64_t)v0 - (uint64_t)((int64_t)(-1ll)); int64_t v1 = (int64_t)(uint64_t)(z0 < 0 ? 0 : z0 > UINT64_MAX ? UINT64_MAX : z0);
        __int128 z1 = (__int128)(int64_t)v1 + (int64_t)v0; int64_t v2 = (int64_t)(int64_t)(z1 < INT64_MIN ? INT64_MIN : z1 > INT64_MAX ? INT64_MAX : z1);
        __int128 z2 = (__int128)(uint64_t)v2 - (uint64_t)((int64_t)(-1ll)); int64_t v3 = (int64_t)(uint64_t)(z2 < 0 ? 0 : z2 > UINT64_MAX ? UINT64_MAX : z2);
        ST(int64_t, d, i, v3);
        acc += (u64)(int64_t)v3;
    }
    return (int64_t)acc;
}
int64_t rg_34(const void *, void *, intptr_t);
static int64_t ref_rg_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 % 5;
    ST(u64, d, k, 3ull); ST(u64, d, k + 1, 7);
    for (intptr_t i = 1; i < n + 1; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 2, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t st_35(const void *, void *, intptr_t);
static int64_t ref_st_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 5);
        __int128 z0 = (__int128)(uint32_t)v0 + (uint32_t)((int32_t)(100ll)); int32_t v1 = (int32_t)(uint32_t)(z0 < 0 ? 0 : z0 > UINT32_MAX ? UINT32_MAX : z0);
        __int128 z1 = (__int128)(int32_t)v1 + (int32_t)((int32_t)(2147483647ll)); int32_t v2 = (int32_t)(int32_t)(z1 < INT32_MIN ? INT32_MIN : z1 > INT32_MAX ? INT32_MAX : z1);
        ST(int32_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t sw_36(const void *, void *, intptr_t);
static int64_t ref_sw_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint8_t x = (uint8_t)(r % 4 + 231ull);
        u64 v, g;
        switch (x) {
        case 0xe8ull: goto b0;
        case 0xe9ull: v = r; g = 3; break;
        default: return (int64_t)r;
        }
        goto join;
        b0: v = acc - 49; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t st_37(const void *, void *, intptr_t);
static int64_t ref_st_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 5);
        __int128 z0 = (__int128)(int32_t)v0 + (int32_t)((int32_t)(3ll)); int32_t v1 = (int32_t)(int32_t)(z0 < INT32_MIN ? INT32_MIN : z0 > INT32_MAX ? INT32_MAX : z0);
        ST(int32_t, d, i, v1);
        acc++;
    }
    return (int64_t)acc;
}
int64_t sw_38(const void *, void *, intptr_t);
static int64_t ref_sw_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        u64 m = r % 5, q = r;
        if (m == 0) q = 0x7fffffffull;
        if (m == 1) q = 0xffffffffull;
        if (m == 2) q = 0x0ull;
        uint32_t x = (uint32_t)q;
        u64 v, g;
        switch (x) {
        case 0x7fffffffull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0xffffffffull: v = (u64)77ll; g = (u64)i; break;
        case 0x0ull: v = (u64)0ll; g = (u64)i; break;
        default: acc = 5; continue;
        }
        goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t sw_39(const void *, void *, intptr_t);
static int64_t ref_sw_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint8_t x = (uint8_t)(r % 4 + 126ull);
        u64 v, g;
        switch (x) {
        case 0x7full: goto b0;
        case 0x80ull: v = (u64)1ll; g = (u64)i; break;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        b0: v = acc + 42; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t st_40(const void *, void *, intptr_t);
static int64_t ref_st_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t v0 = LD(int64_t, a, i);
        int64_t w0 = LD(int64_t, a, i + 5);
        __int128 z0 = (__int128)(int64_t)v0 + (int64_t)((int64_t)(9223372036854775807ll)); int64_t v1 = (int64_t)(int64_t)(z0 < INT64_MIN ? INT64_MIN : z0 > INT64_MAX ? INT64_MAX : z0);
        __int128 z1 = (__int128)(uint64_t)v1 + (uint64_t)((int64_t)(100ll)); int64_t v2 = (int64_t)(uint64_t)(z1 < 0 ? 0 : z1 > UINT64_MAX ? UINT64_MAX : z1);
        ST(int64_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t sw_41(const void *, void *, intptr_t);
static int64_t ref_sw_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint32_t x = (uint32_t)(r % 5 + 999ull);
        u64 v, g;
        switch (x) {
        case 0x3eaull: v = r; g = 3; break;
        case 0x3e9ull: goto b0;
        case 0x3e8ull: return 2;
        default: acc = 5; continue;
        }
        goto join;
        b0: v = acc - 8; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t sw_42(const void *, void *, intptr_t);
static int64_t ref_sw_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint8_t x = (uint8_t)(r % 26 + 9223372036854775807ull);
        u64 v, g;
        switch (x) {
        case 0xfull: goto b6;
        case 0x15ull: goto b2;
        case 0x3ull: goto b2;
        case 0x16ull: v = (u64)-1ll; g = (u64)i; break;
        case 0x7ull: goto b12;
        case 0x11ull: v = (u64)1ll; g = (u64)i; break;
        case 0x10ull: v = (u64)-1ll; g = (u64)i; break;
        case 0x0ull: v = r; g = 3; break;
        case 0x9ull: goto b9;
        case 0xeull: v = (u64)1ll; g = (u64)i; break;
        case 0x5ull: v = r; g = 3; break;
        case 0xcull: v = (u64)77ll; g = (u64)i; break;
        case 0xdull: v = (u64)0ll; g = (u64)i; break;
        case 0x12ull: v = r; g = 3; break;
        case 0x4ull: acc = r; continue;
        case 0x1ull: v = (u64)77ll; g = (u64)i; break;
        case 0x14ull: goto b1;
        case 0x17ull: v = (u64)0ll; g = (u64)i; break;
        case 0xbull: v = (u64)77ll; g = (u64)i; break;
        case 0xaull: v = r; g = 3; break;
        case 0x13ull: goto b7;
        case 0x2ull: v = (u64)1ll; g = (u64)i; break;
        case 0x6ull: v = r; g = 3; break;
        case 0x8ull: return 23;
        default: acc = 5; continue;
        }
        goto join;
        b6: v = acc + 40; g = r; goto join;
        b2: v = acc * 38; g = r; goto join;
        b12: v = acc * 50; g = r; goto join;
        b9: v = acc * 97; g = r; goto join;
        b1: v = acc * 28; g = r; goto join;
        b7: v = acc - 34; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t rg_43(const void *, void *, intptr_t);
static int64_t ref_rg_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 % 5;
    ST(u64, d, k, 7ull); ST(u64, d, k + 1, 7);
    for (intptr_t i = 0; i < n + 0; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 5, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t rg_44(const void *, void *, intptr_t);
static int64_t ref_rg_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 & 7;
    ST(u64, d, k, 5ull); ST(u64, d, k + 1, 0);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 3; i < n + 3; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 6, y);
        acc++; }
    return (int64_t)acc;
}
int64_t rg_45(const void *, void *, intptr_t);
static int64_t ref_rg_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 % 5;
    ST(u64, d, k, 18446744073709551615ull); ST(u64, d, k + 1, 7);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 0; i < n + 0; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 6, y);
        acc++; }
    return (int64_t)acc;
}
int64_t sw_46(const void *, void *, intptr_t);
static int64_t ref_sw_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        u64 m = r % 6, q = r;
        if (m == 0) q = 0xc71c588cc6664843ull;
        if (m == 1) q = 0x1b1466f6019f7781ull;
        if (m == 2) q = 0x428bf7739a60f919ull;
        if (m == 3) q = 0xf2198825aa2d6c38ull;
        uint64_t x = (uint64_t)q;
        u64 v, g;
        switch (x) {
        case 0xc71c588cc6664843ull: goto b0;
        case 0x1b1466f6019f7781ull: acc = r; continue;
        case 0x428bf7739a60f919ull: goto b0;
        case 0xf2198825aa2d6c38ull: goto b1;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        b0: v = acc * 26; g = r; goto join;
        b1: v = acc * 12; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t rg_47(const void *, void *, intptr_t);
static int64_t ref_rg_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = (u8)s0;
    ST(u32, d, k, 8ull); ST(u32, d, k + 1, 12);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = -4; i < n + -4; i++) { u32 x = LD(u32, a, i + 4), s = LD(u32, d, k), o = LD(u32, d, k + 1), y = (u32)((u64)x * s + o); ST(u32, d, i + 259, y);
        if (x > 9) ST(u32, d, k + 1, x);
        acc++; }
    return (int64_t)acc;
}
int64_t st_48(const void *, void *, intptr_t);
static int64_t ref_st_48(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 1);
        __int128 z0 = (__int128)(int32_t)v0 - (int32_t)w0; int32_t v1 = (int32_t)(int32_t)(z0 < INT32_MIN ? INT32_MIN : z0 > INT32_MAX ? INT32_MAX : z0);
        __int128 z1 = (__int128)(int32_t)v1 - (int32_t)w0; int32_t v2 = (int32_t)(int32_t)(z1 < INT32_MIN ? INT32_MIN : z1 > INT32_MAX ? INT32_MAX : z1);
        __int128 z2 = (__int128)(int32_t)v2 - (int32_t)((int32_t)(1298025120ll)); int32_t v3 = (int32_t)(int32_t)(z2 < INT32_MIN ? INT32_MIN : z2 > INT32_MAX ? INT32_MAX : z2);
        ST(int32_t, d, i, v3);
        acc += (u64)(int64_t)v3;
    }
    return (int64_t)acc;
}
int64_t st_49(const void *, void *, intptr_t);
static int64_t ref_st_49(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 1);
        __int128 z0 = (__int128)(uint32_t)v0 - (uint32_t)((int32_t)(-715827882ll)); int32_t v1 = (int32_t)(uint32_t)(z0 < 0 ? 0 : z0 > UINT32_MAX ? UINT32_MAX : z0);
        __int128 z1 = (__int128)(uint32_t)v1 - (uint32_t)w0; int32_t v2 = (int32_t)(uint32_t)(z1 < 0 ? 0 : z1 > UINT32_MAX ? UINT32_MAX : z1);
        __int128 z2 = (__int128)(int32_t)v2 + (int32_t)((int32_t)(1ll)); int32_t v3 = (int32_t)(int32_t)(z2 < INT32_MIN ? INT32_MIN : z2 > INT32_MAX ? INT32_MAX : z2);
        ST(int32_t, d, i, v3);
        acc++;
    }
    return (int64_t)acc;
}
int64_t sw_50(const void *, void *, intptr_t);
static int64_t ref_sw_50(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint64_t x = (uint64_t)(r % 6 + 9223372036854775803ull);
        u64 v, g;
        switch (x) {
        case 0xfffffffffffffffdull: goto b1;
        case 0xffffffffffffffffull: v = (u64)0ll; g = (u64)i; break;
        case 0xfffffffffffffffcull: goto b3;
        case 0xfffffffffffffffeull: v = (u64)1099511627776ll; g = (u64)i; break;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        b1: v = acc + 94; g = r; goto join;
        b3: v = acc ^ 84; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t rg_51(const void *, void *, intptr_t);
static int64_t ref_rg_51(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = (s0 & 7) + 3;
    ST(u16, d, k, 8ull); ST(u16, d, k + 1, 12);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 0; i < n + 0; i++) { u16 x = LD(u16, a, i + 0), s = LD(u16, d, k), o = LD(u16, d, k + 1), y = (u16)((u64)x * s + o); ST(u16, d, i + 10, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t sw_52(const void *, void *, intptr_t);
static int64_t ref_sw_52(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint8_t x = (uint8_t)(r % 6 + 4ull);
        u64 v, g;
        switch (x) {
        case 0x6ull: acc = r; continue;
        case 0x8ull: acc = r; continue;
        case 0x7ull: return 2;
        case 0x5ull: v = (u64)77ll; g = (u64)i; break;
        default: return (int64_t)r;
        }
        goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t st_53(const void *, void *, intptr_t);
static int64_t ref_st_53(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int16_t v0 = LD(int16_t, a, i);
        int16_t w0 = LD(int16_t, a, i + 5);
        __int128 z0 = (__int128)(int16_t)v0 + (int16_t)((int16_t)(-32768ll)); int16_t v1 = (int16_t)(int16_t)(z0 < INT16_MIN ? INT16_MIN : z0 > INT16_MAX ? INT16_MAX : z0);
        __int128 z1 = (__int128)(int16_t)v1 - (int16_t)w0; int16_t v2 = (int16_t)(int16_t)(z1 < INT16_MIN ? INT16_MIN : z1 > INT16_MAX ? INT16_MAX : z1);
        __int128 z2 = (__int128)(uint16_t)v2 - (uint16_t)((int16_t)(100ll)); int16_t v3 = (int16_t)(uint16_t)(z2 < 0 ? 0 : z2 > UINT16_MAX ? UINT16_MAX : z2);
        ST(int16_t, d, i, v3);
        acc++;
    }
    return (int64_t)acc;
}
int64_t rg_54(const void *, void *, intptr_t);
static int64_t ref_rg_54(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = (s0 & 7) + 3;
    ST(u16, d, k, 3ull); ST(u16, d, k + 1, 12);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = -4; i < n + -4; i++) { u16 x = LD(u16, a, i + 4), s = LD(u16, d, k), o = LD(u16, d, k + 1), y = (u16)((u64)x * s + o); ST(u16, d, i + 4, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t st_55(const void *, void *, intptr_t);
static int64_t ref_st_55(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 5);
        __int128 z0 = (__int128)(int32_t)v0 + (int32_t)w0; int32_t v1 = (int32_t)(int32_t)(z0 < INT32_MIN ? INT32_MIN : z0 > INT32_MAX ? INT32_MAX : z0);
        __int128 z1 = (__int128)(uint32_t)v1 + (uint32_t)((int32_t)(-1ll)); int32_t v2 = (int32_t)(uint32_t)(z1 < 0 ? 0 : z1 > UINT32_MAX ? UINT32_MAX : z1);
        ST(int32_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t st_56(const void *, void *, intptr_t);
static int64_t ref_st_56(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int16_t v0 = LD(int16_t, a, i);
        int16_t w0 = LD(int16_t, a, i + 5);
        __int128 z0 = (__int128)(int16_t)v0 - (int16_t)w0; int16_t v1 = (int16_t)(int16_t)(z0 < INT16_MIN ? INT16_MIN : z0 > INT16_MAX ? INT16_MAX : z0);
        __int128 z1 = (__int128)(int16_t)v1 - (int16_t)((int16_t)(3ll)); int16_t v2 = (int16_t)(int16_t)(z1 < INT16_MIN ? INT16_MIN : z1 > INT16_MAX ? INT16_MAX : z1);
        ST(int16_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t st_57(const void *, void *, intptr_t);
static int64_t ref_st_57(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int32_t v0 = LD(int32_t, a, i);
        int32_t w0 = LD(int32_t, a, i + 5);
        __int128 z0 = (__int128)(int32_t)v0 - (int32_t)((int32_t)(1874339877ll)); int32_t v1 = (int32_t)(int32_t)(z0 < INT32_MIN ? INT32_MIN : z0 > INT32_MAX ? INT32_MAX : z0);
        ST(int32_t, d, i, v1);
        acc++;
    }
    return (int64_t)acc;
}
int64_t sw_58(const void *, void *, intptr_t);
static int64_t ref_sw_58(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint16_t x = (uint16_t)(r % 9 + 9223372036854775807ull);
        u64 v, g;
        switch (x) {
        case 0x4ull: goto b1;
        case 0x6ull: v = r; g = 3; break;
        case 0x1ull: goto b3;
        case 0x0ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x3ull: goto b0;
        case 0x2ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x5ull: v = (u64)1099511627776ll; g = (u64)i; break;
        default: return (int64_t)r;
        }
        goto join;
        b1: v = acc + 98; g = r; goto join;
        b3: v = acc + 31; g = r; goto join;
        b0: v = acc ^ 40; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t st_59(const void *, void *, intptr_t);
static int64_t ref_st_59(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t v0 = LD(int64_t, a, i);
        int64_t w0 = LD(int64_t, a, i + 5);
        __int128 z0 = (__int128)(int64_t)v0 + (int64_t)w0; int64_t v1 = (int64_t)(int64_t)(z0 < INT64_MIN ? INT64_MIN : z0 > INT64_MAX ? INT64_MAX : z0);
        ST(int64_t, d, i, v1);
        acc += (u64)(int64_t)v1;
    }
    return (int64_t)acc;
}
int64_t rg_60(const void *, void *, intptr_t);
static int64_t ref_rg_60(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = (s0 & 7) + 3;
    ST(u32, d, k, 5ull); ST(u32, d, k + 1, 0);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 1; i < n + 1; i++) { u32 x = LD(u32, a, i + 0), s = LD(u32, d, k), o = LD(u32, d, k + 1), y = (u32)((u64)x * s + o); ST(u32, d, i + 10, y);
        acc++; }
    return (int64_t)acc;
}
int64_t st_61(const void *, void *, intptr_t);
static int64_t ref_st_61(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int16_t v0 = LD(int16_t, a, i);
        int16_t w0 = LD(int16_t, a, i + 5);
        __int128 z0 = (__int128)(int16_t)v0 + (int16_t)w0; int16_t v1 = (int16_t)(int16_t)(z0 < INT16_MIN ? INT16_MIN : z0 > INT16_MAX ? INT16_MAX : z0);
        __int128 z1 = (__int128)(int16_t)v1 + (int16_t)w0; int16_t v2 = (int16_t)(int16_t)(z1 < INT16_MIN ? INT16_MIN : z1 > INT16_MAX ? INT16_MAX : z1);
        ST(int16_t, d, i, v2);
        acc++;
    }
    return (int64_t)acc;
}
int64_t sw_62(const void *, void *, intptr_t);
static int64_t ref_sw_62(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint32_t x = (uint32_t)(r % 9 + 9223372036854775807ull);
        u64 v, g;
        switch (x) {
        case 0x0ull: v = (u64)0ll; g = (u64)i; break;
        case 0x1ull: v = r; g = 3; break;
        case 0x6ull: v = (u64)0ll; g = (u64)i; break;
        case 0x3ull: goto b0;
        case 0x2ull: v = (u64)1099511627776ll; g = (u64)i; break;
        case 0x4ull: goto b0;
        case 0x5ull: v = (u64)1ll; g = (u64)i; break;
        default: v = (u64)-3ll; g = (u64)i + 1; break;
        }
        goto join;
        b0: v = acc ^ 68; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t sw_63(const void *, void *, intptr_t);
static int64_t ref_sw_63(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint8_t x = (uint8_t)(r % 26 + 96ull);
        u64 v, g;
        switch (x) {
        case 0x72ull: v = (u64)0ll; g = (u64)i; break;
        case 0x78ull: v = (u64)-1ll; g = (u64)i; break;
        case 0x70ull: goto b1;
        case 0x62ull: return 3;
        case 0x61ull: goto b2;
        case 0x77ull: goto b2;
        case 0x6dull: goto b1;
        default: acc = 5; continue;
        }
        goto join;
        b1: v = acc + 67; g = r; goto join;
        b2: v = acc + 24; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t sw_64(const void *, void *, intptr_t);
static int64_t ref_sw_64(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint16_t x = (uint16_t)(r % 7 + 65530ull);
        u64 v, g;
        switch (x) {
        case 0xfffdull: v = r; g = 3; break;
        case 0xfffbull: goto b0;
        case 0xffffull: goto b3;
        case 0xfffeull: goto b1;
        case 0xfffcull: acc = r; continue;
        default: return (int64_t)r;
        }
        goto join;
        b0: v = acc ^ 53; g = r; goto join;
        b3: v = acc + 75; g = r; goto join;
        b1: v = acc ^ 21; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
int64_t rg_65(const void *, void *, intptr_t);
static int64_t ref_rg_65(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 & 7;
    ST(u32, d, k, 5ull); ST(u32, d, k + 1, 12);
    for (intptr_t i = 0; i < n + 0; i++) { u32 x = LD(u32, a, i + 0), s = LD(u32, d, k), o = LD(u32, d, k + 1), y = (u32)((u64)x * s + o); ST(u32, d, i + 3, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t rg_66(const void *, void *, intptr_t);
static int64_t ref_rg_66(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 & 7;
    ST(u64, d, k, 7ull); ST(u64, d, k + 1, 7);
    for (int j = 0; j < 3; j++)
    for (intptr_t i = 0; i < n + 0; i++) { u64 x = LD(u64, a, i + 0), s = LD(u64, d, k), o = LD(u64, d, k + 1), y = (u64)((u64)x * s + o); ST(u64, d, i + 0, y);
        acc++; }
    return (int64_t)acc;
}
int64_t st_67(const void *, void *, intptr_t);
static int64_t ref_st_67(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t v0 = LD(int64_t, a, i);
        int64_t w0 = LD(int64_t, a, i + 5);
        __int128 z0 = (__int128)(int64_t)v0 + (int64_t)((int64_t)(-1ll)); int64_t v1 = (int64_t)(int64_t)(z0 < INT64_MIN ? INT64_MIN : z0 > INT64_MAX ? INT64_MAX : z0);
        ST(int64_t, d, i, v1);
        acc += (u64)(int64_t)v1;
    }
    return (int64_t)acc;
}
int64_t st_68(const void *, void *, intptr_t);
static int64_t ref_st_68(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int16_t v0 = LD(int16_t, a, i);
        int16_t w0 = LD(int16_t, a, i + 5);
        __int128 z0 = (__int128)(int16_t)v0 - (int16_t)((int16_t)(0ll)); int16_t v1 = (int16_t)(int16_t)(z0 < INT16_MIN ? INT16_MIN : z0 > INT16_MAX ? INT16_MAX : z0);
        __int128 z1 = (__int128)(uint16_t)v1 - (uint16_t)w0; int16_t v2 = (int16_t)(uint16_t)(z1 < 0 ? 0 : z1 > UINT16_MAX ? UINT16_MAX : z1);
        __int128 z2 = (__int128)(uint16_t)v2 - (uint16_t)w0; int16_t v3 = (int16_t)(uint16_t)(z2 < 0 ? 0 : z2 > UINT16_MAX ? UINT16_MAX : z2);
        ST(int16_t, d, i, v3);
        acc++;
    }
    return (int64_t)acc;
}
int64_t rg_69(const void *, void *, intptr_t);
static int64_t ref_rg_69(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = s0 & 7;
    ST(u16, d, k, 1000ull); ST(u16, d, k + 1, 7);
    for (intptr_t i = 3; i < n + 3; i++) { u16 x = LD(u16, a, i + 0), s = LD(u16, d, k), o = LD(u16, d, k + 1), y = (u16)((u64)x * s + o); ST(u16, d, i + 3, y);
        acc++; }
    return (int64_t)acc;
}
int64_t rg_70(const void *, void *, intptr_t);
static int64_t ref_rg_70(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 s0 = LD(u64, a, 0), acc = 0; intptr_t k;
    k = (s0 & 7) + 3;
    ST(u32, d, k, 7ull); ST(u32, d, k + 1, 7);
    for (intptr_t i = 1; i < n + 1; i++) { u32 x = LD(u32, a, i + 0), s = LD(u32, d, k), o = LD(u32, d, k + 1), y = (u32)((u64)x * s + o); ST(u32, d, i + 11, y);
        acc += s; }
    return (int64_t)acc;
}
int64_t sw_71(const void *, void *, intptr_t);
static int64_t ref_sw_71(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 acc = 7;
    for (intptr_t i = 0; i < n; i++) {
        u64 r = LD(u64, a, i);
        uint8_t x = (uint8_t)(r % 27 + 97ull);
        u64 v, g;
        switch (x) {
        case 0x79ull: goto b19;
        case 0x6aull: return 1;
        case 0x6cull: v = (u64)-1ll; g = (u64)i; break;
        case 0x62ull: acc = r; continue;
        case 0x77ull: goto b14;
        case 0x68ull: goto b10;
        case 0x70ull: v = (u64)77ll; g = (u64)i; break;
        case 0x6dull: goto b8;
        case 0x71ull: acc = r; continue;
        case 0x7aull: v = (u64)77ll; g = (u64)i; break;
        case 0x72ull: return 10;
        case 0x69ull: goto b16;
        case 0x66ull: v = (u64)-1ll; g = (u64)i; break;
        case 0x75ull: goto b19;
        case 0x63ull: v = (u64)1ll; g = (u64)i; break;
        case 0x6bull: goto b10;
        case 0x64ull: return 16;
        case 0x73ull: v = (u64)1ll; g = (u64)i; break;
        case 0x76ull: v = (u64)1ll; g = (u64)i; break;
        case 0x67ull: v = (u64)0ll; g = (u64)i; break;
        default: acc = 5; continue;
        }
        goto join;
        b19: v = acc + 28; g = r; goto join;
        b14: v = acc - 22; g = r; goto join;
        b10: v = acc ^ 41; g = r; goto join;
        b8: v = acc * 58; g = r; goto join;
        b16: v = acc * 28; g = r; goto join;
        join: acc = v * 31 ^ g;
    }
    return (int64_t)acc;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"sw_0", sw_0, ref_sw_0},
    {"st_1", st_1, ref_st_1},
    {"sw_2", sw_2, ref_sw_2},
    {"rg_3", rg_3, ref_rg_3},
    {"sw_4", sw_4, ref_sw_4},
    {"sw_5", sw_5, ref_sw_5},
    {"st_6", st_6, ref_st_6},
    {"st_7", st_7, ref_st_7},
    {"rg_8", rg_8, ref_rg_8},
    {"sw_9", sw_9, ref_sw_9},
    {"sw_10", sw_10, ref_sw_10},
    {"rg_11", rg_11, ref_rg_11},
    {"rg_12", rg_12, ref_rg_12},
    {"sw_13", sw_13, ref_sw_13},
    {"sw_14", sw_14, ref_sw_14},
    {"rg_15", rg_15, ref_rg_15},
    {"sw_16", sw_16, ref_sw_16},
    {"rg_17", rg_17, ref_rg_17},
    {"st_18", st_18, ref_st_18},
    {"rg_19", rg_19, ref_rg_19},
    {"sw_20", sw_20, ref_sw_20},
    {"st_21", st_21, ref_st_21},
    {"st_22", st_22, ref_st_22},
    {"st_23", st_23, ref_st_23},
    {"st_24", st_24, ref_st_24},
    {"rg_25", rg_25, ref_rg_25},
    {"rg_26", rg_26, ref_rg_26},
    {"rg_27", rg_27, ref_rg_27},
    {"st_28", st_28, ref_st_28},
    {"rg_29", rg_29, ref_rg_29},
    {"st_30", st_30, ref_st_30},
    {"sw_31", sw_31, ref_sw_31},
    {"sw_32", sw_32, ref_sw_32},
    {"st_33", st_33, ref_st_33},
    {"rg_34", rg_34, ref_rg_34},
    {"st_35", st_35, ref_st_35},
    {"sw_36", sw_36, ref_sw_36},
    {"st_37", st_37, ref_st_37},
    {"sw_38", sw_38, ref_sw_38},
    {"sw_39", sw_39, ref_sw_39},
    {"st_40", st_40, ref_st_40},
    {"sw_41", sw_41, ref_sw_41},
    {"sw_42", sw_42, ref_sw_42},
    {"rg_43", rg_43, ref_rg_43},
    {"rg_44", rg_44, ref_rg_44},
    {"rg_45", rg_45, ref_rg_45},
    {"sw_46", sw_46, ref_sw_46},
    {"rg_47", rg_47, ref_rg_47},
    {"st_48", st_48, ref_st_48},
    {"st_49", st_49, ref_st_49},
    {"sw_50", sw_50, ref_sw_50},
    {"rg_51", rg_51, ref_rg_51},
    {"sw_52", sw_52, ref_sw_52},
    {"st_53", st_53, ref_st_53},
    {"rg_54", rg_54, ref_rg_54},
    {"st_55", st_55, ref_st_55},
    {"st_56", st_56, ref_st_56},
    {"st_57", st_57, ref_st_57},
    {"sw_58", sw_58, ref_sw_58},
    {"st_59", st_59, ref_st_59},
    {"rg_60", rg_60, ref_rg_60},
    {"st_61", st_61, ref_st_61},
    {"sw_62", sw_62, ref_sw_62},
    {"sw_63", sw_63, ref_sw_63},
    {"sw_64", sw_64, ref_sw_64},
    {"rg_65", rg_65, ref_rg_65},
    {"rg_66", rg_66, ref_rg_66},
    {"st_67", st_67, ref_st_67},
    {"st_68", st_68, ref_st_68},
    {"rg_69", rg_69, ref_rg_69},
    {"rg_70", rg_70, ref_rg_70},
    {"sw_71", sw_71, ref_sw_71},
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
    printf("loop_forms: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
