/* Reference loops and checks of mixed_int.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#define LD(w, p, i) ({ uint##w##_t v_; memcpy(&v_, (const char *)(p) + (i) * (w / 8), w / 8); v_; })
#define ST(w, p, i, x) do { uint##w##_t v_ = (uint##w##_t)(x); memcpy((char *)(p) + (i) * (w / 8), &v_, w / 8); } while (0)
int64_t mix_0(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_0(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 1 * i + 5));
        uint32_t v2 = (uint32_t)(LD(32, b, i + 0));
        uint32_t v3 = (uint32_t)((int8_t)v1);
        uint8_t v4 = (uint8_t)((uint64_t)v1 << 5);
        uint32_t v5 = (uint32_t)((uint64_t)v3 + v3);
        int v6 = ((int32_t)v5 > (int32_t)(uint32_t)1073741824ll);
        uint32_t v7 = (uint32_t)(v6 ? k32 : v5);
        uint8_t v8 = (uint8_t)((uint64_t)k8 << 6);
        uint8_t v9 = (uint8_t)((uint64_t)v8 ^ v8);
        uint32_t v10 = (uint32_t)((uint64_t)v3 ^ v7);
        uint8_t v11 = (uint8_t)(-(uint64_t)v8);
        uint32_t v12 = (uint32_t)((int32_t)v5 >> 29);
        ST(32, d, i, v12);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_1(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_1(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint16_t r0 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 4 * i + 7));
        uint8_t v2 = (uint8_t)(LD(8, a, 4 * i + 5));
        uint8_t v3 = (uint8_t)(LD(8, a, 4 * i + 8));
        uint8_t v4 = (uint8_t)(LD(8, a, 4 * i + 6));
        uint16_t v5 = (uint16_t)((int8_t)v1);
        uint16_t v6 = (uint16_t)(v2);
        uint16_t v7 = (uint16_t)((int8_t)v3);
        uint16_t v8 = (uint16_t)(v4);
        uint8_t v9 = (uint8_t)((uint64_t)v3 << 0);
        int v10 = ((uint16_t)v7 != (uint16_t)v5);
        uint16_t v11 = (uint16_t)(v10 ? v5 : v7);
        uint16_t v12 = (uint16_t)((int16_t)v7 >> 14);
        uint8_t v13 = (uint8_t)((uint64_t)v4 | v2);
        uint16_t v14 = (uint16_t)((uint64_t)v6 + (uint16_t)100ll);
        r0 = (uint16_t)v14 < (uint16_t)r0 ? v14 : r0;
        ST(16, d, i, v14);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_2(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_2(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint64_t r0 = (uint64_t)k64;
    uint64_t r1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 3 * i + 0));
        uint32_t v2 = (uint32_t)(LD(32, a, 3 * i + 1));
        uint32_t v3 = (uint32_t)(LD(32, a, 3 * i + 2));
        uint64_t v4 = (uint64_t)(v1);
        uint64_t v5 = (uint64_t)(v2);
        uint64_t v6 = (uint64_t)(v3);
        int v7 = ((int64_t)v4 <= (int64_t)v5);
        uint64_t v8 = (uint64_t)(v7 ? v5 : v4);
        uint64_t v9 = (uint64_t)(v8 >> 48);
        uint64_t v10 = (uint64_t)((uint64_t)v8 - v8);
        r0 = (int64_t)v10 > (int64_t)r0 ? v10 : r0;
        r1 = (uint64_t)v10 > (uint64_t)r1 ? v10 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_3(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_3(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 1 * i + 1));
        uint8_t v2 = (uint8_t)(LD(8, b, i + -1));
        uint32_t v3 = (uint32_t)(v1);
        uint32_t v4 = (uint32_t)(v2);
        int v5 = ((uint32_t)v3 == (uint32_t)v3);
        uint32_t v6 = (uint32_t)(v5 ? v4 : v4);
        int v7 = ((uint32_t)v6 == (uint32_t)k32);
        uint32_t v8 = (uint32_t)(v7 ? k32 : v6);
        int v9 = ((uint32_t)v8 != (uint32_t)v4);
        uint32_t v10 = (uint32_t)(v9 ? v8 : v4);
        uint32_t v11 = (uint32_t)((uint64_t)v3 + k32);
        uint32_t v12 = (uint32_t)((uint64_t)v4 & v8);
        ST(8, d, i, v2);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_4(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_4(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 3 * i + 0));
        uint32_t v2 = (uint32_t)(LD(32, a, 3 * i + 2));
        uint32_t v3 = (uint32_t)(LD(32, a, 3 * i + 1));
        uint32_t v4 = (uint32_t)(LD(32, b, i + 0));
        int v5 = ((uint32_t)v1 > (uint32_t)v1);
        uint32_t v6 = (uint32_t)(v5 ? v1 : v1);
        ST(32, d, i, v6);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_5(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_5(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 1 * i + 0));
        uint16_t v2 = (uint16_t)(LD(16, b, i + -1));
        uint32_t v3 = (uint32_t)((int16_t)v1);
        uint32_t v4 = (uint32_t)((int32_t)v3 >> 2);
        uint32_t v5 = (uint32_t)((uint64_t)v3 & v3);
        int v6 = ((int32_t)v4 > (int32_t)v3);
        uint32_t v7 = (uint32_t)(v6 ? v4 : v3);
        uint32_t v8 = (uint32_t)((uint64_t)k32 - v5);
        uint32_t v9 = (uint32_t)((uint64_t)v4 * (uint32_t)77ll);
        int v10 = ((int32_t)v3 >= (int32_t)v4);
        uint32_t v11 = (uint32_t)(v10 ? v3 : v4);
        uint16_t v12 = (uint16_t)((int16_t)v2 >> 5);
        uint16_t v13 = (uint16_t)((uint64_t)v2 ^ k16);
        uint16_t v14 = (uint16_t)(v11);
        ST(16, d, i, v14);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_6(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_6(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 3 * i + 1));
        uint16_t v2 = (uint16_t)(LD(16, a, 3 * i + 0));
        uint16_t v3 = (uint16_t)(LD(16, a, 3 * i + 2));
        uint16_t v4 = (uint16_t)(LD(16, b, i + 3));
        uint32_t v5 = (uint32_t)(v1);
        uint32_t v6 = (uint32_t)((int16_t)v4);
        uint16_t v7 = (uint16_t)(v3 >> 5);
        uint32_t v8 = (uint32_t)((uint64_t)v6 - v6);
        int v9 = ((int32_t)v8 < (int32_t)v8);
        uint32_t v10 = (uint32_t)(v9 ? v8 : v8);
        uint16_t v11 = (uint16_t)((uint64_t)v1 << 8);
        uint32_t v12 = (uint32_t)(~(uint64_t)v6);
        r0 = (uint32_t)v12 < (uint32_t)r0 ? v12 : r0;
        r1 = (int32_t)v12 < (int32_t)r1 ? v12 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_7(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_7(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 1 * i + 0));
        uint16_t v2 = (uint16_t)(LD(16, b, i + 1));
        uint32_t v3 = (uint32_t)((int16_t)v2);
        int v4 = ((uint32_t)v3 < (uint32_t)v3);
        uint32_t v5 = (uint32_t)(v4 ? v3 : v3);
        uint32_t v6 = (uint32_t)((uint64_t)v3 + (uint32_t)-1ll);
        uint32_t v7 = (uint32_t)((int32_t)v5 >> 23);
        uint16_t v8 = (uint16_t)((int16_t)v2 >> 14);
        uint32_t v9 = (uint32_t)(v7 >> 24);
        int v10 = ((uint32_t)v9 != (uint32_t)v7);
        uint32_t v11 = (uint32_t)(v10 ? v6 : v7);
        uint32_t v12 = (uint32_t)((uint64_t)v7 ^ v7);
        uint32_t v13 = (uint32_t)((uint64_t)v11 + (uint32_t)7ll);
        r0 = (uint32_t)(r0 + v13);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_8(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_8(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint64_t r0 = (uint64_t)k64;
    uint64_t r1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 1 * i + 5));
        uint64_t v2 = (uint64_t)((int32_t)v1);
        uint16_t v3 = (uint16_t)((uint64_t)k16 * (uint16_t)-11255ll);
        uint64_t v4 = (uint64_t)((uint64_t)v2 & v2);
        uint64_t v5 = (uint64_t)((uint64_t)v4 + v2);
        uint64_t v6 = (uint64_t)(v5 >> 29);
        r0 = (uint64_t)v6 > (uint64_t)r0 ? v6 : r0;
        r1 = (int64_t)v6 > (int64_t)r1 ? v6 : r1;
        ST(64, d, i, v6);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_9(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_9(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 3 * i + 3));
        uint16_t v2 = (uint16_t)(LD(16, a, 3 * i + 2));
        uint16_t v3 = (uint16_t)(LD(16, a, 3 * i + 1));
        uint32_t v4 = (uint32_t)((int16_t)v2);
        uint32_t v5 = (uint32_t)(v3);
        uint32_t v6 = (uint32_t)((int32_t)v4 >> 28);
        int v7 = ((uint32_t)v6 < (uint32_t)v6);
        uint32_t v8 = (uint32_t)(v7 ? v6 : v6);
        int v9 = ((uint32_t)v4 != (uint32_t)(uint32_t)-1998390573ll);
        uint32_t v10 = (uint32_t)(v9 ? (uint32_t)-1998390573ll : v4);
        uint32_t v11 = (uint32_t)((uint64_t)v8 & v5);
        int v12 = ((uint32_t)v10 < (uint32_t)v8);
        uint32_t v13 = (uint32_t)(v12 ? v10 : v8);
        uint32_t v14 = (uint32_t)((uint64_t)v13 * v13);
        uint32_t v15 = (uint32_t)((uint64_t)v4 * v10);
        uint32_t v16 = (uint32_t)((uint64_t)v4 - (uint32_t)77ll);
        ST(32, d, i, v16);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_10(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_10(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 2 * i + 1));
        uint32_t v2 = (uint32_t)(LD(32, a, 2 * i + 2));
        uint32_t v3 = (uint32_t)((uint64_t)v2 - (uint32_t)77ll);
        uint32_t v4 = (uint32_t)(-(uint64_t)v1);
        int v5 = ((int32_t)v4 <= (int32_t)v1);
        uint32_t v6 = (uint32_t)(v5 ? v4 : v1);
        uint16_t v7 = (uint16_t)(v6);
        ST(16, d, i, v7);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_11(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_11(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 3));
        uint32_t v4 = (uint32_t)(v1);
        uint32_t v5 = (uint32_t)(v2);
        uint32_t v6 = (uint32_t)(v3);
        uint32_t v7 = (uint32_t)((uint64_t)v6 << 28);
        uint32_t v8 = (uint32_t)(~(uint64_t)v7);
        uint32_t v9 = (uint32_t)((uint64_t)v6 ^ (uint32_t)-1ll);
        uint32_t v10 = (uint32_t)((uint64_t)v8 - v8);
        uint32_t v11 = (uint32_t)((uint64_t)v10 - v4);
        r0 = (uint32_t)v11 < (uint32_t)r0 ? v11 : r0;
        r1 = (int32_t)v11 > (int32_t)r1 ? v11 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_12(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_12(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 3));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint32_t v4 = (uint32_t)(v1);
        uint32_t v5 = (uint32_t)(v2);
        uint32_t v6 = (uint32_t)(v3);
        uint32_t v7 = (uint32_t)((uint64_t)v4 << 8);
        int v8 = ((int32_t)v6 > (int32_t)v5);
        uint32_t v9 = (uint32_t)(v8 ? v5 : v6);
        int v10 = ((int32_t)v5 < (int32_t)v7);
        uint32_t v11 = (uint32_t)(v10 ? v6 : v5);
        uint32_t v12 = (uint32_t)((uint64_t)v9 - k32);
        int v13 = ((uint32_t)v4 <= (uint32_t)v7);
        uint32_t v14 = (uint32_t)(v13 ? v4 : v7);
        uint8_t v15 = (uint8_t)((uint64_t)v3 - (uint8_t)1ll);
        uint32_t v16 = (uint32_t)(v14 >> 8);
        uint32_t v17 = (uint32_t)((uint64_t)v4 << 5);
        r0 = (int32_t)v17 > (int32_t)r0 ? v17 : r0;
        r1 = (uint32_t)v17 < (uint32_t)r1 ? v17 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_13(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_13(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 3 * i + 0));
        uint16_t v2 = (uint16_t)(LD(16, a, 3 * i + 2));
        uint16_t v3 = (uint16_t)(LD(16, a, 3 * i + 1));
        uint16_t v4 = (uint16_t)(LD(16, b, i + 1));
        uint32_t v5 = (uint32_t)(v1);
        uint32_t v6 = (uint32_t)((int16_t)v2);
        uint32_t v7 = (uint32_t)(v3);
        int v8 = ((uint32_t)v6 > (uint32_t)v6);
        uint32_t v9 = (uint32_t)(v8 ? v6 : v6);
        uint16_t v10 = (uint16_t)(-(uint64_t)v2);
        uint32_t v11 = (uint32_t)((uint64_t)v5 + v6);
        uint32_t v12 = (uint32_t)((uint64_t)k32 ^ v9);
        int v13 = ((int32_t)k32 > (int32_t)v9);
        uint32_t v14 = (uint32_t)(v13 ? k32 : v9);
        int v15 = ((uint32_t)v5 >= (uint32_t)k32);
        uint32_t v16 = (uint32_t)(v15 ? v5 : k32);
        uint32_t v17 = (uint32_t)((int32_t)v7 >> 10);
        uint16_t v18 = (uint16_t)(~(uint64_t)v1);
        r0 = (uint32_t)(r0 + v17);
        r1 = (uint32_t)v17 > (uint32_t)r1 ? v17 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
        (void)v18;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_14(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_14(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 4 * i + 8));
        uint16_t v2 = (uint16_t)(LD(16, a, 4 * i + 5));
        uint16_t v3 = (uint16_t)(LD(16, a, 4 * i + 6));
        uint16_t v4 = (uint16_t)(LD(16, a, 4 * i + 7));
        uint32_t v5 = (uint32_t)(LD(32, b, i + 0));
        uint32_t v6 = (uint32_t)(v1);
        uint32_t v7 = (uint32_t)(v3);
        uint32_t v8 = (uint32_t)(v4);
        uint32_t v9 = (uint32_t)((uint64_t)v8 - v7);
        uint32_t v10 = (uint32_t)((uint64_t)v6 - v9);
        uint32_t v11 = (uint32_t)((uint64_t)v10 ^ v6);
        uint16_t v12 = (uint16_t)((uint64_t)v2 - v2);
        uint32_t v13 = (uint32_t)(v6 >> 19);
        ST(16, d, i, v12);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_15(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_15(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 3));
        uint32_t v4 = (uint32_t)((int8_t)v1);
        uint32_t v5 = (uint32_t)((int8_t)v2);
        uint32_t v6 = (uint32_t)(v3);
        uint32_t v7 = (uint32_t)((uint64_t)v4 | v4);
        r0 = (int32_t)v7 < (int32_t)r0 ? v7 : r0;
        uint8_t v8 = (uint8_t)(v7);
        ST(8, d, i, v8);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_16(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_16(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 0));
        uint8_t v4 = (uint8_t)(LD(8, b, i + 0));
        uint32_t v5 = (uint32_t)(v1);
        uint32_t v6 = (uint32_t)(v2);
        uint32_t v7 = (uint32_t)(v3);
        uint32_t v8 = (uint32_t)(v4);
        int v9 = ((int32_t)v6 <= (int32_t)v5);
        uint32_t v10 = (uint32_t)(v9 ? v5 : v7);
        uint32_t v11 = (uint32_t)((uint64_t)v5 * v5);
        uint32_t v12 = (uint32_t)(v6 >> 13);
        uint32_t v13 = (uint32_t)((uint64_t)v6 * (uint32_t)5ll);
        uint32_t v14 = (uint32_t)((uint64_t)v5 * v5);
        uint8_t v15 = (uint8_t)(~(uint64_t)k8);
        int v16 = ((int32_t)v13 < (int32_t)v13);
        uint32_t v17 = (uint32_t)(v16 ? v13 : v13);
        uint32_t v18 = (uint32_t)(v11 >> 22);
        r0 = (uint32_t)v18 > (uint32_t)r0 ? v18 : r0;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
        (void)v18;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_17(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_17(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 3));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint8_t v4 = (uint8_t)(LD(8, b, i + -1));
        uint32_t v5 = (uint32_t)(v1);
        uint32_t v6 = (uint32_t)(v2);
        uint32_t v7 = (uint32_t)(v3);
        uint32_t v8 = (uint32_t)(v4);
        int v9 = ((uint8_t)v2 == (uint8_t)v1);
        uint8_t v10 = (uint8_t)(v9 ? v2 : v1);
        int v11 = ((uint32_t)v5 <= (uint32_t)v6);
        uint32_t v12 = (uint32_t)(v11 ? v6 : v7);
        uint32_t v13 = (uint32_t)(v8 >> 28);
        uint32_t v14 = (uint32_t)(v13 >> 4);
        int v15 = ((uint8_t)v3 == (uint8_t)k8);
        uint32_t v16 = (uint32_t)(v15 ? v8 : (uint32_t)1ll);
        uint8_t v17 = (uint8_t)(v16);
        ST(8, d, i, v17);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_18(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_18(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 1 * i + 0));
        uint32_t v2 = (uint32_t)(LD(32, b, i + 0));
        uint8_t v3 = (uint8_t)((uint64_t)k8 * (uint8_t)5ll);
        uint32_t v4 = (uint32_t)((uint64_t)k32 - v2);
        uint32_t v5 = (uint32_t)((int32_t)v4 >> 1);
        uint8_t v6 = (uint8_t)(v5);
        ST(8, d, i, v6);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_19(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_19(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (uint64_t)(LD(64, a, 4 * i + 6));
        uint64_t v2 = (uint64_t)(LD(64, a, 4 * i + 5));
        uint64_t v3 = (uint64_t)(LD(64, a, 4 * i + 7));
        uint64_t v4 = (uint64_t)(LD(64, a, 4 * i + 8));
        int v5 = ((uint64_t)v3 != (uint64_t)v3);
        uint64_t v6 = (uint64_t)(v5 ? v3 : v3);
        uint64_t v7 = (uint64_t)((uint64_t)v6 + v2);
        ST(64, d, i, v7);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_20(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_20(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 2 * i + 1));
        uint16_t v2 = (uint16_t)(LD(16, a, 2 * i + 0));
        uint32_t v3 = (uint32_t)(v1);
        uint32_t v4 = (uint32_t)(v2);
        int v5 = ((uint32_t)k32 > (uint32_t)v4);
        uint16_t v6 = (uint16_t)(v5 ? v2 : v1);
        uint32_t v7 = (uint32_t)((uint64_t)v4 + (uint32_t)2ll);
        uint32_t v8 = (uint32_t)((uint64_t)v7 + k32);
        r0 = (uint32_t)v8 > (uint32_t)r0 ? v8 : r0;
        ST(32, d, i, v8);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_21(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_21(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 3));
        uint32_t v4 = (uint32_t)(v1);
        uint32_t v5 = (uint32_t)(v3);
        uint32_t v6 = (uint32_t)((uint64_t)v4 - (uint32_t)127ll);
        uint32_t v7 = (uint32_t)(k32 >> 31);
        int v8 = ((int8_t)v2 < (int8_t)k8);
        uint32_t v9 = (uint32_t)(v8 ? v5 : v5);
        r0 = (int32_t)v9 > (int32_t)r0 ? v9 : r0;
        ST(32, d, i, v9);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_22(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_22(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint64_t r0 = (uint64_t)k64;
    uint64_t r1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 1 * i + 0));
        uint64_t v2 = (uint64_t)((int16_t)v1);
        uint16_t v3 = (uint16_t)((uint64_t)v1 * v1);
        uint64_t v4 = (uint64_t)((uint64_t)v2 + v2);
        uint64_t v5 = (uint64_t)((uint64_t)v4 - v2);
        uint64_t v6 = (uint64_t)((int64_t)v4 >> 4);
        uint64_t v7 = (uint64_t)((uint64_t)v6 + v2);
        r0 = (int64_t)v7 < (int64_t)r0 ? v7 : r0;
        r1 = (int64_t)v7 < (int64_t)r1 ? v7 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_23(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_23(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint64_t r0 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 3 * i + 1));
        uint16_t v2 = (uint16_t)(LD(16, a, 3 * i + 3));
        uint16_t v3 = (uint16_t)(LD(16, a, 3 * i + 2));
        uint64_t v4 = (uint64_t)(v1);
        uint64_t v5 = (uint64_t)((int16_t)v2);
        uint64_t v6 = (uint64_t)(v3);
        uint16_t v7 = (uint16_t)((int16_t)v3 >> 5);
        uint16_t v8 = (uint16_t)((uint64_t)v3 | v1);
        uint16_t v9 = (uint16_t)((uint64_t)v2 ^ k16);
        int v10 = ((int64_t)k64 < (int64_t)v5);
        uint64_t v11 = (uint64_t)(v10 ? k64 : v5);
        uint64_t v12 = (uint64_t)(-(uint64_t)v11);
        r0 = (uint64_t)(r0 ^ v12);
        uint16_t v13 = (uint16_t)(v12);
        ST(16, d, i, v13);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_24(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_24(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint16_t r0 = (uint16_t)k64;
    uint16_t r1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 2 * i + 0));
        uint16_t v2 = (uint16_t)(LD(16, a, 2 * i + 1));
        int v3 = ((int16_t)v2 >= (int16_t)k16);
        uint8_t v4 = (uint8_t)(v3 ? (uint8_t)3ll : k8);
        r0 = (uint16_t)v2 > (uint16_t)r0 ? v2 : r0;
        r1 = (int16_t)v2 > (int16_t)r1 ? v2 : r1;
        uint8_t v5 = (uint8_t)(v2);
        ST(8, d, i, v5);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_25(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_25(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint16_t r0 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 5));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 6));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 7));
        uint16_t v4 = (uint16_t)(v1);
        uint16_t v5 = (uint16_t)(v3);
        uint16_t v6 = (uint16_t)((uint64_t)v4 * v5);
        uint8_t v7 = (uint8_t)((int8_t)v2 >> 4);
        uint8_t v8 = (uint8_t)(v3 >> 7);
        uint16_t v9 = (uint16_t)((uint64_t)v6 * v5);
        int v10 = ((uint8_t)v1 < (uint8_t)v1);
        uint8_t v11 = (uint8_t)(v10 ? v1 : v1);
        uint16_t v12 = (uint16_t)((uint64_t)v4 - v6);
        int v13 = ((int16_t)v9 < (int16_t)v5);
        uint8_t v14 = (uint8_t)(v13 ? v3 : (uint8_t)64ll);
        int v15 = ((int8_t)v8 < (int8_t)(uint8_t)5ll);
        uint8_t v16 = (uint8_t)(v15 ? (uint8_t)5ll : v8);
        r0 = (uint16_t)(r0 ^ v12);
        uint8_t v17 = (uint8_t)(v12);
        ST(8, d, i, v17);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_26(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_26(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 3 * i + 5));
        uint32_t v2 = (uint32_t)(LD(32, a, 3 * i + 7));
        uint32_t v3 = (uint32_t)(LD(32, a, 3 * i + 6));
        uint8_t v4 = (uint8_t)(LD(8, b, i + 0));
        int v5 = ((uint32_t)v2 < (uint32_t)k32);
        uint32_t v6 = (uint32_t)(v5 ? v2 : k32);
        uint32_t v7 = (uint32_t)((uint64_t)v2 << 14);
        uint32_t v8 = (uint32_t)(v2 >> 4);
        uint32_t v9 = (uint32_t)((uint64_t)v8 << 0);
        uint32_t v10 = (uint32_t)((uint64_t)v1 & v6);
        uint32_t v11 = (uint32_t)((uint64_t)v7 + k32);
        uint32_t v12 = (uint32_t)((uint64_t)v10 + v8);
        uint32_t v13 = (uint32_t)((uint64_t)v2 + (uint32_t)5ll);
        r0 = (uint32_t)(r0 + v13);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_27(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_27(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 1 * i + 1));
        uint32_t v2 = (uint32_t)((int8_t)v1);
        uint32_t v3 = (uint32_t)(v2 >> 5);
        uint32_t v4 = (uint32_t)(-(uint64_t)v2);
        uint32_t v5 = (uint32_t)((uint64_t)v4 + (uint32_t)3ll);
        r0 = (int32_t)v5 > (int32_t)r0 ? v5 : r0;
        r1 = (int32_t)v5 < (int32_t)r1 ? v5 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_28(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_28(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint64_t r0 = (uint64_t)k64;
    uint64_t r1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 1 * i + 1));
        uint64_t v2 = (uint64_t)((uint64_t)k64 + (uint64_t)9223372036854775807ll);
        uint64_t v3 = (uint64_t)((uint64_t)v2 - v2);
        uint16_t v4 = (uint16_t)((uint64_t)v1 * (uint16_t)3ll);
        uint16_t v5 = (uint16_t)((int16_t)v4 >> 11);
        r0 = (uint64_t)(r0 + v3);
        r1 = (int64_t)v3 > (int64_t)r1 ? v3 : r1;
        ST(64, d, i, v3);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_29(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_29(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 1 * i + 5));
        uint8_t v2 = (uint8_t)(LD(8, b, i + 0));
        uint32_t v3 = (uint32_t)((int8_t)v2);
        uint32_t v4 = (uint32_t)((uint64_t)v3 - v3);
        ST(32, d, i, v4);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_30(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_30(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (uint64_t)(LD(64, a, 4 * i + 2));
        uint64_t v2 = (uint64_t)(LD(64, a, 4 * i + 1));
        uint64_t v3 = (uint64_t)(LD(64, a, 4 * i + 0));
        uint64_t v4 = (uint64_t)(LD(64, a, 4 * i + 3));
        uint32_t v5 = (uint32_t)(LD(32, b, i + -1));
        uint64_t v6 = (uint64_t)(v5);
        uint64_t v7 = (uint64_t)((uint64_t)v2 - v3);
        uint64_t v8 = (uint64_t)(k64 >> 43);
        uint64_t v9 = (uint64_t)((uint64_t)v7 | v7);
        ST(64, d, i, v9);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_31(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_31(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint16_t r0 = (uint16_t)k64;
    uint16_t r1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 1 * i + 1));
        uint8_t v2 = (uint8_t)(LD(8, b, i + -1));
        uint16_t v3 = (uint16_t)((int8_t)v1);
        uint16_t v4 = (uint16_t)((int8_t)v2);
        int v5 = ((int16_t)v3 < (int16_t)v4);
        uint16_t v6 = (uint16_t)(v5 ? v3 : v4);
        uint16_t v7 = (uint16_t)((uint64_t)v6 | v4);
        uint16_t v8 = (uint16_t)((uint64_t)v7 + v4);
        uint8_t v9 = (uint8_t)((uint64_t)v1 - v1);
        uint16_t v10 = (uint16_t)((uint64_t)v8 * v6);
        r0 = (uint16_t)v10 < (uint16_t)r0 ? v10 : r0;
        r1 = (uint16_t)(r1 + v10);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_32(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_32(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 1 * i + 1));
        uint32_t v2 = (uint32_t)(v1);
        uint32_t v3 = (uint32_t)((uint64_t)k32 ^ v2);
        int v4 = ((uint32_t)v3 != (uint32_t)v2);
        uint32_t v5 = (uint32_t)(v4 ? v3 : v2);
        int v6 = ((uint16_t)v1 > (uint16_t)v1);
        uint16_t v7 = (uint16_t)(v6 ? v1 : v1);
        uint32_t v8 = (uint32_t)((uint64_t)v3 | v2);
        uint32_t v9 = (uint32_t)((int32_t)v8 >> 28);
        r0 = (uint32_t)(r0 + v9);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_33(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_33(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint16_t r0 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 0));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint8_t v4 = (uint8_t)(LD(8, b, i + 3));
        uint16_t v5 = (uint16_t)((int8_t)v1);
        uint16_t v6 = (uint16_t)((int8_t)v3);
        uint16_t v7 = (uint16_t)((uint64_t)v6 ^ v6);
        uint16_t v8 = (uint16_t)((uint64_t)v6 + (uint16_t)29ll);
        int v9 = ((int8_t)v4 <= (int8_t)v3);
        uint8_t v10 = (uint8_t)(v9 ? v3 : v4);
        r0 = (uint16_t)v8 < (uint16_t)r0 ? v8 : r0;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_34(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_34(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 0));
        uint32_t v4 = (uint32_t)(v1);
        uint32_t v5 = (uint32_t)((int8_t)v2);
        uint32_t v6 = (uint32_t)((int8_t)v3);
        uint8_t v7 = (uint8_t)((uint64_t)k8 * v2);
        uint8_t v8 = (uint8_t)((uint64_t)v3 * v7);
        uint32_t v9 = (uint32_t)(-(uint64_t)v6);
        uint32_t v10 = (uint32_t)(v5 >> 20);
        uint8_t v11 = (uint8_t)(v7 >> 3);
        uint8_t v12 = (uint8_t)(v10);
        ST(8, d, i, v12);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_35(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_35(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 2 * i + 6));
        uint8_t v2 = (uint8_t)(LD(8, a, 2 * i + 5));
        uint32_t v3 = (uint32_t)(v1);
        uint32_t v4 = (uint32_t)((int8_t)v2);
        uint32_t v5 = (uint32_t)((uint64_t)v4 * (uint32_t)29ll);
        uint32_t v6 = (uint32_t)((uint64_t)v4 ^ v4);
        uint32_t v7 = (uint32_t)((uint64_t)v4 * v3);
        uint8_t v8 = (uint8_t)((uint64_t)v2 << 5);
        uint8_t v9 = (uint8_t)((uint64_t)v1 + v1);
        r0 = (uint32_t)v7 > (uint32_t)r0 ? v7 : r0;
        r1 = (int32_t)v7 < (int32_t)r1 ? v7 : r1;
        uint8_t v10 = (uint8_t)(v7);
        ST(8, d, i, v10);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_36(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_36(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 1 * i + 5));
        uint16_t v2 = (uint16_t)((int8_t)v1);
        uint8_t v3 = (uint8_t)((uint64_t)v1 & v1);
        uint16_t v4 = (uint16_t)((uint64_t)v2 * (uint16_t)2ll);
        uint16_t v5 = (uint16_t)((uint64_t)v4 ^ v4);
        uint16_t v6 = (uint16_t)((uint64_t)v5 << 11);
        uint16_t v7 = (uint16_t)(v4 >> 0);
        ST(16, d, i, v7);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_37(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_37(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 2 * i + 1));
        uint32_t v2 = (uint32_t)(LD(32, a, 2 * i + 0));
        uint32_t v3 = (uint32_t)((uint64_t)v1 + v1);
        int v4 = ((uint32_t)v1 >= (uint32_t)v2);
        uint32_t v5 = (uint32_t)(v4 ? v1 : v2);
        r0 = (uint32_t)v5 < (uint32_t)r0 ? v5 : r0;
        ST(32, d, i, v1);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_38(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_38(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 4 * i + 6));
        uint16_t v2 = (uint16_t)(LD(16, a, 4 * i + 8));
        uint16_t v3 = (uint16_t)(LD(16, a, 4 * i + 7));
        uint16_t v4 = (uint16_t)(LD(16, a, 4 * i + 5));
        uint32_t v5 = (uint32_t)(v1);
        uint32_t v6 = (uint32_t)((int16_t)v3);
        uint32_t v7 = (uint32_t)(v6 >> 1);
        uint32_t v8 = (uint32_t)((uint64_t)v7 - v7);
        uint32_t v9 = (uint32_t)((uint64_t)v5 << 7);
        uint16_t v10 = (uint16_t)(v9);
        ST(16, d, i, v10);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_39(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_39(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 4 * i + 1));
        uint8_t v2 = (uint8_t)(LD(8, a, 4 * i + 2));
        uint8_t v3 = (uint8_t)(LD(8, a, 4 * i + 4));
        uint8_t v4 = (uint8_t)(LD(8, a, 4 * i + 3));
        uint32_t v5 = (uint32_t)(v1);
        uint32_t v6 = (uint32_t)(v2);
        uint32_t v7 = (uint32_t)(v3);
        uint32_t v8 = (uint32_t)(v4);
        uint8_t v9 = (uint8_t)((uint64_t)k8 + k8);
        uint8_t v10 = (uint8_t)((uint64_t)v2 + (uint8_t)5ll);
        uint32_t v11 = (uint32_t)((uint64_t)v6 * v6);
        uint8_t v12 = (uint8_t)((uint64_t)v9 | v3);
        int v13 = ((int32_t)v6 >= (int32_t)v5);
        uint8_t v14 = (uint8_t)(v13 ? v3 : (uint8_t)-1ll);
        uint32_t v15 = (uint32_t)((uint64_t)v8 + v11);
        uint8_t v16 = (uint8_t)(v1 >> 6);
        uint32_t v17 = (uint32_t)((uint64_t)v15 | v11);
        ST(32, d, i, v17);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_40(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_40(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 4 * i + 1));
        uint8_t v2 = (uint8_t)(LD(8, a, 4 * i + 0));
        uint8_t v3 = (uint8_t)(LD(8, a, 4 * i + 3));
        uint8_t v4 = (uint8_t)(LD(8, a, 4 * i + 2));
        uint16_t v5 = (uint16_t)(v1);
        uint16_t v6 = (uint16_t)(v2);
        uint16_t v7 = (uint16_t)(v3);
        uint16_t v8 = (uint16_t)(v4);
        uint8_t v9 = (uint8_t)((uint64_t)v4 - v1);
        uint16_t v10 = (uint16_t)((uint64_t)k16 << 1);
        int v11 = ((uint16_t)v7 >= (uint16_t)v10);
        uint16_t v12 = (uint16_t)(v11 ? v10 : k16);
        ST(16, d, i, v12);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_41(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_41(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 1 * i + 1));
        int v2 = ((int32_t)k32 > (int32_t)v1);
        uint32_t v3 = (uint32_t)(v2 ? v1 : k32);
        uint32_t v4 = (uint32_t)((uint64_t)v3 & v1);
        uint32_t v5 = (uint32_t)((uint64_t)v3 << 29);
        uint32_t v6 = (uint32_t)((uint64_t)v3 & v4);
        int v7 = ((int32_t)v4 < (int32_t)v1);
        uint32_t v8 = (uint32_t)(v7 ? v1 : v4);
        uint16_t v9 = (uint16_t)(k16 >> 0);
        uint32_t v10 = (uint32_t)(v8 >> 30);
        uint32_t v11 = (uint32_t)((uint64_t)v10 - v6);
        r0 = (uint32_t)(r0 + v11);
        r1 = (uint32_t)v11 > (uint32_t)r1 ? v11 : r1;
        uint16_t v12 = (uint16_t)(v11);
        ST(16, d, i, v12);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_42(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_42(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint64_t r0 = (uint64_t)k64;
    uint64_t r1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (uint64_t)(LD(64, a, 4 * i + 2));
        uint64_t v2 = (uint64_t)(LD(64, a, 4 * i + 0));
        uint64_t v3 = (uint64_t)(LD(64, a, 4 * i + 1));
        uint64_t v4 = (uint64_t)(LD(64, a, 4 * i + 3));
        int v5 = ((int64_t)v1 <= (int64_t)v3);
        uint64_t v6 = (uint64_t)(v5 ? v1 : v3);
        uint64_t v7 = (uint64_t)((uint64_t)v4 & (uint64_t)3ll);
        int v8 = ((int64_t)v4 <= (int64_t)(uint64_t)3ll);
        uint64_t v9 = (uint64_t)(v8 ? v4 : (uint64_t)3ll);
        uint64_t v10 = (uint64_t)((uint64_t)v6 & v9);
        r0 = (int64_t)v10 < (int64_t)r0 ? v10 : r0;
        r1 = (uint64_t)v10 > (uint64_t)r1 ? v10 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_43(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_43(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 3 * i + 7));
        uint32_t v2 = (uint32_t)(LD(32, a, 3 * i + 5));
        uint32_t v3 = (uint32_t)(LD(32, a, 3 * i + 6));
        uint32_t v4 = (uint32_t)((uint64_t)v3 * v3);
        r0 = (int32_t)v4 < (int32_t)r0 ? v4 : r0;
        uint16_t v5 = (uint16_t)(v4);
        ST(16, d, i, v5);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_44(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_44(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 3 * i + 2));
        uint16_t v2 = (uint16_t)(LD(16, a, 3 * i + 0));
        uint16_t v3 = (uint16_t)(LD(16, a, 3 * i + 1));
        uint32_t v4 = (uint32_t)(LD(32, b, i + 0));
        uint32_t v5 = (uint32_t)((int16_t)v1);
        uint32_t v6 = (uint32_t)(v2);
        uint32_t v7 = (uint32_t)(v3);
        int v8 = ((uint32_t)v4 <= (uint32_t)v5);
        uint32_t v9 = (uint32_t)(v8 ? v5 : v4);
        uint32_t v10 = (uint32_t)((uint64_t)v9 * (uint32_t)127ll);
        uint16_t v11 = (uint16_t)((uint64_t)v3 * v2);
        uint16_t v12 = (uint16_t)((uint64_t)v1 * v11);
        uint16_t v13 = (uint16_t)((uint64_t)v12 * v12);
        uint16_t v14 = (uint16_t)(v10);
        ST(16, d, i, v14);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_45(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_45(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 4 * i + 3));
        uint32_t v2 = (uint32_t)(LD(32, a, 4 * i + 1));
        uint32_t v3 = (uint32_t)(LD(32, a, 4 * i + 2));
        uint32_t v4 = (uint32_t)(LD(32, a, 4 * i + 4));
        uint32_t v5 = (uint32_t)((uint64_t)v3 * v4);
        int v6 = ((uint32_t)v1 <= (uint32_t)v2);
        uint32_t v7 = (uint32_t)(v6 ? v1 : v2);
        int v8 = ((uint16_t)k16 >= (uint16_t)k16);
        uint16_t v9 = (uint16_t)(v8 ? k16 : k16);
        r0 = (uint32_t)(r0 ^ v7);
        r1 = (uint32_t)v7 < (uint32_t)r1 ? v7 : r1;
        uint16_t v10 = (uint16_t)(v7);
        ST(16, d, i, v10);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_46(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_46(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 2 * i + 1));
        uint32_t v2 = (uint32_t)(LD(32, a, 2 * i + 2));
        uint16_t v3 = (uint16_t)(LD(16, b, i + -1));
        uint32_t v4 = (uint32_t)(v1 >> 22);
        uint32_t v5 = (uint32_t)((uint64_t)k32 ^ v2);
        uint32_t v6 = (uint32_t)((int32_t)v2 >> 28);
        uint16_t v7 = (uint16_t)(v3 >> 1);
        int v8 = ((int16_t)v3 >= (int16_t)v7);
        uint32_t v9 = (uint32_t)(v8 ? v6 : v4);
        uint32_t v10 = (uint32_t)(-(uint64_t)v1);
        uint32_t v11 = (uint32_t)(v1 >> 1);
        uint32_t v12 = (uint32_t)(v2 >> 27);
        uint16_t v13 = (uint16_t)(v12);
        ST(16, d, i, v13);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_47(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_47(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 4 * i + 1));
        uint32_t v2 = (uint32_t)(LD(32, a, 4 * i + 0));
        uint32_t v3 = (uint32_t)(LD(32, a, 4 * i + 2));
        uint32_t v4 = (uint32_t)(LD(32, a, 4 * i + 3));
        uint64_t v5 = (uint64_t)(v1);
        uint64_t v6 = (uint64_t)(v2);
        uint64_t v7 = (uint64_t)(v3);
        uint64_t v8 = (uint64_t)(v4);
        int v9 = ((uint64_t)v8 < (uint64_t)(uint64_t)255ll);
        uint64_t v10 = (uint64_t)(v9 ? (uint64_t)127ll : v5);
        uint64_t v11 = (uint64_t)((uint64_t)v6 - k64);
        int v12 = ((int64_t)v5 < (int64_t)v5);
        uint64_t v13 = (uint64_t)(v12 ? v5 : v5);
        int v14 = ((int64_t)v11 < (int64_t)v5);
        uint64_t v15 = (uint64_t)(v14 ? v5 : v11);
        uint64_t v16 = (uint64_t)(-(uint64_t)v10);
        uint32_t v17 = (uint32_t)(v16);
        ST(32, d, i, v17);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_48(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_48(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint16_t r0 = (uint16_t)k64;
    uint16_t r1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 4 * i + 2));
        uint8_t v2 = (uint8_t)(LD(8, a, 4 * i + 1));
        uint8_t v3 = (uint8_t)(LD(8, a, 4 * i + 3));
        uint8_t v4 = (uint8_t)(LD(8, a, 4 * i + 4));
        uint16_t v5 = (uint16_t)(LD(16, b, i + 0));
        uint16_t v6 = (uint16_t)(v1);
        uint16_t v7 = (uint16_t)(v2);
        uint16_t v8 = (uint16_t)(v3);
        uint16_t v9 = (uint16_t)(v4);
        uint16_t v10 = (uint16_t)((uint64_t)v5 | v9);
        uint16_t v11 = (uint16_t)((uint64_t)v10 | v7);
        int v12 = ((uint16_t)k16 < (uint16_t)k16);
        uint16_t v13 = (uint16_t)(v12 ? k16 : k16);
        uint16_t v14 = (uint16_t)((int16_t)v10 >> 11);
        uint16_t v15 = (uint16_t)((uint64_t)v13 + (uint16_t)-2ll);
        uint16_t v16 = (uint16_t)(v8 >> 11);
        int v17 = ((uint16_t)v9 <= (uint16_t)v15);
        uint16_t v18 = (uint16_t)(v17 ? v11 : v13);
        uint16_t v19 = (uint16_t)(-(uint64_t)v14);
        r0 = (int16_t)v19 > (int16_t)r0 ? v19 : r0;
        r1 = (uint16_t)v19 < (uint16_t)r1 ? v19 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
        (void)v18;
        (void)v19;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_49(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_49(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 1 * i + 0));
        uint32_t v2 = (uint32_t)(v1);
        uint32_t v3 = (uint32_t)((uint64_t)v2 | v2);
        uint32_t v4 = (uint32_t)((uint64_t)v3 ^ v3);
        uint32_t v5 = (uint32_t)((uint64_t)v4 * (uint32_t)127ll);
        uint32_t v6 = (uint32_t)((uint64_t)v2 & (uint32_t)2ll);
        uint32_t v7 = (uint32_t)((uint64_t)v2 ^ v2);
        int v8 = ((int32_t)v6 >= (int32_t)v5);
        uint32_t v9 = (uint32_t)(v8 ? v5 : v6);
        uint8_t v10 = (uint8_t)((uint64_t)v1 | (uint8_t)5ll);
        uint32_t v11 = (uint32_t)((uint64_t)v9 | (uint32_t)255ll);
        uint8_t v12 = (uint8_t)(v11);
        ST(8, d, i, v12);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_50(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_50(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint64_t r0 = (uint64_t)k64;
    uint64_t r1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 3 * i + 2));
        uint32_t v2 = (uint32_t)(LD(32, a, 3 * i + 1));
        uint32_t v3 = (uint32_t)(LD(32, a, 3 * i + 3));
        uint64_t v4 = (uint64_t)(v1);
        uint64_t v5 = (uint64_t)((int32_t)v2);
        int v6 = ((uint64_t)v5 < (uint64_t)v4);
        uint64_t v7 = (uint64_t)(v6 ? v5 : (uint64_t)2ll);
        uint64_t v8 = (uint64_t)((uint64_t)v7 << 38);
        uint32_t v9 = (uint32_t)((uint64_t)v3 * v1);
        uint32_t v10 = (uint32_t)(v2 >> 26);
        uint64_t v11 = (uint64_t)(-(uint64_t)v7);
        int v12 = ((uint64_t)v7 < (uint64_t)v5);
        uint64_t v13 = (uint64_t)(v12 ? v5 : k64);
        uint64_t v14 = (uint64_t)((uint64_t)v7 + v13);
        uint64_t v15 = (uint64_t)((uint64_t)v13 + v4);
        r0 = (uint64_t)v15 < (uint64_t)r0 ? v15 : r0;
        r1 = (int64_t)v15 > (int64_t)r1 ? v15 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_51(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_51(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    uint32_t r1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 4 * i + 1));
        uint32_t v2 = (uint32_t)(LD(32, a, 4 * i + 3));
        uint32_t v3 = (uint32_t)(LD(32, a, 4 * i + 4));
        uint32_t v4 = (uint32_t)(LD(32, a, 4 * i + 2));
        uint16_t v5 = (uint16_t)(LD(16, b, i + 3));
        uint32_t v6 = (uint32_t)((int16_t)v5);
        uint32_t v7 = (uint32_t)((uint64_t)v4 ^ k32);
        r0 = (uint32_t)v7 < (uint32_t)r0 ? v7 : r0;
        r1 = (uint32_t)v7 < (uint32_t)r1 ? v7 : r1;
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_52(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_52(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 3 * i + 5));
        uint16_t v2 = (uint16_t)(LD(16, a, 3 * i + 6));
        uint16_t v3 = (uint16_t)(LD(16, a, 3 * i + 7));
        uint16_t v4 = (uint16_t)(LD(16, b, i + 0));
        uint32_t v5 = (uint32_t)((int16_t)v2);
        uint32_t v6 = (uint32_t)(v3);
        uint32_t v7 = (uint32_t)(v4);
        uint32_t v8 = (uint32_t)((uint64_t)v5 ^ (uint32_t)5ll);
        uint32_t v9 = (uint32_t)((uint64_t)v6 << 8);
        int v10 = ((int32_t)v5 < (int32_t)v6);
        uint16_t v11 = (uint16_t)(v10 ? v2 : v3);
        uint32_t v12 = (uint32_t)((uint64_t)v6 + v6);
        uint16_t v13 = (uint16_t)((uint64_t)v4 * v1);
        int v14 = ((int32_t)v12 > (int32_t)(uint32_t)-128ll);
        uint32_t v15 = (uint32_t)(v14 ? v12 : (uint32_t)-128ll);
        uint16_t v16 = (uint16_t)((uint64_t)v11 * v2);
        int v17 = ((uint32_t)v8 == (uint32_t)v8);
        uint32_t v18 = (uint32_t)(v17 ? v8 : v8);
        ST(16, d, i, v16);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
        (void)v18;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_53(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_53(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 3 * i + 1));
        uint8_t v2 = (uint8_t)(LD(8, a, 3 * i + 2));
        uint8_t v3 = (uint8_t)(LD(8, a, 3 * i + 3));
        uint8_t v4 = (uint8_t)(LD(8, b, i + 3));
        uint32_t v5 = (uint32_t)((int8_t)v1);
        uint32_t v6 = (uint32_t)(v2);
        uint32_t v7 = (uint32_t)(v3);
        uint32_t v8 = (uint32_t)((int8_t)v4);
        uint32_t v9 = (uint32_t)((int32_t)v5 >> 19);
        uint32_t v10 = (uint32_t)((uint64_t)v8 * v5);
        uint32_t v11 = (uint32_t)((uint64_t)v9 << 0);
        uint32_t v12 = (uint32_t)(v11 >> 9);
        int v13 = ((uint32_t)v6 <= (uint32_t)v6);
        uint32_t v14 = (uint32_t)(v13 ? v6 : v6);
        int v15 = ((uint32_t)k32 < (uint32_t)v10);
        uint8_t v16 = (uint8_t)(v15 ? (uint8_t)77ll : v1);
        uint32_t v17 = (uint32_t)((uint64_t)v7 + v6);
        int v18 = ((uint32_t)v7 >= (uint32_t)v10);
        uint8_t v19 = (uint8_t)(v18 ? k8 : (uint8_t)2ll);
        ST(32, d, i, v17);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
        (void)v16;
        (void)v17;
        (void)v18;
        (void)v19;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_54(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_54(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint16_t r0 = (uint16_t)k64;
    uint16_t r1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (uint8_t)(LD(8, a, 2 * i + 2));
        uint8_t v2 = (uint8_t)(LD(8, a, 2 * i + 1));
        uint16_t v3 = (uint16_t)((int8_t)v2);
        int v4 = ((uint16_t)v3 > (uint16_t)v3);
        uint8_t v5 = (uint8_t)(v4 ? v2 : (uint8_t)5ll);
        uint16_t v6 = (uint16_t)((uint64_t)v3 & v3);
        uint16_t v7 = (uint16_t)(v6 >> 15);
        uint16_t v8 = (uint16_t)((uint64_t)v3 * v7);
        uint16_t v9 = (uint16_t)((uint64_t)v7 - v6);
        r0 = (int16_t)v9 > (int16_t)r0 ? v9 : r0;
        r1 = (int16_t)v9 > (int16_t)r1 ? v9 : r1;
        ST(8, d, i, v5);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_55(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_55(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint8_t k8 = (uint8_t)k64; (void)k8;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint16_t r0 = (uint16_t)k64;
    uint16_t r1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 4 * i + 1));
        uint16_t v2 = (uint16_t)(LD(16, a, 4 * i + 2));
        uint16_t v3 = (uint16_t)(LD(16, a, 4 * i + 3));
        uint16_t v4 = (uint16_t)(LD(16, a, 4 * i + 4));
        int v5 = ((uint16_t)v2 >= (uint16_t)v1);
        uint16_t v6 = (uint16_t)(v5 ? v2 : v1);
        uint16_t v7 = (uint16_t)((uint64_t)v1 - (uint16_t)3ll);
        uint16_t v8 = (uint16_t)((uint64_t)v2 - v2);
        int v9 = ((uint16_t)v4 <= (uint16_t)v4);
        uint16_t v10 = (uint16_t)(v9 ? v4 : v4);
        uint16_t v11 = (uint16_t)((uint64_t)v7 & v2);
        r0 = (uint16_t)v11 > (uint16_t)r0 ? v11 : r0;
        r1 = (uint16_t)(r1 ^ v11);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0) ^ ((uint64_t)r1 << 7 | (uint64_t)r1 >> 57));
}
int64_t mix_56(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_56(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 3 * i + 2));
        uint16_t v2 = (uint16_t)(LD(16, a, 3 * i + 0));
        uint16_t v3 = (uint16_t)(LD(16, a, 3 * i + 1));
        uint32_t v4 = (uint32_t)(v1);
        uint32_t v5 = (uint32_t)((int16_t)v2);
        uint32_t v6 = (uint32_t)((int16_t)v3);
        int v7 = ((uint32_t)v6 == (uint32_t)v4);
        uint32_t v8 = (uint32_t)(v7 ? (uint32_t)-128ll : v6);
        uint32_t v9 = (uint32_t)(v5 >> 23);
        uint32_t v10 = (uint32_t)(~(uint64_t)v6);
        uint16_t v11 = (uint16_t)((uint64_t)v1 * (uint16_t)7ll);
        int v12 = ((int32_t)v6 <= (int32_t)v6);
        uint32_t v13 = (uint32_t)(v12 ? v9 : (uint32_t)-2ll);
        uint16_t v14 = (uint16_t)(v13);
        ST(16, d, i, v14);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_57(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_57(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 1 * i + 0));
        uint32_t v2 = (uint32_t)((int16_t)v1);
        uint32_t v3 = (uint32_t)((uint64_t)v2 - (uint32_t)2147483647ll);
        ST(32, d, i, v3);
        (void)v1;
        (void)v2;
        (void)v3;
    }
    return (int64_t)((uint64_t)0);
}
int64_t mix_58(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_58(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint16_t k16 = (uint16_t)k64; (void)k16;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    uint32_t r0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (uint16_t)(LD(16, a, 2 * i + 1));
        uint16_t v2 = (uint16_t)(LD(16, a, 2 * i + 0));
        uint32_t v3 = (uint32_t)(v1);
        uint32_t v4 = (uint32_t)((int16_t)v2);
        uint32_t v5 = (uint32_t)((int32_t)v3 >> 18);
        uint16_t v6 = (uint16_t)((uint64_t)v2 & v2);
        uint16_t v7 = (uint16_t)((uint64_t)v1 ^ (uint16_t)16384ll);
        int v8 = ((uint32_t)v4 < (uint32_t)v5);
        uint32_t v9 = (uint32_t)(v8 ? v4 : v5);
        int v10 = ((int16_t)v6 >= (int16_t)v6);
        uint32_t v11 = (uint32_t)(v10 ? v9 : v9);
        uint16_t v12 = (uint16_t)((uint64_t)k16 & (uint16_t)4881ll);
        uint32_t v13 = (uint32_t)((uint64_t)v4 + v3);
        uint16_t v14 = (uint16_t)((uint64_t)v2 & v7);
        r0 = (int32_t)v13 > (int32_t)r0 ? v13 : r0;
        uint16_t v15 = (uint16_t)(v13);
        ST(16, d, i, v15);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
        (void)v7;
        (void)v8;
        (void)v9;
        (void)v10;
        (void)v11;
        (void)v12;
        (void)v13;
        (void)v14;
        (void)v15;
    }
    return (int64_t)((uint64_t)0 ^ ((uint64_t)r0 << 0 | (uint64_t)r0 >> 0));
}
int64_t mix_59(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_mix_59(const void *a, const void *b, void *d, intptr_t n, int64_t sk64) {
    uint64_t k64 = (uint64_t)sk64; (void)a; (void)b; (void)d; (void)k64;
    uint32_t k32 = (uint32_t)k64; (void)k32;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (uint32_t)(LD(32, a, 3 * i + 2));
        uint32_t v2 = (uint32_t)(LD(32, a, 3 * i + 0));
        uint32_t v3 = (uint32_t)(LD(32, a, 3 * i + 1));
        uint16_t v4 = (uint16_t)(LD(16, b, i + 3));
        uint32_t v5 = (uint32_t)(v4);
        uint32_t v6 = (uint32_t)(v3 >> 18);
        ST(16, d, i, v4);
        (void)v1;
        (void)v2;
        (void)v3;
        (void)v4;
        (void)v5;
        (void)v6;
    }
    return (int64_t)((uint64_t)0);
}
typedef int64_t fn(const void *, const void *, void *, intptr_t, int64_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"mix_0", mix_0, ref_mix_0},
    {"mix_1", mix_1, ref_mix_1},
    {"mix_2", mix_2, ref_mix_2},
    {"mix_3", mix_3, ref_mix_3},
    {"mix_4", mix_4, ref_mix_4},
    {"mix_5", mix_5, ref_mix_5},
    {"mix_6", mix_6, ref_mix_6},
    {"mix_7", mix_7, ref_mix_7},
    {"mix_8", mix_8, ref_mix_8},
    {"mix_9", mix_9, ref_mix_9},
    {"mix_10", mix_10, ref_mix_10},
    {"mix_11", mix_11, ref_mix_11},
    {"mix_12", mix_12, ref_mix_12},
    {"mix_13", mix_13, ref_mix_13},
    {"mix_14", mix_14, ref_mix_14},
    {"mix_15", mix_15, ref_mix_15},
    {"mix_16", mix_16, ref_mix_16},
    {"mix_17", mix_17, ref_mix_17},
    {"mix_18", mix_18, ref_mix_18},
    {"mix_19", mix_19, ref_mix_19},
    {"mix_20", mix_20, ref_mix_20},
    {"mix_21", mix_21, ref_mix_21},
    {"mix_22", mix_22, ref_mix_22},
    {"mix_23", mix_23, ref_mix_23},
    {"mix_24", mix_24, ref_mix_24},
    {"mix_25", mix_25, ref_mix_25},
    {"mix_26", mix_26, ref_mix_26},
    {"mix_27", mix_27, ref_mix_27},
    {"mix_28", mix_28, ref_mix_28},
    {"mix_29", mix_29, ref_mix_29},
    {"mix_30", mix_30, ref_mix_30},
    {"mix_31", mix_31, ref_mix_31},
    {"mix_32", mix_32, ref_mix_32},
    {"mix_33", mix_33, ref_mix_33},
    {"mix_34", mix_34, ref_mix_34},
    {"mix_35", mix_35, ref_mix_35},
    {"mix_36", mix_36, ref_mix_36},
    {"mix_37", mix_37, ref_mix_37},
    {"mix_38", mix_38, ref_mix_38},
    {"mix_39", mix_39, ref_mix_39},
    {"mix_40", mix_40, ref_mix_40},
    {"mix_41", mix_41, ref_mix_41},
    {"mix_42", mix_42, ref_mix_42},
    {"mix_43", mix_43, ref_mix_43},
    {"mix_44", mix_44, ref_mix_44},
    {"mix_45", mix_45, ref_mix_45},
    {"mix_46", mix_46, ref_mix_46},
    {"mix_47", mix_47, ref_mix_47},
    {"mix_48", mix_48, ref_mix_48},
    {"mix_49", mix_49, ref_mix_49},
    {"mix_50", mix_50, ref_mix_50},
    {"mix_51", mix_51, ref_mix_51},
    {"mix_52", mix_52, ref_mix_52},
    {"mix_53", mix_53, ref_mix_53},
    {"mix_54", mix_54, ref_mix_54},
    {"mix_55", mix_55, ref_mix_55},
    {"mix_56", mix_56, ref_mix_56},
    {"mix_57", mix_57, ref_mix_57},
    {"mix_58", mix_58, ref_mix_58},
    {"mix_59", mix_59, ref_mix_59},
};
enum { SIZE = 8192 };
static _Alignas(16) unsigned char x[SIZE], y[SIZE];
static uint64_t s = 88172645463325252ull;
static uint64_t rnd(void) { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s; }
static void fill(int kind) {
    for (int i = 0; i < SIZE; i += 8) {
        uint64_t v = rnd();
        if (kind == 1) v = (v & 0x0101010101010101ull) * 255;          /* 00 and ff */
        if (kind == 2) v = (v & 0x0101010101010101ull) + 0x7f7f7f7f7f7f7f7full; /* 7f and 80 */
        if (kind == 3) v &= 0x0003000300030003ull;
        memcpy(x + i, &v, 8);
    }
    memcpy(y, x, SIZE);
}
int main(void) {
    static const int ns[] = {0, 1, 2, 3, 7, 8, 9, 15, 16, 17, 24, 31, 32, 33, 47, 48, 63, 64, 65, 100, 129, 150};
    static const int ds[][3] = {{64, 64, 6000}, {64, 64, 64}, {64, 2000, 72}, {128, 64, 136}, {1024, 80, 64}, {64, 1032, 1024}};
    static const int64_t ks[] = {0, -1, 0x7fffffff7fff7f7fll, (int64_t)0x8000000080008080ull, 1000, -77};
    int bad = 0; long checks = 0;
    for (unsigned f = 0; f < sizeof fns / sizeof *fns; f++)
        for (unsigned q = 0; q < sizeof ns / sizeof *ns; q++)
            for (unsigned o = 0; o < 6; o++) {
                int kind = (int)((q + o + f) & 3); int64_t k = ks[(q * 7 + o + f) % 6];
                fill(kind);
                int64_t g = fns[f].f(x + ds[o][0], x + ds[o][1], x + ds[o][2], ns[q], k);
                int64_t e = fns[f].ref(y + ds[o][0], y + ds[o][1], y + ds[o][2], ns[q], k);
                checks++;
                if (g != e || memcmp(x, y, SIZE)) {
                    if (bad++ < 10) printf("FAIL %s n=%d layout=%u fill=%d k=%lld: %llx, want %llx\n", fns[f].name, ns[q], o, kind, (long long)k, (unsigned long long)g, (unsigned long long)e);
                }
            }
    printf("mixed_int: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
