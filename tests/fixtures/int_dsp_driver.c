/* Reference loops and checks of int_dsp.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#define LD(w, p, i) ({ uint##w##_t v_; memcpy(&v_, (const char *)(p) + (i) * (w / 8), w / 8); v_; })
#define ST(w, p, i, x) do { uint##w##_t v_ = (uint##w##_t)(x); memcpy((char *)(p) + (i) * (w / 8), &v_, w / 8); } while (0)
int64_t dsp_0(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_0(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 1));
        uint64_t v2 = (LD(64, b, i + 0));
        int v3 = ((int64_t)v1 <= (int64_t)(0ll));
        uint64_t v4 = ((uint64_t)(0ll));
        uint64_t v5 = (v3 ? v4 : v1);
        int v6 = ((int64_t)v5 >= (int64_t)(4294967295ll));
        uint64_t v7 = ((uint64_t)(4294967295ll));
        uint64_t v8 = (v6 ? v7 : v5);
        r = (uint64_t)(r + v8);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_1(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_1(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint64_t v2 = ((uint64_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint64_t v4 = ((uint64_t)(int8_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 * (uint64_t)v4));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 * (uint64_t)v4));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 + (uint64_t)v6));
        uint64_t v8 = ((uint64_t)((int64_t)v7 >> 15));
        int v9 = ((int64_t)v8 <= (int64_t)(-129ll));
        uint64_t v10 = ((uint64_t)(-128ll));
        uint64_t v11 = (v9 ? v10 : v8);
        int v12 = ((int64_t)v11 > (int64_t)(127ll));
        uint64_t v13 = ((uint64_t)(127ll));
        uint64_t v14 = (v12 ? v13 : v11);
        r = (uint64_t)(r + v14);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_2(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_2(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 2));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 * (uint64_t)(-1ll)));
        uint64_t v4 = ((uint64_t)((uint64_t)v2 * (uint64_t)(255ll)));
        uint64_t v5 = ((uint64_t)((uint64_t)v3 - (uint64_t)v4));
        uint64_t v6 = ((uint64_t)((int64_t)v5 >> 15));
        int v7 = ((int64_t)v6 >= (int64_t)(4294967295ll));
        uint64_t v8 = ((uint64_t)(4294967295ll));
        int v9 = ((int64_t)v6 < (int64_t)(4294967295ll));
        uint64_t v10 = (v9 ? v6 : v8);
        int v11 = ((int64_t)v10 < (int64_t)(0ll));
        uint64_t v12 = ((uint64_t)(0ll));
        uint64_t v13 = (v11 ? v12 : v10);
        uint32_t v14 = ((uint32_t)v13);
        ST(32, d, i, v14);
    }
    return (int64_t)(0);
}
int64_t dsp_3(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_3(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint16_t v2 = ((uint16_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint16_t v4 = ((uint16_t)(uint8_t)v3);
        uint16_t v5 = ((uint16_t)((uint64_t)v2 - (uint64_t)v4));
        uint16_t v6 = ((uint16_t)-(uint64_t)v5);
        int v7 = ((int16_t)v5 <= (int16_t)(0ll));
        uint16_t v8 = (v7 ? v6 : v5);
        ST(16, d, i, v8);
    }
    return (int64_t)(0);
}
int64_t dsp_4(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_4(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint32_t v2 = ((uint32_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint32_t v4 = ((uint32_t)(uint8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v4 * (uint64_t)v2));
        uint32_t v6 = ((uint32_t)((uint64_t)v2 - (uint64_t)v5));
        uint32_t v7 = ((uint32_t)((uint32_t)v6 >> 7));
        int v8 = ((int32_t)v7 >= (int32_t)(65535ll));
        uint32_t v9 = ((uint32_t)(65535ll));
        uint32_t v10 = (v8 ? v9 : v7);
        int v11 = ((int32_t)v10 <= (int32_t)(0ll));
        uint32_t v12 = ((uint32_t)(0ll));
        int v13 = ((int32_t)v10 > (int32_t)(0ll));
        uint32_t v14 = (v13 ? v10 : v12);
        uint16_t v15 = ((uint16_t)v14);
        ST(16, d, i, v15);
    }
    return (int64_t)(0);
}
int64_t dsp_5(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_5(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint16_t v2 = ((uint16_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint16_t v4 = ((uint16_t)(uint8_t)v3);
        uint16_t v5 = ((uint16_t)((uint64_t)v4 * (uint64_t)v2));
        uint16_t v6 = ((uint16_t)((uint64_t)v2 - (uint64_t)v5));
        ST(16, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_6(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_6(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint32_t v2 = (LD(32, b, i + 0));
        int v3 = ((int32_t)v1 > (int32_t)v2);
        uint32_t v4 = ((uint32_t)((uint64_t)v1 - (uint64_t)v2));
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v1));
        uint32_t v6 = (v3 ? v4 : v5);
        uint32_t v7 = ((uint32_t)((int32_t)v6 >> 4));
        int v8 = ((int32_t)v7 >= (int32_t)(128ll));
        uint32_t v9 = ((uint32_t)(128ll));
        uint32_t v10 = (v8 ? v9 : v7);
        int v11 = ((int32_t)v10 < (int32_t)(-127ll));
        uint32_t v12 = ((uint32_t)(-127ll));
        uint32_t v13 = (v11 ? v12 : v10);
        uint8_t v14 = ((uint8_t)v13);
        ST(8, d, i, v14);
    }
    return (int64_t)(0);
}
int64_t dsp_7(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_7(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint64_t v2 = ((uint64_t)(int32_t)v1);
        uint32_t v3 = (LD(32, b, i + 0));
        uint64_t v4 = ((uint64_t)(uint32_t)v3);
        int v5 = ((int64_t)v2 <= (int64_t)(0ll));
        uint64_t v6 = ((uint64_t)-(uint64_t)v2);
        uint64_t v7 = (v5 ? v6 : v2);
        int v8 = ((int64_t)v7 >= (int64_t)(255ll));
        uint64_t v9 = ((uint64_t)(255ll));
        uint64_t v10 = (v8 ? v9 : v7);
        int v11 = ((int64_t)v10 <= (int64_t)(3ll));
        uint64_t v12 = ((uint64_t)(3ll));
        int v13 = ((int64_t)v10 > (int64_t)(3ll));
        uint64_t v14 = (v13 ? v10 : v12);
        uint8_t v15 = ((uint8_t)v14);
        ST(8, d, i, v15);
    }
    return (int64_t)(0);
}
int64_t dsp_8(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_8(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint32_t v4 = ((uint32_t)(uint16_t)v3);
        int v5 = ((int32_t)v2 <= (int32_t)(0ll));
        uint32_t v6 = ((uint32_t)(0ll));
        int v7 = ((int32_t)v2 > (int32_t)(0ll));
        uint32_t v8 = (v7 ? v2 : v6);
        int v9 = ((int32_t)v8 >= (int32_t)(255ll));
        uint32_t v10 = ((uint32_t)(255ll));
        int v11 = ((int32_t)v8 < (int32_t)(255ll));
        uint32_t v12 = (v11 ? v8 : v10);
        r = (uint32_t)(r + v12);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_9(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_9(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 3));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v2 * (uint64_t)v1));
        uint64_t v4 = ((uint64_t)((uint64_t)v1 - (uint64_t)v3));
        uint64_t v5 = ((uint64_t)((int64_t)v4 >> 2));
        int v6 = ((int64_t)v5 <= (int64_t)(0ll));
        uint64_t v7 = ((uint64_t)(0ll));
        uint64_t v8 = (v6 ? v7 : v5);
        int v9 = ((int64_t)v8 >= (int64_t)(4294967295ll));
        uint64_t v10 = ((uint64_t)(4294967295ll));
        int v11 = ((int64_t)v8 < (int64_t)(4294967295ll));
        uint64_t v12 = (v11 ? v8 : v10);
        r = (uint64_t)(r + v12);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_10(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_10(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint8_t v2 = (LD(8, b, i + 0));
        uint64_t v3 = ((uint64_t)(int8_t)v2);
        uint64_t v4 = ((uint64_t)((uint64_t)v3 * (uint64_t)v1));
        uint64_t v5 = ((uint64_t)((uint64_t)v1 - (uint64_t)v4));
        int v6 = ((int64_t)v5 >= (int64_t)(127ll));
        uint64_t v7 = ((uint64_t)(127ll));
        int v8 = ((int64_t)v5 < (int64_t)(127ll));
        uint64_t v9 = (v8 ? v5 : v7);
        int v10 = ((int64_t)v9 <= (int64_t)(-128ll));
        uint64_t v11 = ((uint64_t)(-128ll));
        uint64_t v12 = (v10 ? v11 : v9);
        r = (uint64_t)(r + v12);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_11(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_11(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 - (uint64_t)v2));
        uint64_t v4 = ((uint64_t)-(uint64_t)v3);
        int v5 = ((int64_t)v3 > (int64_t)(0ll));
        uint64_t v6 = (v5 ? v3 : v4);
        int v7 = ((int64_t)v6 <= (int64_t)(0ll));
        uint64_t v8 = ((uint64_t)(0ll));
        uint64_t v9 = (v7 ? v8 : v6);
        int v10 = ((int64_t)v9 >= (int64_t)(255ll));
        uint64_t v11 = ((uint64_t)(255ll));
        uint64_t v12 = (v10 ? v11 : v9);
        uint8_t v13 = ((uint8_t)v12);
        ST(8, d, i, v13);
    }
    return (int64_t)(0);
}
int64_t dsp_12(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_12(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint64_t v1 = (LD(64, a, i + 3));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 * (uint64_t)(65535ll)));
        uint64_t v4 = ((uint64_t)((uint64_t)v3 >> 2));
        uint32_t v5 = ((uint32_t)v4);
        ST(32, d, i, v5);
    }
    return (int64_t)(0);
}
int64_t dsp_13(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_13(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint64_t v2 = ((uint64_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint64_t v4 = ((uint64_t)(uint8_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v4 * (uint64_t)v2));
        uint64_t v6 = ((uint64_t)((uint64_t)v2 - (uint64_t)v5));
        int v7 = ((int64_t)v6 > (int64_t)(32768ll));
        uint64_t v8 = ((uint64_t)(32768ll));
        uint64_t v9 = (v7 ? v8 : v6);
        int v10 = ((int64_t)v9 <= (int64_t)(-32768ll));
        uint64_t v11 = ((uint64_t)(-32768ll));
        uint64_t v12 = (v10 ? v11 : v9);
        r = (uint64_t)(r + v12);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_14(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_14(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint32_t v2 = ((uint32_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint32_t v4 = ((uint32_t)(uint8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v4 * (uint64_t)v2));
        uint32_t v6 = ((uint32_t)((uint64_t)v2 + (uint64_t)v5));
        uint32_t v7 = ((uint32_t)((int32_t)v6 >> 7));
        int v8 = ((int32_t)v7 >= (int32_t)(32767ll));
        uint32_t v9 = ((uint32_t)(32767ll));
        uint32_t v10 = (v8 ? v9 : v7);
        int v11 = ((int32_t)v10 < (int32_t)(-32768ll));
        uint32_t v12 = ((uint32_t)(-32768ll));
        uint32_t v13 = (v11 ? v12 : v10);
        uint16_t v14 = ((uint16_t)v13);
        ST(16, d, i, v14);
    }
    return (int64_t)(0);
}
int64_t dsp_15(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_15(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 1));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v2 * (uint64_t)v1));
        uint64_t v4 = ((uint64_t)((uint64_t)v1 + (uint64_t)v3));
        uint16_t v5 = ((uint16_t)v4);
        ST(16, d, i, v5);
    }
    return (int64_t)(0);
}
int64_t dsp_16(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_16(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint64_t v2 = ((uint64_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint64_t v4 = ((uint64_t)(int16_t)v3);
        r = (uint64_t)(r + v2);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_17(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_17(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 1));
        uint32_t v2 = (LD(32, b, i + 0));
        r = (uint32_t)(r + v1);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_18(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_18(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint16_t v2 = (LD(16, b, i + 2));
        int v3 = ((int16_t)v1 < (int16_t)(0ll));
        uint16_t v4 = ((uint16_t)-(uint64_t)v1);
        uint16_t v5 = (v3 ? v4 : v1);
        uint16_t v6 = ((uint16_t)((int16_t)v5 >> 7));
        uint8_t v7 = ((uint8_t)v6);
        ST(8, d, i, v7);
    }
    return (int64_t)(0);
}
int64_t dsp_19(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_19(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 3));
        uint32_t v2 = ((uint32_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint32_t v4 = ((uint32_t)(uint8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)(181ll)));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 * (uint64_t)(181ll)));
        uint32_t v7 = ((uint32_t)((uint64_t)v5 - (uint64_t)v6));
        uint32_t v8 = ((uint32_t)((uint64_t)v2 * (uint64_t)(-3ll)));
        uint32_t v9 = ((uint32_t)((uint64_t)v7 - (uint64_t)v8));
        int v10 = ((int32_t)v9 < (int32_t)(0ll));
        uint32_t v11 = ((uint32_t)(0ll));
        int v12 = ((int32_t)v9 >= (int32_t)(0ll));
        uint32_t v13 = (v12 ? v9 : v11);
        int v14 = ((int32_t)v13 >= (int32_t)(65540ll));
        uint32_t v15 = ((uint32_t)(65540ll));
        uint32_t v16 = (v14 ? v15 : v13);
        uint16_t v17 = ((uint16_t)v16);
        ST(16, d, i, v17);
    }
    return (int64_t)(0);
}
int64_t dsp_20(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_20(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint16_t v2 = ((uint16_t)(uint8_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint16_t v4 = ((uint16_t)((uint64_t)v2 * (uint64_t)v3));
        uint16_t v5 = ((uint16_t)((uint64_t)v3 * (uint64_t)v3));
        uint16_t v6 = ((uint16_t)((uint64_t)v4 + (uint64_t)v5));
        uint32_t v7 = ((uint32_t)(uint16_t)v6);
        r = (uint32_t)(r + v7);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_21(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_21(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 3));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint32_t v4 = ((uint32_t)(uint16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        uint32_t v6 = ((uint32_t)-(uint64_t)v5);
        int v7 = ((int32_t)v5 <= (int32_t)(0ll));
        uint32_t v8 = (v7 ? v6 : v5);
        int v9 = ((int32_t)v8 > (int32_t)(65540ll));
        uint32_t v10 = ((uint32_t)(65540ll));
        int v11 = ((int32_t)v8 <= (int32_t)(65540ll));
        uint32_t v12 = (v11 ? v8 : v10);
        int v13 = ((int32_t)v12 < (int32_t)(0ll));
        uint32_t v14 = ((uint32_t)(0ll));
        uint32_t v15 = (v13 ? v14 : v12);
        uint64_t v16 = ((uint64_t)(int32_t)v15);
        r = (uint64_t)(r + v16);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_22(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_22(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < 32; i++) {
        uint64_t v1 = (LD(64, a, i + 1));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 * (uint64_t)v2));
        uint64_t v4 = ((uint64_t)((uint64_t)v2 * (uint64_t)(16384ll)));
        uint64_t v5 = ((uint64_t)((uint64_t)v3 - (uint64_t)v4));
        uint64_t v6 = ((uint64_t)((uint64_t)v1 * (uint64_t)(1ll)));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 - (uint64_t)v6));
        uint64_t v8 = ((uint64_t)((uint64_t)v7 >> 15));
        r = (uint64_t)(r + v8);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_23(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_23(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 * (uint64_t)v2));
        uint64_t v4 = ((uint64_t)((uint64_t)v2 * (uint64_t)(-43ll)));
        uint64_t v5 = ((uint64_t)((uint64_t)v3 + (uint64_t)v4));
        uint64_t v6 = ((uint64_t)((uint64_t)v1 * (uint64_t)(-3ll)));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 + (uint64_t)v6));
        uint64_t v8 = ((uint64_t)((uint64_t)v7 >> 2));
        int v9 = ((int64_t)v8 <= (int64_t)(-32768ll));
        uint64_t v10 = ((uint64_t)(-32768ll));
        uint64_t v11 = (v9 ? v10 : v8);
        int v12 = ((int64_t)v11 > (int64_t)(32768ll));
        uint64_t v13 = ((uint64_t)(32768ll));
        uint64_t v14 = (v12 ? v13 : v11);
        uint16_t v15 = ((uint16_t)v14);
        ST(16, d, i, v15);
    }
    return (int64_t)(0);
}
int64_t dsp_24(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_24(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint32_t v2 = ((uint32_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint32_t v4 = ((uint32_t)(int8_t)v3);
        int v5 = ((int32_t)v2 <= (int32_t)(0ll));
        uint32_t v6 = ((uint32_t)-(uint64_t)v2);
        uint32_t v7 = (v5 ? v6 : v2);
        ST(32, d, i, v7);
    }
    return (int64_t)(0);
}
int64_t dsp_25(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_25(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint32_t v4 = ((uint32_t)(int8_t)v3);
        uint64_t v5 = ((uint64_t)(uint32_t)v2);
        r = (uint64_t)(r + v5);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_26(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_26(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint64_t v2 = ((uint64_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint64_t v4 = ((uint64_t)(uint16_t)v3);
        int v5 = ((int64_t)v2 < (int64_t)(-2147483648ll));
        uint64_t v6 = ((uint64_t)(-2147483648ll));
        uint64_t v7 = (v5 ? v6 : v2);
        int v8 = ((int64_t)v7 > (int64_t)(2147483646ll));
        uint64_t v9 = ((uint64_t)(2147483647ll));
        uint64_t v10 = (v8 ? v9 : v7);
        r = (uint64_t)(r + v10);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_27(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_27(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint64_t v2 = ((uint64_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint64_t v4 = ((uint64_t)(uint16_t)v3);
        int v5 = ((int64_t)v2 <= (int64_t)(0ll));
        uint64_t v6 = ((uint64_t)-(uint64_t)v2);
        uint64_t v7 = (v5 ? v6 : v2);
        int v8 = ((int64_t)v7 <= (int64_t)(-128ll));
        uint64_t v9 = ((uint64_t)(-128ll));
        uint64_t v10 = (v8 ? v9 : v7);
        int v11 = ((int64_t)v10 >= (int64_t)(127ll));
        uint64_t v12 = ((uint64_t)(127ll));
        int v13 = ((int64_t)v10 < (int64_t)(127ll));
        uint64_t v14 = (v13 ? v10 : v12);
        uint8_t v15 = ((uint8_t)v14);
        ST(8, d, i, v15);
    }
    return (int64_t)(0);
}
int64_t dsp_28(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_28(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint32_t v2 = ((uint32_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint32_t v4 = ((uint32_t)(uint8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        uint32_t v6 = ((uint32_t)-(uint64_t)v5);
        int v7 = ((int32_t)v5 >= (int32_t)(-2ll));
        uint32_t v8 = (v7 ? v6 : v5);
        uint32_t v9 = ((uint32_t)((int32_t)v8 >> 15));
        uint64_t v10 = ((uint64_t)(int32_t)v9);
        r = (uint64_t)(r + v10);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_29(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_29(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint16_t v2 = (LD(16, b, i + 0));
        uint32_t v3 = ((uint32_t)(int16_t)v2);
        uint32_t v4 = ((uint32_t)((uint64_t)v1 * (uint64_t)(16384ll)));
        uint32_t v5 = ((uint32_t)((uint64_t)v3 * (uint64_t)(-1ll)));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 + (uint64_t)v5));
        uint32_t v7 = ((uint32_t)((uint32_t)v6 >> 1));
        int v8 = ((int32_t)v7 > (int32_t)(255ll));
        uint32_t v9 = ((uint32_t)(255ll));
        uint32_t v10 = (v8 ? v9 : v7);
        int v11 = ((int32_t)v10 < (int32_t)(0ll));
        uint32_t v12 = ((uint32_t)(0ll));
        uint32_t v13 = (v11 ? v12 : v10);
        uint64_t v14 = ((uint64_t)(uint32_t)v13);
        r = (uint64_t)(r + v14);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_30(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_30(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 2));
        uint64_t v3 = ((uint64_t)((uint64_t)v2 * (uint64_t)v1));
        uint64_t v4 = ((uint64_t)((uint64_t)v1 - (uint64_t)v3));
        uint64_t v5 = ((uint64_t)((int64_t)v4 >> 15));
        uint16_t v6 = ((uint16_t)v5);
        ST(16, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_31(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_31(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint64_t v2 = ((uint64_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint64_t v4 = ((uint64_t)(int16_t)v3);
        int v5 = ((uint64_t)v2 >= (uint64_t)v4);
        uint64_t v6 = ((uint64_t)((uint64_t)v2 - (uint64_t)v4));
        uint64_t v7 = ((uint64_t)((uint64_t)v4 - (uint64_t)v2));
        uint64_t v8 = (v5 ? v6 : v7);
        int v9 = ((int64_t)v8 < (int64_t)(-2147483648ll));
        uint64_t v10 = ((uint64_t)(-2147483648ll));
        uint64_t v11 = (v9 ? v10 : v8);
        uint32_t v12 = ((uint32_t)v11);
        ST(32, d, i, v12);
    }
    return (int64_t)(0);
}
int64_t dsp_32(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_32(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 3));
        uint64_t v2 = ((uint64_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint64_t v4 = ((uint64_t)(uint16_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 - (uint64_t)v4));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 - (uint64_t)v2));
        int v7 = ((int64_t)v5 >= (int64_t)(1ll));
        uint64_t v8 = (v7 ? v5 : v6);
        uint64_t v9 = ((uint64_t)((int64_t)v8 >> 2));
        uint32_t v10 = ((uint32_t)v9);
        ST(32, d, i, v10);
    }
    return (int64_t)(0);
}
int64_t dsp_33(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_33(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 3));
        uint32_t v2 = ((uint32_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint32_t v4 = ((uint32_t)(int16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)(7ll)));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 * (uint64_t)(-77ll)));
        uint32_t v7 = ((uint32_t)((uint64_t)v5 + (uint64_t)v6));
        uint32_t v8 = ((uint32_t)((uint64_t)v2 * (uint64_t)(65535ll)));
        uint32_t v9 = ((uint32_t)((uint64_t)v7 - (uint64_t)v8));
        uint32_t v10 = ((uint32_t)((int32_t)v9 >> 4));
        int v11 = ((int32_t)v10 > (int32_t)(65535ll));
        uint32_t v12 = ((uint32_t)(65535ll));
        int v13 = ((int32_t)v10 <= (int32_t)(65535ll));
        uint32_t v14 = (v13 ? v10 : v12);
        int v15 = ((int32_t)v14 < (int32_t)(0ll));
        uint32_t v16 = ((uint32_t)(0ll));
        uint32_t v17 = (v15 ? v16 : v14);
        uint16_t v18 = ((uint16_t)v17);
        ST(16, d, i, v18);
    }
    return (int64_t)(0);
}
int64_t dsp_34(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_34(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 3));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint32_t v4 = ((uint32_t)(uint16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 - (uint64_t)v2));
        int v7 = ((int32_t)v5 < (int32_t)(0ll));
        uint32_t v8 = (v7 ? v6 : v5);
        uint32_t v9 = ((uint32_t)((int32_t)v8 >> 8));
        ST(32, d, i, v9);
    }
    return (int64_t)(0);
}
int64_t dsp_35(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_35(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 * (uint64_t)(1ll)));
        uint64_t v4 = ((uint64_t)((uint64_t)v2 * (uint64_t)(32767ll)));
        uint64_t v5 = ((uint64_t)((uint64_t)v3 - (uint64_t)v4));
        uint16_t v6 = ((uint16_t)v5);
        ST(16, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_36(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_36(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint16_t v2 = (LD(16, b, i + 2));
        uint16_t v3 = ((uint16_t)((uint64_t)v1 - (uint64_t)v2));
        uint16_t v4 = ((uint16_t)((uint64_t)v2 - (uint64_t)v1));
        int v5 = ((int16_t)v3 >= (int16_t)(-2ll));
        uint16_t v6 = (v5 ? v4 : v3);
        int v7 = ((int16_t)v6 >= (int16_t)(127ll));
        uint16_t v8 = ((uint16_t)(127ll));
        uint16_t v9 = (v7 ? v8 : v6);
        int v10 = ((int16_t)v9 <= (int16_t)(-128ll));
        uint16_t v11 = ((uint16_t)(-128ll));
        int v12 = ((int16_t)v9 > (int16_t)(-128ll));
        uint16_t v13 = (v12 ? v9 : v11);
        uint8_t v14 = ((uint8_t)v13);
        ST(8, d, i, v14);
    }
    return (int64_t)(0);
}
int64_t dsp_37(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_37(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint64_t v1 = (LD(64, a, i + 1));
        uint8_t v2 = (LD(8, b, i + 2));
        uint64_t v3 = ((uint64_t)(int8_t)v2);
        uint64_t v4 = ((uint64_t)((uint64_t)v1 * (uint64_t)v3));
        uint64_t v5 = ((uint64_t)((int64_t)v4 >> 1));
        uint16_t v6 = ((uint16_t)v5);
        ST(16, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_38(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_38(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint64_t v2 = ((uint64_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint64_t v4 = ((uint64_t)(int8_t)v3);
        int v5 = ((uint64_t)v2 > (uint64_t)v4);
        uint64_t v6 = ((uint64_t)((uint64_t)v2 - (uint64_t)v4));
        uint64_t v7 = ((uint64_t)((uint64_t)v4 - (uint64_t)v2));
        uint64_t v8 = (v5 ? v6 : v7);
        uint8_t v9 = ((uint8_t)v8);
        ST(8, d, i, v9);
    }
    return (int64_t)(0);
}
int64_t dsp_39(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_39(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 0));
        int v3 = ((int64_t)v1 >= (int64_t)v2);
        uint64_t v4 = ((uint64_t)((uint64_t)v1 - (uint64_t)v2));
        uint64_t v5 = ((uint64_t)((uint64_t)v2 - (uint64_t)v1));
        uint64_t v6 = (v3 ? v4 : v5);
        uint64_t v7 = ((uint64_t)((int64_t)v6 >> 16));
        uint8_t v8 = ((uint8_t)v7);
        ST(8, d, i, v8);
    }
    return (int64_t)(0);
}
int64_t dsp_40(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_40(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint64_t v2 = ((uint64_t)(int32_t)v1);
        uint32_t v3 = (LD(32, b, i + 2));
        uint64_t v4 = ((uint64_t)(int32_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 - (uint64_t)v4));
        uint64_t v6 = ((uint64_t)-(uint64_t)v5);
        int v7 = ((int64_t)v5 <= (int64_t)(0ll));
        uint64_t v8 = (v7 ? v6 : v5);
        uint64_t v9 = ((uint64_t)((int64_t)v8 >> 1));
        uint8_t v10 = ((uint8_t)v9);
        ST(8, d, i, v10);
    }
    return (int64_t)(0);
}
int64_t dsp_41(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_41(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 1));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 * (uint64_t)v2));
        uint64_t v4 = ((uint64_t)((uint64_t)v2 * (uint64_t)(-77ll)));
        uint64_t v5 = ((uint64_t)((uint64_t)v3 + (uint64_t)v4));
        uint8_t v6 = ((uint8_t)v5);
        ST(8, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_42(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_42(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint64_t v2 = ((uint64_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint64_t v4 = ((uint64_t)(int8_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 * (uint64_t)(-1ll)));
        uint16_t v6 = ((uint16_t)v5);
        ST(16, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_43(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_43(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint32_t v1 = (LD(32, a, i + 3));
        uint32_t v2 = (LD(32, b, i + 0));
        int v3 = ((int32_t)v1 <= (int32_t)(-32768ll));
        uint32_t v4 = ((uint32_t)(-32768ll));
        uint32_t v5 = (v3 ? v4 : v1);
        int v6 = ((int32_t)v5 >= (int32_t)(32767ll));
        uint32_t v7 = ((uint32_t)(32767ll));
        int v8 = ((int32_t)v5 < (int32_t)(32767ll));
        uint32_t v9 = (v8 ? v5 : v7);
        r = (uint32_t)(r + v9);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_44(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_44(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < 32; i++) {
        uint32_t v1 = (LD(32, a, i + 1));
        uint64_t v2 = ((uint64_t)(int32_t)v1);
        uint32_t v3 = (LD(32, b, i + 2));
        uint64_t v4 = ((uint64_t)(int32_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 - (uint64_t)v4));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 - (uint64_t)v2));
        int v7 = ((int64_t)v5 < (int64_t)(0ll));
        uint64_t v8 = (v7 ? v6 : v5);
        int v9 = ((int64_t)v8 > (int64_t)(2147483645ll));
        uint64_t v10 = ((uint64_t)(2147483646ll));
        uint64_t v11 = (v9 ? v10 : v8);
        int v12 = ((int64_t)v11 <= (int64_t)(-2147483647ll));
        uint64_t v13 = ((uint64_t)(-2147483647ll));
        uint64_t v14 = (v12 ? v13 : v11);
        r = (uint64_t)(r + v14);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_45(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_45(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint32_t v1 = (LD(32, a, i + 3));
        uint64_t v2 = ((uint64_t)(int32_t)v1);
        uint32_t v3 = (LD(32, b, i + 0));
        uint64_t v4 = ((uint64_t)(int32_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 * (uint64_t)(143ll)));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 * (uint64_t)(65535ll)));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 + (uint64_t)v6));
        uint8_t v8 = ((uint8_t)v7);
        ST(8, d, i, v8);
    }
    return (int64_t)(0);
}
int64_t dsp_46(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_46(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint32_t v2 = (LD(32, b, i + 0));
        uint32_t v3 = ((uint32_t)((uint64_t)v1 * (uint64_t)(181ll)));
        uint32_t v4 = ((uint32_t)((uint64_t)v2 * (uint64_t)(-1ll)));
        uint32_t v5 = ((uint32_t)((uint64_t)v3 - (uint64_t)v4));
        uint16_t v6 = ((uint16_t)v5);
        ST(16, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_47(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_47(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint32_t v2 = (LD(32, b, i + 0));
        uint32_t v3 = ((uint32_t)((uint64_t)v2 * (uint64_t)v1));
        uint32_t v4 = ((uint32_t)((uint64_t)v1 - (uint64_t)v3));
        uint32_t v5 = ((uint32_t)((int32_t)v4 >> 4));
        int v6 = ((int32_t)v5 > (int32_t)(65536ll));
        uint32_t v7 = ((uint32_t)(65536ll));
        uint32_t v8 = (v6 ? v7 : v5);
        int v9 = ((int32_t)v8 <= (int32_t)(-1ll));
        uint32_t v10 = ((uint32_t)(-1ll));
        int v11 = ((int32_t)v8 > (int32_t)(-1ll));
        uint32_t v12 = (v11 ? v8 : v10);
        uint64_t v13 = ((uint64_t)(uint32_t)v12);
        r = (uint64_t)(r + v13);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_48(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_48(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint64_t v2 = ((uint64_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint64_t v4 = ((uint64_t)(uint16_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v4 * (uint64_t)v2));
        uint64_t v6 = ((uint64_t)((uint64_t)v2 + (uint64_t)v5));
        int v7 = ((int64_t)v6 > (int64_t)(256ll));
        uint64_t v8 = ((uint64_t)(256ll));
        int v9 = ((int64_t)v6 <= (int64_t)(256ll));
        uint64_t v10 = (v9 ? v6 : v8);
        int v11 = ((int64_t)v10 < (int64_t)(0ll));
        uint64_t v12 = ((uint64_t)(0ll));
        uint64_t v13 = (v11 ? v12 : v10);
        r = (uint64_t)(r + v13);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_49(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_49(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint64_t v2 = ((uint64_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint64_t v4 = ((uint64_t)(int8_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 * (uint64_t)(77ll)));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 * (uint64_t)(-43ll)));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 + (uint64_t)v6));
        uint64_t v8 = ((uint64_t)((int64_t)v7 >> 1));
        int v9 = ((int64_t)v8 <= (int64_t)(0ll));
        uint64_t v10 = ((uint64_t)(0ll));
        uint64_t v11 = (v9 ? v10 : v8);
        int v12 = ((int64_t)v11 > (int64_t)(4294967295ll));
        uint64_t v13 = ((uint64_t)(4294967295ll));
        uint64_t v14 = (v12 ? v13 : v11);
        uint32_t v15 = ((uint32_t)v14);
        ST(32, d, i, v15);
    }
    return (int64_t)(0);
}
int64_t dsp_50(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_50(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 3));
        uint32_t v2 = (LD(32, b, i + 0));
        uint32_t v3 = ((uint32_t)((uint64_t)v1 - (uint64_t)v2));
        uint32_t v4 = ((uint32_t)-(uint64_t)v3);
        int v5 = ((int32_t)v3 > (int32_t)(0ll));
        uint32_t v6 = (v5 ? v3 : v4);
        int v7 = ((int32_t)v6 <= (int32_t)(0ll));
        uint32_t v8 = ((uint32_t)(0ll));
        uint32_t v9 = (v7 ? v8 : v6);
        int v10 = ((int32_t)v9 > (int32_t)(260ll));
        uint32_t v11 = ((uint32_t)(260ll));
        uint32_t v12 = (v10 ? v11 : v9);
        uint8_t v13 = ((uint8_t)v12);
        ST(8, d, i, v13);
    }
    return (int64_t)(0);
}
int64_t dsp_51(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_51(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint16_t v2 = ((uint16_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint16_t v4 = ((uint16_t)(int8_t)v3);
        int v5 = ((int16_t)v2 <= (int16_t)(0ll));
        uint16_t v6 = ((uint16_t)-(uint64_t)v2);
        uint16_t v7 = (v5 ? v6 : v2);
        uint16_t v8 = ((uint16_t)((int16_t)v7 >> 1));
        ST(16, d, i, v8);
    }
    return (int64_t)(0);
}
int64_t dsp_52(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_52(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint16_t v2 = (LD(16, b, i + 0));
        uint16_t v3 = ((uint16_t)((uint64_t)v1 * (uint64_t)(143ll)));
        uint16_t v4 = ((uint16_t)((uint64_t)v2 * (uint64_t)v2));
        uint16_t v5 = ((uint16_t)((uint64_t)v3 + (uint64_t)v4));
        uint16_t v6 = ((uint16_t)((uint16_t)v5 >> 8));
        int v7 = ((int16_t)v6 > (int16_t)(126ll));
        uint16_t v8 = ((uint16_t)(127ll));
        uint16_t v9 = (v7 ? v8 : v6);
        int v10 = ((int16_t)v9 <= (int16_t)(-128ll));
        uint16_t v11 = ((uint16_t)(-128ll));
        uint16_t v12 = (v10 ? v11 : v9);
        uint8_t v13 = ((uint8_t)v12);
        ST(8, d, i, v13);
    }
    return (int64_t)(0);
}
int64_t dsp_53(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_53(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 3));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 - (uint64_t)v2));
        uint64_t v4 = ((uint64_t)((uint64_t)v2 - (uint64_t)v1));
        int v5 = ((int64_t)v3 <= (int64_t)(0ll));
        uint64_t v6 = (v5 ? v4 : v3);
        r = (uint64_t)(r + v6);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_54(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_54(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 1));
        uint16_t v2 = (LD(16, b, i + 2));
        uint32_t v3 = ((uint32_t)(uint16_t)v2);
        int v4 = ((int32_t)v1 < (int32_t)(0ll));
        uint32_t v5 = ((uint32_t)-(uint64_t)v1);
        uint32_t v6 = (v4 ? v5 : v1);
        uint32_t v7 = ((uint32_t)((int32_t)v6 >> 15));
        int v8 = ((int32_t)v7 >= (int32_t)(255ll));
        uint32_t v9 = ((uint32_t)(255ll));
        int v10 = ((int32_t)v7 < (int32_t)(255ll));
        uint32_t v11 = (v10 ? v7 : v9);
        int v12 = ((int32_t)v11 <= (int32_t)(0ll));
        uint32_t v13 = ((uint32_t)(0ll));
        int v14 = ((int32_t)v11 > (int32_t)(0ll));
        uint32_t v15 = (v14 ? v11 : v13);
        uint8_t v16 = ((uint8_t)v15);
        ST(8, d, i, v16);
    }
    return (int64_t)(0);
}
int64_t dsp_55(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_55(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 1));
        uint32_t v2 = (LD(32, b, i + 2));
        r = (uint32_t)(r + v1);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_56(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_56(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint32_t v1 = (LD(32, a, i + 3));
        uint64_t v2 = ((uint64_t)(int32_t)v1);
        uint32_t v3 = (LD(32, b, i + 0));
        uint64_t v4 = ((uint64_t)(int32_t)v3);
        r = (uint64_t)(r + v2);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_57(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_57(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 32; i++) {
        uint8_t v1 = (LD(8, a, i + 3));
        uint64_t v2 = ((uint64_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint64_t v4 = ((uint64_t)(int8_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v4 * (uint64_t)v2));
        uint64_t v6 = ((uint64_t)((uint64_t)v2 + (uint64_t)v5));
        uint16_t v7 = ((uint16_t)v6);
        ST(16, d, i, v7);
    }
    return (int64_t)(0);
}
int64_t dsp_58(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_58(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint64_t v2 = ((uint64_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint64_t v4 = ((uint64_t)(int16_t)v3);
        int v5 = ((int64_t)v2 < (int64_t)(0ll));
        uint64_t v6 = ((uint64_t)-(uint64_t)v2);
        uint64_t v7 = (v5 ? v6 : v2);
        uint64_t v8 = ((uint64_t)((int64_t)v7 >> 2));
        uint32_t v9 = ((uint32_t)v8);
        ST(32, d, i, v9);
    }
    return (int64_t)(0);
}
int64_t dsp_59(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_59(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 3));
        uint32_t v2 = ((uint32_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint32_t v4 = ((uint32_t)(int16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)(256ll)));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 * (uint64_t)(-32768ll)));
        uint32_t v7 = ((uint32_t)((uint64_t)v5 - (uint64_t)v6));
        uint32_t v8 = ((uint32_t)((uint64_t)v2 * (uint64_t)(32768ll)));
        uint32_t v9 = ((uint32_t)((uint64_t)v7 + (uint64_t)v8));
        int v10 = ((int32_t)v9 > (int32_t)(255ll));
        uint32_t v11 = ((uint32_t)(255ll));
        int v12 = ((int32_t)v9 <= (int32_t)(255ll));
        uint32_t v13 = (v12 ? v9 : v11);
        int v14 = ((int32_t)v13 < (int32_t)(0ll));
        uint32_t v15 = ((uint32_t)(0ll));
        int v16 = ((int32_t)v13 >= (int32_t)(0ll));
        uint32_t v17 = (v16 ? v13 : v15);
        uint8_t v18 = ((uint8_t)v17);
        ST(8, d, i, v18);
    }
    return (int64_t)(0);
}
int64_t dsp_60(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_60(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint16_t v2 = ((uint16_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint16_t v4 = ((uint16_t)(uint8_t)v3);
        uint16_t v5 = ((uint16_t)((uint64_t)v2 * (uint64_t)(-3ll)));
        uint16_t v6 = ((uint16_t)((uint64_t)v4 * (uint64_t)(-77ll)));
        uint16_t v7 = ((uint16_t)((uint64_t)v5 + (uint64_t)v6));
        uint16_t v8 = ((uint16_t)((uint64_t)v2 * (uint64_t)(32767ll)));
        uint16_t v9 = ((uint16_t)((uint64_t)v7 + (uint64_t)v8));
        uint16_t v10 = ((uint16_t)((int16_t)v9 >> 15));
        uint64_t v11 = ((uint64_t)(uint16_t)v10);
        r = (uint64_t)(r + v11);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_61(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_61(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint64_t v2 = ((uint64_t)(uint8_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint64_t v4 = ((uint64_t)(int16_t)v3);
        int v5 = ((int64_t)v2 < (int64_t)(-32768ll));
        uint64_t v6 = ((uint64_t)(-32768ll));
        uint64_t v7 = (v5 ? v6 : v2);
        int v8 = ((int64_t)v7 > (int64_t)(32767ll));
        uint64_t v9 = ((uint64_t)(32767ll));
        uint64_t v10 = (v8 ? v9 : v7);
        r = (uint64_t)(r + v10);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_62(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_62(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint16_t v2 = (LD(16, b, i + 0));
        uint16_t v3 = ((uint16_t)((uint64_t)v1 * (uint64_t)(-3ll)));
        uint16_t v4 = ((uint16_t)((uint64_t)v2 * (uint64_t)(1ll)));
        uint16_t v5 = ((uint16_t)((uint64_t)v3 - (uint64_t)v4));
        uint16_t v6 = ((uint16_t)((int16_t)v5 >> 15));
        uint8_t v7 = ((uint8_t)v6);
        ST(8, d, i, v7);
    }
    return (int64_t)(0);
}
int64_t dsp_63(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_63(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint64_t v2 = ((uint64_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint64_t v4 = ((uint64_t)(uint8_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 * (uint64_t)(181ll)));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 * (uint64_t)(143ll)));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 - (uint64_t)v6));
        uint64_t v8 = ((uint64_t)((uint64_t)v2 * (uint64_t)(16384ll)));
        uint64_t v9 = ((uint64_t)((uint64_t)v7 - (uint64_t)v8));
        uint32_t v10 = ((uint32_t)v9);
        ST(32, d, i, v10);
    }
    return (int64_t)(0);
}
int64_t dsp_64(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_64(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint32_t v2 = ((uint32_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint32_t v4 = ((uint32_t)(uint8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)v4));
        int v6 = ((int32_t)v5 < (int32_t)(-128ll));
        uint32_t v7 = ((uint32_t)(-128ll));
        int v8 = ((int32_t)v5 >= (int32_t)(-128ll));
        uint32_t v9 = (v8 ? v5 : v7);
        int v10 = ((int32_t)v9 > (int32_t)(127ll));
        uint32_t v11 = ((uint32_t)(127ll));
        uint32_t v12 = (v10 ? v11 : v9);
        uint8_t v13 = ((uint8_t)v12);
        ST(8, d, i, v13);
    }
    return (int64_t)(0);
}
int64_t dsp_65(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_65(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint32_t v4 = ((uint32_t)(int16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)v4));
        uint32_t v6 = ((uint32_t)((int32_t)v5 >> 16));
        uint8_t v7 = ((uint8_t)v6);
        ST(8, d, i, v7);
    }
    return (int64_t)(0);
}
int64_t dsp_66(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_66(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint32_t v3 = (LD(32, b, i + 0));
        uint32_t v4 = ((uint32_t)((uint64_t)v2 * (uint64_t)(7ll)));
        ST(32, d, i, v4);
    }
    return (int64_t)(0);
}
int64_t dsp_67(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_67(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 3));
        uint32_t v2 = (LD(32, b, i + 2));
        uint32_t v3 = ((uint32_t)((uint64_t)v1 - (uint64_t)v2));
        uint32_t v4 = ((uint32_t)-(uint64_t)v3);
        int v5 = ((int32_t)v3 > (int32_t)(2ll));
        uint32_t v6 = (v5 ? v3 : v4);
        uint32_t v7 = ((uint32_t)((uint32_t)v6 >> 1));
        uint64_t v8 = ((uint64_t)(uint32_t)v7);
        r = (uint64_t)(r + v8);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_68(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_68(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 3));
        uint16_t v2 = ((uint16_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint16_t v4 = ((uint16_t)(int8_t)v3);
        int v5 = ((int16_t)v2 >= (int16_t)v4);
        uint16_t v6 = ((uint16_t)((uint64_t)v2 - (uint64_t)v4));
        uint16_t v7 = ((uint16_t)((uint64_t)v4 - (uint64_t)v2));
        uint16_t v8 = (v5 ? v7 : v6);
        int v9 = ((int16_t)v8 < (int16_t)(0ll));
        uint16_t v10 = ((uint16_t)(0ll));
        uint16_t v11 = (v9 ? v10 : v8);
        int v12 = ((int16_t)v11 > (int16_t)(255ll));
        uint16_t v13 = ((uint16_t)(255ll));
        int v14 = ((int16_t)v11 <= (int16_t)(255ll));
        uint16_t v15 = (v14 ? v11 : v13);
        uint8_t v16 = ((uint8_t)v15);
        ST(8, d, i, v16);
    }
    return (int64_t)(0);
}
int64_t dsp_69(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_69(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint32_t v1 = (LD(32, a, i + 3));
        uint64_t v2 = ((uint64_t)(int32_t)v1);
        uint32_t v3 = (LD(32, b, i + 0));
        uint64_t v4 = ((uint64_t)(int32_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 * (uint64_t)(32767ll)));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 * (uint64_t)(-32768ll)));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 + (uint64_t)v6));
        uint64_t v8 = ((uint64_t)((int64_t)v7 >> 2));
        r = (uint64_t)(r + v8);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_70(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_70(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 3));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 * (uint64_t)v2));
        uint64_t v4 = ((uint64_t)((uint64_t)v3 >> 16));
        int v5 = ((int64_t)v4 > (int64_t)(4294967295ll));
        uint64_t v6 = ((uint64_t)(4294967295ll));
        uint64_t v7 = (v5 ? v6 : v4);
        uint32_t v8 = ((uint32_t)v7);
        ST(32, d, i, v8);
    }
    return (int64_t)(0);
}
int64_t dsp_71(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_71(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint32_t v4 = ((uint32_t)(int16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        uint32_t v6 = ((uint32_t)-(uint64_t)v5);
        int v7 = ((int32_t)v5 < (int32_t)(0ll));
        uint32_t v8 = (v7 ? v6 : v5);
        uint32_t v9 = ((uint32_t)((int32_t)v8 >> 1));
        uint16_t v10 = ((uint16_t)v9);
        ST(16, d, i, v10);
    }
    return (int64_t)(0);
}
int64_t dsp_72(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_72(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint8_t v2 = (LD(8, b, i + 0));
        uint16_t v3 = ((uint16_t)(int8_t)v2);
        uint16_t v4 = ((uint16_t)((uint64_t)v3 * (uint64_t)v1));
        uint16_t v5 = ((uint16_t)((uint64_t)v1 + (uint64_t)v4));
        uint16_t v6 = ((uint16_t)((int16_t)v5 >> 7));
        uint64_t v7 = ((uint64_t)(int16_t)v6);
        r = (uint64_t)(r + v7);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_73(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_73(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 1));
        uint32_t v2 = (LD(32, b, i + 2));
        uint32_t v3 = ((uint32_t)((uint64_t)v1 - (uint64_t)v2));
        uint32_t v4 = ((uint32_t)((uint64_t)v2 - (uint64_t)v1));
        int v5 = ((int32_t)v3 >= (int32_t)(2ll));
        uint32_t v6 = (v5 ? v3 : v4);
        uint32_t v7 = ((uint32_t)((int32_t)v6 >> 15));
        uint8_t v8 = ((uint8_t)v7);
        ST(8, d, i, v8);
    }
    return (int64_t)(0);
}
int64_t dsp_74(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_74(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 2));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 - (uint64_t)v2));
        uint64_t v4 = ((uint64_t)((uint64_t)v2 - (uint64_t)v1));
        int v5 = ((int64_t)v3 >= (int64_t)(0ll));
        uint64_t v6 = (v5 ? v3 : v4);
        uint64_t v7 = ((uint64_t)((int64_t)v6 >> 8));
        r = (uint64_t)(r + v7);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_75(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_75(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint64_t v1 = (LD(64, a, i + 1));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 * (uint64_t)v2));
        uint64_t v4 = ((uint64_t)((uint64_t)v2 * (uint64_t)v2));
        uint64_t v5 = ((uint64_t)((uint64_t)v3 + (uint64_t)v4));
        uint64_t v6 = ((uint64_t)((uint64_t)v1 * (uint64_t)(-32768ll)));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 + (uint64_t)v6));
        uint64_t v8 = ((uint64_t)((int64_t)v7 >> 1));
        uint32_t v9 = ((uint32_t)v8);
        ST(32, d, i, v9);
    }
    return (int64_t)(0);
}
int64_t dsp_76(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_76(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 32; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint16_t v2 = ((uint16_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint16_t v4 = ((uint16_t)(uint8_t)v3);
        uint16_t v5 = ((uint16_t)((uint64_t)v4 * (uint64_t)v2));
        uint16_t v6 = ((uint16_t)((uint64_t)v2 + (uint64_t)v5));
        uint8_t v7 = ((uint8_t)v6);
        ST(8, d, i, v7);
    }
    return (int64_t)(0);
}
int64_t dsp_77(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_77(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 4; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint32_t v4 = ((uint32_t)(int16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 - (uint64_t)v2));
        int v7 = ((int32_t)v5 <= (int32_t)(0ll));
        uint32_t v8 = (v7 ? v6 : v5);
        uint32_t v9 = ((uint32_t)((int32_t)v8 >> 1));
        int v10 = ((int32_t)v9 >= (int32_t)(127ll));
        uint32_t v11 = ((uint32_t)(127ll));
        int v12 = ((int32_t)v9 < (int32_t)(127ll));
        uint32_t v13 = (v12 ? v9 : v11);
        int v14 = ((int32_t)v13 <= (int32_t)(-129ll));
        uint32_t v15 = ((uint32_t)(-128ll));
        int v16 = ((int32_t)v13 > (int32_t)(-129ll));
        uint32_t v17 = (v16 ? v13 : v15);
        uint8_t v18 = ((uint8_t)v17);
        ST(8, d, i, v18);
    }
    return (int64_t)(0);
}
int64_t dsp_78(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_78(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 8; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint32_t v2 = ((uint32_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint32_t v4 = ((uint32_t)(int8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 - (uint64_t)v2));
        int v7 = ((int32_t)v5 <= (int32_t)(0ll));
        uint32_t v8 = (v7 ? v6 : v5);
        uint32_t v9 = ((uint32_t)((int32_t)v8 >> 16));
        int v10 = ((int32_t)v9 <= (int32_t)(-1ll));
        uint32_t v11 = ((uint32_t)(0ll));
        int v12 = ((int32_t)v9 > (int32_t)(-1ll));
        uint32_t v13 = (v12 ? v9 : v11);
        int v14 = ((int32_t)v13 >= (int32_t)(255ll));
        uint32_t v15 = ((uint32_t)(255ll));
        uint32_t v16 = (v14 ? v15 : v13);
        uint8_t v17 = ((uint8_t)v16);
        ST(8, d, i, v17);
    }
    return (int64_t)(0);
}
int64_t dsp_79(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_79(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint32_t v2 = ((uint32_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint32_t v4 = ((uint32_t)(int8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)(32768ll)));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 * (uint64_t)v4));
        uint32_t v7 = ((uint32_t)((uint64_t)v5 + (uint64_t)v6));
        uint32_t v8 = ((uint32_t)((int32_t)v7 >> 1));
        int v9 = ((int32_t)v8 > (int32_t)(127ll));
        uint32_t v10 = ((uint32_t)(127ll));
        uint32_t v11 = (v9 ? v10 : v8);
        uint64_t v12 = ((uint64_t)(uint32_t)v11);
        r = (uint64_t)(r + v12);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_80(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_80(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint64_t v2 = ((uint64_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint64_t v4 = ((uint64_t)(int8_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 * (uint64_t)(7ll)));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 * (uint64_t)(-32768ll)));
        uint64_t v7 = ((uint64_t)((uint64_t)v5 + (uint64_t)v6));
        r = (uint64_t)(r + v7);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_81(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_81(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint32_t v2 = ((uint32_t)(int8_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint32_t v4 = ((uint32_t)(uint16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        uint32_t v6 = ((uint32_t)-(uint64_t)v5);
        int v7 = ((int32_t)v5 >= (int32_t)(0ll));
        uint32_t v8 = (v7 ? v5 : v6);
        uint64_t v9 = ((uint64_t)(int32_t)v8);
        r = (uint64_t)(r + v9);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_82(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_82(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint8_t v1 = (LD(8, a, i + 3));
        uint32_t v2 = ((uint32_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint32_t v4 = ((uint32_t)(uint8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)(7ll)));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 * (uint64_t)(143ll)));
        uint32_t v7 = ((uint32_t)((uint64_t)v5 + (uint64_t)v6));
        uint32_t v8 = ((uint32_t)((uint64_t)v2 * (uint64_t)(181ll)));
        uint32_t v9 = ((uint32_t)((uint64_t)v7 + (uint64_t)v8));
        uint32_t v10 = ((uint32_t)((int32_t)v9 >> 15));
        int v11 = ((int32_t)v10 <= (int32_t)(0ll));
        uint32_t v12 = ((uint32_t)(0ll));
        int v13 = ((int32_t)v10 > (int32_t)(0ll));
        uint32_t v14 = (v13 ? v10 : v12);
        int v15 = ((int32_t)v14 >= (int32_t)(65536ll));
        uint32_t v16 = ((uint32_t)(65536ll));
        uint32_t v17 = (v15 ? v16 : v14);
        uint16_t v18 = ((uint16_t)v17);
        ST(16, d, i, v18);
    }
    return (int64_t)(0);
}
int64_t dsp_83(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_83(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(int16_t)v1);
        uint32_t v3 = (LD(32, b, i + 0));
        uint32_t v4 = ((uint32_t)((uint64_t)v2 * (uint64_t)v3));
        uint32_t v5 = ((uint32_t)((int32_t)v4 >> 7));
        int v6 = ((int32_t)v5 <= (int32_t)(-128ll));
        uint32_t v7 = ((uint32_t)(-128ll));
        uint32_t v8 = (v6 ? v7 : v5);
        uint8_t v9 = ((uint8_t)v8);
        ST(8, d, i, v9);
    }
    return (int64_t)(0);
}
int64_t dsp_84(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_84(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 0));
        int v3 = ((int64_t)v1 < (int64_t)(0ll));
        uint64_t v4 = ((uint64_t)-(uint64_t)v1);
        uint64_t v5 = (v3 ? v4 : v1);
        uint32_t v6 = ((uint32_t)v5);
        ST(32, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_85(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_85(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 3));
        uint16_t v2 = (LD(16, b, i + 0));
        uint64_t v3 = ((uint64_t)(int16_t)v2);
        uint64_t v4 = ((uint64_t)((uint64_t)v3 * (uint64_t)v1));
        uint64_t v5 = ((uint64_t)((uint64_t)v1 - (uint64_t)v4));
        uint64_t v6 = ((uint64_t)((int64_t)v5 >> 8));
        int v7 = ((int64_t)v6 > (int64_t)(127ll));
        uint64_t v8 = ((uint64_t)(127ll));
        int v9 = ((int64_t)v6 <= (int64_t)(127ll));
        uint64_t v10 = (v9 ? v6 : v8);
        int v11 = ((int64_t)v10 <= (int64_t)(-125ll));
        uint64_t v12 = ((uint64_t)(-125ll));
        int v13 = ((int64_t)v10 > (int64_t)(-125ll));
        uint64_t v14 = (v13 ? v10 : v12);
        r = (uint64_t)(r + v14);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_86(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_86(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint32_t v4 = ((uint32_t)(int16_t)v3);
        r = (uint32_t)(r + v2);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_87(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_87(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint32_t v2 = ((uint32_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint32_t v4 = ((uint32_t)(int8_t)v3);
        int v5 = ((int32_t)v2 < (int32_t)(0ll));
        uint32_t v6 = ((uint32_t)-(uint64_t)v2);
        uint32_t v7 = (v5 ? v6 : v2);
        uint32_t v8 = ((uint32_t)((int32_t)v7 >> 4));
        uint64_t v9 = ((uint64_t)(uint32_t)v8);
        r = (uint64_t)(r + v9);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_88(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_88(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 1));
        uint16_t v2 = ((uint16_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint16_t v4 = ((uint16_t)(uint8_t)v3);
        uint16_t v5 = ((uint16_t)((uint64_t)v2 * (uint64_t)(143ll)));
        uint8_t v6 = ((uint8_t)v5);
        ST(8, d, i, v6);
    }
    return (int64_t)(0);
}
int64_t dsp_89(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_89(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 3));
        uint32_t v2 = (LD(32, b, i + 0));
        int v3 = ((uint32_t)v1 < (uint32_t)v2);
        uint32_t v4 = ((uint32_t)((uint64_t)v1 - (uint64_t)v2));
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v1));
        uint32_t v6 = (v3 ? v5 : v4);
        uint32_t v7 = ((uint32_t)((int32_t)v6 >> 7));
        int v8 = ((int32_t)v7 >= (int32_t)(65535ll));
        uint32_t v9 = ((uint32_t)(65535ll));
        uint32_t v10 = (v8 ? v9 : v7);
        int v11 = ((int32_t)v10 < (int32_t)(0ll));
        uint32_t v12 = ((uint32_t)(0ll));
        uint32_t v13 = (v11 ? v12 : v10);
        uint64_t v14 = ((uint64_t)(uint32_t)v13);
        r = (uint64_t)(r + v14);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_90(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_90(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint32_t v4 = ((uint32_t)(uint16_t)v3);
        uint64_t v5 = ((uint64_t)(uint32_t)v2);
        r = (uint64_t)(r + v5);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_91(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_91(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint32_t v4 = ((uint32_t)(uint16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 - (uint64_t)v2));
        int v7 = ((int32_t)v5 > (int32_t)(0ll));
        uint32_t v8 = (v7 ? v5 : v6);
        uint16_t v9 = ((uint16_t)v8);
        ST(16, d, i, v9);
    }
    return (int64_t)(0);
}
int64_t dsp_92(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_92(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(int16_t)v1);
        uint32_t v3 = (LD(32, b, i + 2));
        int v4 = ((int32_t)v2 < (int32_t)(0ll));
        uint32_t v5 = ((uint32_t)-(uint64_t)v2);
        uint32_t v6 = (v4 ? v5 : v2);
        uint8_t v7 = ((uint8_t)v6);
        ST(8, d, i, v7);
    }
    return (int64_t)(0);
}
int64_t dsp_93(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_93(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint32_t v2 = (LD(32, b, i + 0));
        uint32_t v3 = ((uint32_t)((uint64_t)v1 * (uint64_t)(7ll)));
        uint32_t v4 = ((uint32_t)((uint64_t)v2 * (uint64_t)(65535ll)));
        uint32_t v5 = ((uint32_t)((uint64_t)v3 + (uint64_t)v4));
        int v6 = ((int32_t)v5 <= (int32_t)(1ll));
        uint32_t v7 = ((uint32_t)(1ll));
        uint32_t v8 = (v6 ? v7 : v5);
        int v9 = ((int32_t)v8 >= (int32_t)(256ll));
        uint32_t v10 = ((uint32_t)(256ll));
        uint32_t v11 = (v9 ? v10 : v8);
        r = (uint32_t)(r + v11);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_94(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_94(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 3));
        uint64_t v2 = ((uint64_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint64_t v4 = ((uint64_t)(uint8_t)v3);
        uint64_t v5 = ((uint64_t)((uint64_t)v2 - (uint64_t)v4));
        uint64_t v6 = ((uint64_t)-(uint64_t)v5);
        int v7 = ((int64_t)v5 < (int64_t)(1ll));
        uint64_t v8 = (v7 ? v6 : v5);
        uint64_t v9 = ((uint64_t)((int64_t)v8 >> 15));
        int v10 = ((int64_t)v9 < (int64_t)(0ll));
        uint64_t v11 = ((uint64_t)(0ll));
        uint64_t v12 = (v10 ? v11 : v9);
        int v13 = ((int64_t)v12 >= (int64_t)(255ll));
        uint64_t v14 = ((uint64_t)(255ll));
        uint64_t v15 = (v13 ? v14 : v12);
        uint8_t v16 = ((uint8_t)v15);
        ST(8, d, i, v16);
    }
    return (int64_t)(0);
}
int64_t dsp_95(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_95(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint8_t v2 = (LD(8, b, i + 2));
        uint64_t v3 = ((uint64_t)(uint8_t)v2);
        uint64_t v4 = ((uint64_t)((uint64_t)v1 * (uint64_t)(32768ll)));
        uint64_t v5 = ((uint64_t)((uint64_t)v3 * (uint64_t)v3));
        uint64_t v6 = ((uint64_t)((uint64_t)v4 + (uint64_t)v5));
        int v7 = ((int64_t)v6 < (int64_t)(0ll));
        uint64_t v8 = ((uint64_t)(0ll));
        int v9 = ((int64_t)v6 >= (int64_t)(0ll));
        uint64_t v10 = (v9 ? v6 : v8);
        int v11 = ((int64_t)v10 >= (int64_t)(4294967295ll));
        uint64_t v12 = ((uint64_t)(4294967295ll));
        uint64_t v13 = (v11 ? v12 : v10);
        r = (uint64_t)(r + v13);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_96(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_96(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 3));
        uint64_t v2 = (LD(64, b, i + 2));
        int v3 = ((int64_t)v1 <= (int64_t)(0ll));
        uint64_t v4 = ((uint64_t)-(uint64_t)v1);
        uint64_t v5 = (v3 ? v4 : v1);
        uint64_t v6 = ((uint64_t)((uint64_t)v5 >> 1));
        int v7 = ((int64_t)v6 > (int64_t)(32766ll));
        uint64_t v8 = ((uint64_t)(32767ll));
        int v9 = ((int64_t)v6 <= (int64_t)(32766ll));
        uint64_t v10 = (v9 ? v6 : v8);
        int v11 = ((int64_t)v10 <= (int64_t)(-32768ll));
        uint64_t v12 = ((uint64_t)(-32768ll));
        int v13 = ((int64_t)v10 > (int64_t)(-32768ll));
        uint64_t v14 = (v13 ? v10 : v12);
        r = (uint64_t)(r + v14);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_97(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_97(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint32_t v2 = ((uint32_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint32_t v4 = ((uint32_t)(int8_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)(1ll)));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 * (uint64_t)(3ll)));
        uint32_t v7 = ((uint32_t)((uint64_t)v5 + (uint64_t)v6));
        uint32_t v8 = ((uint32_t)((uint32_t)v7 >> 16));
        int v9 = ((int32_t)v8 <= (int32_t)(3ll));
        uint32_t v10 = ((uint32_t)(3ll));
        uint32_t v11 = (v9 ? v10 : v8);
        int v12 = ((int32_t)v11 > (int32_t)(65535ll));
        uint32_t v13 = ((uint32_t)(65535ll));
        uint32_t v14 = (v12 ? v13 : v11);
        uint16_t v15 = ((uint16_t)v14);
        ST(16, d, i, v15);
    }
    return (int64_t)(0);
}
int64_t dsp_98(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_98(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 3));
        uint16_t v2 = ((uint16_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 2));
        uint16_t v4 = ((uint16_t)(int8_t)v3);
        uint16_t v5 = ((uint16_t)((uint64_t)v2 - (uint64_t)v4));
        uint16_t v6 = ((uint16_t)-(uint64_t)v5);
        int v7 = ((int16_t)v5 > (int16_t)(-2ll));
        uint16_t v8 = (v7 ? v5 : v6);
        int v9 = ((int16_t)v8 < (int16_t)(0ll));
        uint16_t v10 = ((uint16_t)(0ll));
        uint16_t v11 = (v9 ? v10 : v8);
        int v12 = ((int16_t)v11 > (int16_t)(255ll));
        uint16_t v13 = ((uint16_t)(255ll));
        int v14 = ((int16_t)v11 <= (int16_t)(255ll));
        uint16_t v15 = (v14 ? v11 : v13);
        uint64_t v16 = ((uint64_t)(int16_t)v15);
        r = (uint64_t)(r + v16);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_99(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_99(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint16_t v3 = (LD(16, b, i + 2));
        uint32_t v4 = ((uint32_t)(uint16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v2 * (uint64_t)v4));
        uint32_t v6 = ((uint32_t)((uint64_t)v4 * (uint64_t)(16384ll)));
        uint32_t v7 = ((uint32_t)((uint64_t)v5 + (uint64_t)v6));
        uint16_t v8 = ((uint16_t)v7);
        ST(16, d, i, v8);
    }
    return (int64_t)(0);
}
int64_t dsp_100(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_100(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 4; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint32_t v2 = ((uint32_t)(int16_t)v1);
        uint16_t v3 = (LD(16, b, i + 0));
        uint32_t v4 = ((uint32_t)(int16_t)v3);
        uint32_t v5 = ((uint32_t)((uint64_t)v4 * (uint64_t)v2));
        uint32_t v6 = ((uint32_t)((uint64_t)v2 + (uint64_t)v5));
        uint16_t v7 = ((uint16_t)v6);
        ST(16, d, i, v7);
    }
    return (int64_t)(0);
}
int64_t dsp_101(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_101(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = (LD(64, a, i + 0));
        uint64_t v2 = (LD(64, b, i + 2));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 - (uint64_t)v2));
        uint64_t v4 = ((uint64_t)-(uint64_t)v3);
        int v5 = ((int64_t)v3 < (int64_t)(2ll));
        uint64_t v6 = (v5 ? v4 : v3);
        int v7 = ((int64_t)v6 >= (int64_t)(4294967295ll));
        uint64_t v8 = ((uint64_t)(4294967295ll));
        uint64_t v9 = (v7 ? v8 : v6);
        uint32_t v10 = ((uint32_t)v9);
        ST(32, d, i, v10);
    }
    return (int64_t)(0);
}
int64_t dsp_102(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_102(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 8; i++) {
        uint64_t v1 = (LD(64, a, i + 3));
        uint64_t v2 = (LD(64, b, i + 0));
        uint64_t v3 = ((uint64_t)((uint64_t)v1 - (uint64_t)v2));
        uint64_t v4 = ((uint64_t)-(uint64_t)v3);
        int v5 = ((int64_t)v3 > (int64_t)(0ll));
        uint64_t v6 = (v5 ? v3 : v4);
        uint64_t v7 = ((uint64_t)((uint64_t)v6 >> 7));
        int v8 = ((int64_t)v7 >= (int64_t)(65535ll));
        uint64_t v9 = ((uint64_t)(65535ll));
        int v10 = ((int64_t)v7 < (int64_t)(65535ll));
        uint64_t v11 = (v10 ? v7 : v9);
        int v12 = ((int64_t)v11 <= (int64_t)(0ll));
        uint64_t v13 = ((uint64_t)(0ll));
        int v14 = ((int64_t)v11 > (int64_t)(0ll));
        uint64_t v15 = (v14 ? v11 : v13);
        uint16_t v16 = ((uint16_t)v15);
        ST(16, d, i, v16);
    }
    return (int64_t)(0);
}
int64_t dsp_103(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_103(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 0));
        uint16_t v2 = (LD(16, b, i + 0));
        int v3 = ((int16_t)v1 >= (int16_t)v2);
        uint16_t v4 = ((uint16_t)((uint64_t)v1 - (uint64_t)v2));
        uint16_t v5 = ((uint16_t)((uint64_t)v2 - (uint64_t)v1));
        uint16_t v6 = (v3 ? v4 : v5);
        uint16_t v7 = ((uint16_t)((int16_t)v6 >> 15));
        uint32_t v8 = ((uint32_t)(uint16_t)v7);
        r = (uint32_t)(r + v8);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_104(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_104(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = (LD(16, a, i + 1));
        uint32_t v2 = ((uint32_t)(uint16_t)v1);
        uint32_t v3 = (LD(32, b, i + 0));
        uint32_t v4 = ((uint32_t)((uint64_t)v3 * (uint64_t)v2));
        uint32_t v5 = ((uint32_t)((uint64_t)v2 - (uint64_t)v4));
        r = (uint32_t)(r + v5);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_105(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_105(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint16_t v2 = ((uint16_t)(uint8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint16_t v4 = ((uint16_t)(uint8_t)v3);
        uint16_t v5 = ((uint16_t)((uint64_t)v2 * (uint64_t)(77ll)));
        uint16_t v6 = ((uint16_t)((int16_t)v5 >> 15));
        int v7 = ((int16_t)v6 <= (int16_t)(-128ll));
        uint16_t v8 = ((uint16_t)(-128ll));
        uint16_t v9 = (v7 ? v8 : v6);
        uint8_t v10 = ((uint8_t)v9);
        ST(8, d, i, v10);
    }
    return (int64_t)(0);
}
int64_t dsp_106(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_106(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint64_t v2 = ((uint64_t)(int32_t)v1);
        uint32_t v3 = (LD(32, b, i + 2));
        uint64_t v4 = ((uint64_t)(int32_t)v3);
        int v5 = ((int64_t)v2 < (int64_t)(0ll));
        uint64_t v6 = ((uint64_t)-(uint64_t)v2);
        uint64_t v7 = (v5 ? v6 : v2);
        uint64_t v8 = ((uint64_t)((int64_t)v7 >> 16));
        int v9 = ((int64_t)v8 > (int64_t)(32768ll));
        uint64_t v10 = ((uint64_t)(32768ll));
        int v11 = ((int64_t)v8 <= (int64_t)(32768ll));
        uint64_t v12 = (v11 ? v8 : v10);
        int v13 = ((int64_t)v12 < (int64_t)(-32768ll));
        uint64_t v14 = ((uint64_t)(-32768ll));
        uint64_t v15 = (v13 ? v14 : v12);
        r = (uint64_t)(r + v15);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_107(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_107(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t r = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = (LD(8, a, i + 0));
        uint64_t v2 = ((uint64_t)(int8_t)v1);
        uint8_t v3 = (LD(8, b, i + 0));
        uint64_t v4 = ((uint64_t)(int8_t)v3);
        r = (uint64_t)(r + v2);
    }
    return (int64_t)((uint64_t)r);
}
int64_t dsp_108(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_108(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 3));
        uint32_t v2 = (LD(32, b, i + 2));
        uint32_t v3 = ((uint32_t)((uint64_t)v1 * (uint64_t)(-1ll)));
        uint32_t v4 = ((uint32_t)((uint64_t)v2 * (uint64_t)(255ll)));
        uint32_t v5 = ((uint32_t)((uint64_t)v3 + (uint64_t)v4));
        uint32_t v6 = ((uint32_t)((uint64_t)v1 * (uint64_t)(255ll)));
        uint32_t v7 = ((uint32_t)((uint64_t)v5 + (uint64_t)v6));
        uint8_t v8 = ((uint8_t)v7);
        ST(8, d, i, v8);
    }
    return (int64_t)(0);
}
int64_t dsp_109(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_dsp_109(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t r = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = (LD(32, a, i + 0));
        uint32_t v2 = (LD(32, b, i + 2));
        uint32_t v3 = ((uint32_t)((uint64_t)v1 * (uint64_t)(7ll)));
        uint32_t v4 = ((uint32_t)((uint32_t)v3 >> 8));
        int v5 = ((int32_t)v4 <= (int32_t)(0ll));
        uint32_t v6 = ((uint32_t)(0ll));
        int v7 = ((int32_t)v4 > (int32_t)(0ll));
        uint32_t v8 = (v7 ? v4 : v6);
        int v9 = ((int32_t)v8 >= (int32_t)(255ll));
        uint32_t v10 = ((uint32_t)(255ll));
        uint32_t v11 = (v9 ? v10 : v8);
        r = (uint32_t)(r + v11);
    }
    return (int64_t)((uint64_t)r);
}
typedef int64_t fn(const void *, const void *, void *, intptr_t, int64_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"dsp_0", dsp_0, ref_dsp_0},
    {"dsp_1", dsp_1, ref_dsp_1},
    {"dsp_2", dsp_2, ref_dsp_2},
    {"dsp_3", dsp_3, ref_dsp_3},
    {"dsp_4", dsp_4, ref_dsp_4},
    {"dsp_5", dsp_5, ref_dsp_5},
    {"dsp_6", dsp_6, ref_dsp_6},
    {"dsp_7", dsp_7, ref_dsp_7},
    {"dsp_8", dsp_8, ref_dsp_8},
    {"dsp_9", dsp_9, ref_dsp_9},
    {"dsp_10", dsp_10, ref_dsp_10},
    {"dsp_11", dsp_11, ref_dsp_11},
    {"dsp_12", dsp_12, ref_dsp_12},
    {"dsp_13", dsp_13, ref_dsp_13},
    {"dsp_14", dsp_14, ref_dsp_14},
    {"dsp_15", dsp_15, ref_dsp_15},
    {"dsp_16", dsp_16, ref_dsp_16},
    {"dsp_17", dsp_17, ref_dsp_17},
    {"dsp_18", dsp_18, ref_dsp_18},
    {"dsp_19", dsp_19, ref_dsp_19},
    {"dsp_20", dsp_20, ref_dsp_20},
    {"dsp_21", dsp_21, ref_dsp_21},
    {"dsp_22", dsp_22, ref_dsp_22},
    {"dsp_23", dsp_23, ref_dsp_23},
    {"dsp_24", dsp_24, ref_dsp_24},
    {"dsp_25", dsp_25, ref_dsp_25},
    {"dsp_26", dsp_26, ref_dsp_26},
    {"dsp_27", dsp_27, ref_dsp_27},
    {"dsp_28", dsp_28, ref_dsp_28},
    {"dsp_29", dsp_29, ref_dsp_29},
    {"dsp_30", dsp_30, ref_dsp_30},
    {"dsp_31", dsp_31, ref_dsp_31},
    {"dsp_32", dsp_32, ref_dsp_32},
    {"dsp_33", dsp_33, ref_dsp_33},
    {"dsp_34", dsp_34, ref_dsp_34},
    {"dsp_35", dsp_35, ref_dsp_35},
    {"dsp_36", dsp_36, ref_dsp_36},
    {"dsp_37", dsp_37, ref_dsp_37},
    {"dsp_38", dsp_38, ref_dsp_38},
    {"dsp_39", dsp_39, ref_dsp_39},
    {"dsp_40", dsp_40, ref_dsp_40},
    {"dsp_41", dsp_41, ref_dsp_41},
    {"dsp_42", dsp_42, ref_dsp_42},
    {"dsp_43", dsp_43, ref_dsp_43},
    {"dsp_44", dsp_44, ref_dsp_44},
    {"dsp_45", dsp_45, ref_dsp_45},
    {"dsp_46", dsp_46, ref_dsp_46},
    {"dsp_47", dsp_47, ref_dsp_47},
    {"dsp_48", dsp_48, ref_dsp_48},
    {"dsp_49", dsp_49, ref_dsp_49},
    {"dsp_50", dsp_50, ref_dsp_50},
    {"dsp_51", dsp_51, ref_dsp_51},
    {"dsp_52", dsp_52, ref_dsp_52},
    {"dsp_53", dsp_53, ref_dsp_53},
    {"dsp_54", dsp_54, ref_dsp_54},
    {"dsp_55", dsp_55, ref_dsp_55},
    {"dsp_56", dsp_56, ref_dsp_56},
    {"dsp_57", dsp_57, ref_dsp_57},
    {"dsp_58", dsp_58, ref_dsp_58},
    {"dsp_59", dsp_59, ref_dsp_59},
    {"dsp_60", dsp_60, ref_dsp_60},
    {"dsp_61", dsp_61, ref_dsp_61},
    {"dsp_62", dsp_62, ref_dsp_62},
    {"dsp_63", dsp_63, ref_dsp_63},
    {"dsp_64", dsp_64, ref_dsp_64},
    {"dsp_65", dsp_65, ref_dsp_65},
    {"dsp_66", dsp_66, ref_dsp_66},
    {"dsp_67", dsp_67, ref_dsp_67},
    {"dsp_68", dsp_68, ref_dsp_68},
    {"dsp_69", dsp_69, ref_dsp_69},
    {"dsp_70", dsp_70, ref_dsp_70},
    {"dsp_71", dsp_71, ref_dsp_71},
    {"dsp_72", dsp_72, ref_dsp_72},
    {"dsp_73", dsp_73, ref_dsp_73},
    {"dsp_74", dsp_74, ref_dsp_74},
    {"dsp_75", dsp_75, ref_dsp_75},
    {"dsp_76", dsp_76, ref_dsp_76},
    {"dsp_77", dsp_77, ref_dsp_77},
    {"dsp_78", dsp_78, ref_dsp_78},
    {"dsp_79", dsp_79, ref_dsp_79},
    {"dsp_80", dsp_80, ref_dsp_80},
    {"dsp_81", dsp_81, ref_dsp_81},
    {"dsp_82", dsp_82, ref_dsp_82},
    {"dsp_83", dsp_83, ref_dsp_83},
    {"dsp_84", dsp_84, ref_dsp_84},
    {"dsp_85", dsp_85, ref_dsp_85},
    {"dsp_86", dsp_86, ref_dsp_86},
    {"dsp_87", dsp_87, ref_dsp_87},
    {"dsp_88", dsp_88, ref_dsp_88},
    {"dsp_89", dsp_89, ref_dsp_89},
    {"dsp_90", dsp_90, ref_dsp_90},
    {"dsp_91", dsp_91, ref_dsp_91},
    {"dsp_92", dsp_92, ref_dsp_92},
    {"dsp_93", dsp_93, ref_dsp_93},
    {"dsp_94", dsp_94, ref_dsp_94},
    {"dsp_95", dsp_95, ref_dsp_95},
    {"dsp_96", dsp_96, ref_dsp_96},
    {"dsp_97", dsp_97, ref_dsp_97},
    {"dsp_98", dsp_98, ref_dsp_98},
    {"dsp_99", dsp_99, ref_dsp_99},
    {"dsp_100", dsp_100, ref_dsp_100},
    {"dsp_101", dsp_101, ref_dsp_101},
    {"dsp_102", dsp_102, ref_dsp_102},
    {"dsp_103", dsp_103, ref_dsp_103},
    {"dsp_104", dsp_104, ref_dsp_104},
    {"dsp_105", dsp_105, ref_dsp_105},
    {"dsp_106", dsp_106, ref_dsp_106},
    {"dsp_107", dsp_107, ref_dsp_107},
    {"dsp_108", dsp_108, ref_dsp_108},
    {"dsp_109", dsp_109, ref_dsp_109},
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
    printf("int_dsp: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
