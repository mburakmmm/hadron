/* Reference loops and checks of cond_red.hir (generated file). */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#pragma STDC FP_CONTRACT OFF
#define LD(w, p, i) ({ uint##w##_t v_; memcpy(&v_, (const char *)(p) + (i) * (w / 8), w / 8); v_; })
#define ST(w, p, i, x) do { uint##w##_t v_ = (uint##w##_t)(x); memcpy((char *)(p) + (i) * (w / 8), &v_, w / 8); } while (0)
int64_t red_0(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_0(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    uint64_t s1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 <= (uint8_t)(-128);
        uint64_t v4 = (uint64_t)((uint64_t)s0 | (uint64_t)(-1ll));
        s0 = v3 ? v4 : s0;
        uint64_t v5 = (uint64_t)(int8_t)v2;
        uint64_t v6 = (uint64_t)((uint64_t)s1 ^ (uint64_t)v5);
        s1 = v3 ? s1 : v6;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_1(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_1(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    float s0 = 1.0f;
    for (intptr_t i = 0; i < n; i++) {
        float v1 = ((float *)a)[i + 0];
        float v2 = ((float *)b)[i + 0];
        float v3 = v2 + v1;
        float v4 = sqrtf(v3);
        s0 = s0 + v4;
    }
    uint64_t out = 0;
    { uint32_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_2(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_2(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    float s0 = -0.0f;
    for (intptr_t i = 0; i < n; i++) {
        float v1 = ((float *)a)[i + 0];
        float v2 = ((float *)b)[i + 0];
        float v3 = sqrtf(v1);
        s0 = v3 + s0;
    }
    uint64_t out = 0;
    { uint32_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_3(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_3(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 0);
        uint16_t v2 = LD(16, b, i + 3);
        int v3 = (int16_t)v1 < (int16_t)(100);
        uint16_t v4 = (uint16_t)((uint64_t)s0 * (uint64_t)v1);
        s0 = v3 ? s0 : v4;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_4(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_4(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.5;
    for (intptr_t i = 0; i < 8; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 2];
        double v3 = v1 + v1;
        double v4 = v3 - v2;
        double v5 = v3 * v4;
        double v6 = -v3;
        s0 = s0 + v6;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_5(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_5(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 == (uint8_t)(1);
        uint8_t v4 = v3 ? v1 : v2;
        ST(8, d, i, v4);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_6(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_6(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.5;
    double s1 = 0.0;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v2 - v1;
        double v4 = v2 - v3;
        double v5 = v1 + v3;
        double v6 = sqrt(v2);
        double v7 = v1 * v3;
        s0 = s0 - v7;
        s1 = s1 + v6;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    { uint64_t u; memcpy(&u, &s1, sizeof u); if (s1 != s1) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_7(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_7(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    float s0 = 1.5f;
    for (intptr_t i = 0; i < n; i++) {
        float v1 = ((float *)a)[i + 0];
        float v2 = ((float *)b)[i + 0];
        float v3 = v2 - v1;
        float v4 = v2 + v3;
        float v5 = v4 * v1;
        float v6 = sqrtf(v3);
        s0 = s0 + v6;
    }
    uint64_t out = 0;
    { uint32_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_8(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_8(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    float s0 = -0.0f;
    float s1 = -0.0f;
    for (intptr_t i = 0; i < n; i++) {
        float v1 = ((float *)a)[i + 0];
        float v2 = ((float *)b)[i + 0];
        float v3 = v2 - v2;
        float v4 = -v2;
        s0 = s0 + v4;
        s1 = s1 + v3;
    }
    uint64_t out = 0;
    { uint32_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    { uint32_t u; memcpy(&u, &s1, sizeof u); if (s1 != s1) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_9(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_9(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (uint8_t)v1 > (uint8_t)(127);
        uint64_t v4 = (uint64_t)v3;
        s0 = (uint64_t)(s0 + v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_10(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_10(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    uint64_t s1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = LD(64, a, i + 0);
        uint64_t v2 = LD(64, b, i + 0);
        int v3 = (uint64_t)v1 <= (uint64_t)(3);
        uint64_t v4 = (uint64_t)((uint64_t)s0 ^ (uint64_t)v1);
        s0 = v3 ? v4 : s0;
        uint64_t v5 = (uint64_t)((uint64_t)s1 + (uint64_t)(1ll));
        s1 = v3 ? s1 : v5;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_11(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_11(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.0;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 2];
        double v3 = v1 * v2;
        double v4 = v1 * v1;
        double v5 = v4 + v1;
        double v6 = v3 * v5;
        s0 = v6 * s0;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_12(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_12(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 != (uint8_t)(-1);
        int v4 = (uint8_t)v1 != (uint8_t)v2;
        int v5 = v3 | v4;
        uint16_t v6 = (uint16_t)(uint8_t)v1;
        uint16_t v7 = (uint16_t)(100);
        uint16_t v8 = v5 ? v6 : v7;
        ST(16, d, i, v8);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_13(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_13(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    for (intptr_t i = 0; i < 8; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 > (uint8_t)(1);
        uint32_t v4 = (uint32_t)v3;
        s0 = (uint32_t)(s0 | v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_14(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_14(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (int8_t)v1 < (int8_t)(127);
        uint16_t v4 = (uint16_t)(uint8_t)v2;
        uint16_t v5 = (uint16_t)((uint64_t)s0 + (uint64_t)v4);
        s0 = v3 ? v5 : s0;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_15(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_15(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.0;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 2];
        double v3 = v2 + v1;
        double v4 = v2 + v3;
        double v5 = sqrt(v1);
        double v6 = v3 - v2;
        double v7 = v3 - v4;
        double v8 = v3 * v2;
        s0 = s0 + v8;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_16(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_16(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.5;
    double s1 = 1.5;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v2 + v1;
        double v4 = v3 + v3;
        double v5 = sqrt(v1);
        double v6 = v1 + v5;
        double v7 = v5 + v6;
        s0 = s0 + v7;
        s1 = v6 * s1;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    { uint64_t u; memcpy(&u, &s1, sizeof u); if (s1 != s1) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_17(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_17(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (int8_t)v1 <= (int8_t)v2;
        uint16_t v4 = (uint16_t)(100);
        uint16_t v5 = (uint16_t)(-1);
        uint16_t v6 = v3 ? v4 : v5;
        ST(16, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_18(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_18(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (int8_t)v1 >= (int8_t)(127);
        uint64_t v4 = (uint64_t)v3;
        s0 = (uint64_t)(s0 | v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_19(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_19(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint16_t v1 = LD(16, a, i + 1);
        uint16_t v2 = LD(16, b, i + 0);
        int v3 = (uint16_t)v1 == (uint16_t)(-128);
        uint8_t v4 = (uint8_t)(7);
        uint8_t v5 = (uint8_t)(1);
        uint8_t v6 = v3 ? v4 : v5;
        ST(8, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_20(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_20(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.0;
    double s1 = 1.0;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v1 - v1;
        double v4 = v1 + v3;
        double v5 = v4 - v1;
        double v6 = v2 * v3;
        double v7 = -v3;
        double v8 = v6 - v6;
        s0 = s0 + v8;
        s1 = v7 * s1;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    { uint64_t u; memcpy(&u, &s1, sizeof u); if (s1 != s1) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_21(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_21(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint16_t v1 = LD(16, a, i + 1);
        uint16_t v2 = LD(16, b, i + 0);
        int v3 = (int16_t)v1 >= (int16_t)(100);
        uint32_t v4 = (uint32_t)(0);
        uint32_t v5 = (uint32_t)(1);
        uint32_t v6 = v3 ? v4 : v5;
        ST(32, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_22(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_22(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    float s0 = 1.5f;
    float s1 = 1.5f;
    for (intptr_t i = 0; i < n; i++) {
        float v1 = ((float *)a)[i + 0];
        float v2 = ((float *)b)[i + 0];
        float v3 = v2 * v1;
        float v4 = v3 + v1;
        s0 = s0 + v4;
        s1 = s1 - v3;
    }
    uint64_t out = 0;
    { uint32_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    { uint32_t u; memcpy(&u, &s1, sizeof u); if (s1 != s1) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_23(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_23(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 > (uint8_t)(3);
        uint32_t v4 = (uint32_t)(int8_t)v1;
        uint32_t v5 = (uint32_t)((uint64_t)s0 ^ (uint64_t)v4);
        s0 = v3 ? v5 : s0;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_24(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_24(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.0;
    for (intptr_t i = 0; i < 8; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v1 - v2;
        double v4 = -v3;
        s0 = s0 + v4;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_25(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_25(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint8_t s0 = (uint8_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (uint8_t)v1 < (uint8_t)v2;
        uint8_t v4 = (uint8_t)((uint64_t)s0 + (uint64_t)(77ll));
        s0 = v3 ? s0 : v4;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_26(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_26(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    float s0 = 1.0f;
    for (intptr_t i = 0; i < 16; i++) {
        float v1 = ((float *)a)[i + 0];
        float v2 = ((float *)b)[i + 2];
        float v3 = v2 * v2;
        float v4 = v3 - v1;
        s0 = s0 + v4;
    }
    uint64_t out = 0;
    { uint32_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_27(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_27(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 0.0;
    double s1 = 1.5;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = -v1;
        double v4 = v3 * v1;
        double v5 = v4 * v4;
        double v6 = -v2;
        s0 = v6 + s0;
        s1 = s1 - v5;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    { uint64_t u; memcpy(&u, &s1, sizeof u); if (s1 != s1) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_28(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_28(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 1);
        uint16_t v2 = LD(16, b, i + 0);
        int v3 = (uint16_t)v1 < (uint16_t)(100);
        int v4 = (int16_t)v1 > (int16_t)(-1);
        int v5 = v3 | v4;
        uint16_t v6 = (uint16_t)v5;
        s0 = (uint16_t)(s0 ^ v6);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_29(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_29(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint8_t s0 = (uint8_t)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (uint8_t)v1 > (uint8_t)(0);
        uint8_t v4 = (uint8_t)v3;
        s0 = (uint8_t)(s0 + v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_30(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_30(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 8; i++) {
        uint32_t v1 = LD(32, a, i + 1);
        uint32_t v2 = LD(32, b, i + 3);
        int v3 = (int32_t)v1 < (int32_t)(0);
        uint64_t v4 = (uint64_t)(100);
        uint64_t v5 = (uint64_t)(uint32_t)v1;
        uint64_t v6 = v3 ? v4 : v5;
        ST(64, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_31(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_31(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint8_t s0 = (uint8_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (int8_t)v1 > (int8_t)(-1);
        uint8_t v4 = (uint8_t)((uint64_t)s0 | (uint64_t)v2);
        s0 = v3 ? v4 : s0;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_32(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_32(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < 32; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (uint8_t)v1 > (uint8_t)(0);
        int v4 = (uint8_t)v1 >= (uint8_t)(0);
        int v5 = v3 | v4;
        uint64_t v6 = (uint64_t)((uint64_t)s0 + (uint64_t)(1ll));
        s0 = v5 ? v6 : s0;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_33(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_33(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = LD(64, a, i + 0);
        uint64_t v2 = LD(64, b, i + 3);
        int v3 = (int64_t)v1 > (int64_t)(0);
        uint64_t v4 = (uint64_t)v3;
        s0 = (uint64_t)(s0 + v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_34(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_34(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    uint16_t s1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 1);
        uint16_t v2 = LD(16, b, i + 0);
        int v3 = (uint16_t)v1 < (uint16_t)(-1);
        int v4 = (int16_t)v1 < (int16_t)v2;
        int v5 = v3 & v4;
        uint16_t v6 = (uint16_t)((uint64_t)s0 | (uint64_t)v2);
        s0 = v5 ? v6 : s0;
        uint16_t v7 = (uint16_t)((uint64_t)s1 | (uint64_t)(200ll));
        s1 = v5 ? v7 : s1;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_35(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_35(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = LD(32, a, i + 0);
        uint32_t v2 = LD(32, b, i + 0);
        int v3 = (uint32_t)v1 == (uint32_t)(100);
        uint64_t v4 = (uint64_t)v3;
        s0 = (uint64_t)(s0 + v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_36(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_36(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    uint16_t s1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 0);
        uint16_t v2 = LD(16, b, i + 0);
        int v3 = (int16_t)v1 > (int16_t)(0);
        uint16_t v4 = (uint16_t)((uint64_t)s0 * (uint64_t)v2);
        s0 = v3 ? v4 : s0;
        uint16_t v5 = (uint16_t)((uint64_t)s1 ^ (uint64_t)v2);
        s1 = v3 ? v5 : s1;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_37(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_37(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    for (intptr_t i = 0; i < 8; i++) {
        uint32_t v1 = LD(32, a, i + 0);
        uint32_t v2 = LD(32, b, i + 0);
        int v3 = (uint32_t)v1 < (uint32_t)(0);
        int v4 = (int32_t)v1 >= (int32_t)(-128);
        int v5 = v3 & v4;
        uint32_t v6 = (uint32_t)v5;
        s0 = (uint32_t)(s0 ^ v6);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_38(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_38(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 32; i++) {
        uint16_t v1 = LD(16, a, i + 0);
        uint16_t v2 = LD(16, b, i + 3);
        int v3 = (int16_t)v1 <= (int16_t)(3);
        uint32_t v4 = (uint32_t)(100);
        uint32_t v5 = (uint32_t)(-2);
        uint32_t v6 = v3 ? v4 : v5;
        ST(32, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_39(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_39(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 0);
        uint16_t v2 = LD(16, b, i + 3);
        int v3 = (int16_t)v1 > (int16_t)(0);
        int v4 = (uint16_t)v1 != (uint16_t)(1);
        int v5 = v3 & v4;
        uint32_t v6 = (uint32_t)v5;
        s0 = (uint32_t)(s0 + v6);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_40(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_40(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 24; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 == (uint8_t)(0);
        uint8_t v4 = (uint8_t)(7);
        uint8_t v5 = v3 ? v4 : v1;
        ST(8, d, i, v5);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_41(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_41(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = LD(32, a, i + 0);
        uint32_t v2 = LD(32, b, i + 0);
        int v3 = (uint32_t)v1 <= (uint32_t)(1);
        uint64_t v4 = (uint64_t)v3;
        s0 = (uint64_t)(s0 + v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_42(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_42(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.0;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v2 * v1;
        double v4 = v3 + v1;
        double v5 = v3 * v4;
        double v6 = v1 - v2;
        s0 = s0 + v6;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_43(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_43(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    uint64_t s1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 0);
        uint16_t v2 = LD(16, b, i + 0);
        int v3 = (int16_t)v1 >= (int16_t)(1);
        uint64_t v4 = (uint64_t)((uint64_t)s0 * (uint64_t)(3ll));
        s0 = v3 ? v4 : s0;
        uint64_t v5 = (uint64_t)(uint16_t)v2;
        uint64_t v6 = (uint64_t)((uint64_t)s1 & (uint64_t)v5);
        s1 = v3 ? v6 : s1;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_44(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_44(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    uint64_t s1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 0);
        uint16_t v2 = LD(16, b, i + 3);
        int v3 = (uint16_t)v1 == (uint16_t)(-1);
        uint64_t v4 = (uint64_t)((uint64_t)s0 + (uint64_t)(77ll));
        s0 = v3 ? v4 : s0;
        uint64_t v5 = (uint64_t)(uint16_t)v2;
        uint64_t v6 = (uint64_t)((uint64_t)s1 + (uint64_t)v5);
        s1 = v3 ? v6 : s1;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_45(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_45(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = -0.0;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v1 * v2;
        double v4 = v3 - v2;
        double v5 = v1 + v2;
        double v6 = -v2;
        double v7 = v3 + v4;
        double v8 = v3 - v4;
        s0 = v8 * s0;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_46(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_46(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint8_t s0 = (uint8_t)k64;
    for (intptr_t i = 0; i < 32; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 > (uint8_t)(1);
        uint8_t v4 = (uint8_t)((uint64_t)s0 & (uint64_t)v1);
        s0 = v3 ? v4 : s0;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_47(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_47(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = LD(32, a, i + 0);
        uint32_t v2 = LD(32, b, i + 0);
        int v3 = (uint32_t)v1 < (uint32_t)v2;
        int v4 = (int32_t)v1 <= (int32_t)(-128);
        int v5 = v3 | v4;
        uint8_t v6 = (uint8_t)(-1);
        uint8_t v7 = (uint8_t)(-1);
        uint8_t v8 = v5 ? v6 : v7;
        ST(8, d, i, v8);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_48(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_48(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 0);
        uint16_t v2 = LD(16, b, i + 0);
        int v3 = (uint16_t)v1 == (uint16_t)v2;
        uint32_t v4 = (uint32_t)v3;
        s0 = (uint32_t)(s0 + v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_49(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_49(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint8_t s0 = (uint8_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (int8_t)v1 > (int8_t)(3);
        uint8_t v4 = (uint8_t)v3;
        s0 = (uint8_t)(s0 | v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_50(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_50(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint8_t s0 = (uint8_t)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 != (uint8_t)(0);
        uint8_t v4 = (uint8_t)((uint64_t)s0 * (uint64_t)(5ll));
        s0 = v3 ? v4 : s0;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_51(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_51(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    uint16_t s1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 <= (uint8_t)(0);
        uint16_t v4 = (uint16_t)(uint8_t)v1;
        uint16_t v5 = (uint16_t)((uint64_t)s0 * (uint64_t)v4);
        s0 = v3 ? v5 : s0;
        uint16_t v6 = (uint16_t)(int8_t)v2;
        uint16_t v7 = (uint16_t)((uint64_t)s1 | (uint64_t)v6);
        s1 = v3 ? s1 : v7;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_52(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_52(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint16_t v1 = LD(16, a, i + 0);
        uint16_t v2 = LD(16, b, i + 3);
        int v3 = (int16_t)v1 <= (int16_t)(0);
        uint64_t v4 = (uint64_t)((uint64_t)s0 + (uint64_t)(200ll));
        s0 = v3 ? s0 : v4;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_53(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_53(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    for (intptr_t i = 0; i < 32; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 <= (uint8_t)(127);
        uint32_t v4 = (uint32_t)v3;
        s0 = (uint32_t)(s0 | v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_54(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_54(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    float s0 = 1.0f;
    for (intptr_t i = 0; i < 24; i++) {
        float v1 = ((float *)a)[i + 0];
        float v2 = ((float *)b)[i + 0];
        float v3 = v1 - v1;
        float v4 = sqrtf(v2);
        float v5 = v4 + v2;
        float v6 = v1 - v1;
        float v7 = v1 * v5;
        float v8 = v7 - v1;
        s0 = s0 + v8;
    }
    uint64_t out = 0;
    { uint32_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_55(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_55(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = LD(64, a, i + 0);
        uint64_t v2 = LD(64, b, i + 0);
        int v3 = (uint64_t)v1 <= (uint64_t)(127);
        uint32_t v4 = (uint32_t)(7);
        uint32_t v5 = (uint32_t)(-2);
        uint32_t v6 = v3 ? v4 : v5;
        ST(32, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_56(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_56(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    float s0 = 1.5f;
    for (intptr_t i = 0; i < n; i++) {
        float v1 = ((float *)a)[i + 0];
        float v2 = ((float *)b)[i + 2];
        float v3 = v2 - v1;
        s0 = s0 + v3;
    }
    uint64_t out = 0;
    { uint32_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_57(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_57(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.0;
    double s1 = 1.5;
    for (intptr_t i = 0; i < 32; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 2];
        double v3 = v2 - v2;
        double v4 = v1 * v3;
        double v5 = v1 - v2;
        double v6 = v4 * v2;
        double v7 = v1 * v2;
        s0 = v7 + s0;
        s1 = s1 + v6;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    { uint64_t u; memcpy(&u, &s1, sizeof u); if (s1 != s1) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_58(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_58(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint8_t s0 = (uint8_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 <= (uint8_t)(127);
        uint8_t v4 = (uint8_t)((uint64_t)s0 ^ (uint64_t)(5ll));
        s0 = v3 ? v4 : s0;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_59(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_59(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (int8_t)v1 <= (int8_t)(127);
        int v4 = (uint8_t)v1 <= (uint8_t)(127);
        int v5 = v3 & v4;
        uint32_t v6 = (uint32_t)(int8_t)v2;
        uint32_t v7 = (uint32_t)(uint8_t)v1;
        uint32_t v8 = v5 ? v6 : v7;
        ST(32, d, i, v8);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_60(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_60(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 8; i++) {
        uint32_t v1 = LD(32, a, i + 0);
        uint32_t v2 = LD(32, b, i + 0);
        int v3 = (uint32_t)v1 >= (uint32_t)(-1);
        uint32_t v4 = (uint32_t)(7);
        uint32_t v5 = v3 ? v4 : v2;
        ST(32, d, i, v5);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_61(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_61(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (uint8_t)v1 != (uint8_t)(3);
        uint16_t v4 = (uint16_t)((uint64_t)s0 * (uint64_t)(200ll));
        s0 = v3 ? s0 : v4;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_62(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_62(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (uint8_t)v1 >= (uint8_t)(-1);
        uint32_t v4 = (uint32_t)v3;
        s0 = (uint32_t)(s0 ^ v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_63(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_63(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t v1 = LD(16, a, i + 1);
        uint16_t v2 = LD(16, b, i + 0);
        int v3 = (uint16_t)v1 < (uint16_t)(-1);
        uint16_t v4 = (uint16_t)(100);
        uint16_t v5 = (uint16_t)(0);
        uint16_t v6 = v3 ? v4 : v5;
        ST(16, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_64(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_64(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    uint64_t s1 = (uint64_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (int8_t)v1 > (int8_t)(0);
        uint64_t v4 = (uint64_t)((uint64_t)s0 ^ (uint64_t)(200ll));
        s0 = v3 ? s0 : v4;
        uint64_t v5 = (uint64_t)((uint64_t)s1 & (uint64_t)(77ll));
        s1 = v3 ? s1 : v5;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_65(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_65(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint32_t v1 = LD(32, a, i + 0);
        uint32_t v2 = LD(32, b, i + 3);
        int v3 = (uint32_t)v1 != (uint32_t)(1);
        uint64_t v4 = (uint64_t)(uint32_t)v1;
        uint64_t v5 = (uint64_t)((uint64_t)s0 & (uint64_t)v4);
        s0 = v3 ? s0 : v5;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_66(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_66(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (int8_t)v1 >= (int8_t)(100);
        uint16_t v4 = (uint16_t)v3;
        s0 = (uint16_t)(s0 + v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_67(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_67(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 < (uint8_t)(100);
        uint32_t v4 = (uint32_t)(1);
        uint32_t v5 = (uint32_t)(int8_t)v2;
        uint32_t v6 = v3 ? v4 : v5;
        ST(32, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_68(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_68(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.0;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v1 + v2;
        double v4 = v3 + v3;
        double v5 = v1 - v2;
        double v6 = v4 + v1;
        s0 = s0 - v6;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_69(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_69(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint16_t s0 = (uint16_t)k64;
    uint16_t s1 = (uint16_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (int8_t)v1 >= (int8_t)(100);
        int v4 = (int8_t)v1 < (int8_t)(100);
        int v5 = v3 & v4;
        uint16_t v6 = (uint16_t)((uint64_t)s0 | (uint64_t)(-1ll));
        s0 = v5 ? v6 : s0;
        uint16_t v7 = (uint16_t)((uint64_t)s1 ^ (uint64_t)(1ll));
        s1 = v5 ? v7 : s1;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_70(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_70(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.0;
    double s1 = 1.5;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = -v2;
        double v4 = v2 * v3;
        s0 = v4 + s0;
        s1 = s1 + v3;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    { uint64_t u; memcpy(&u, &s1, sizeof u); if (s1 != s1) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_71(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_71(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 1);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (uint8_t)v1 != (uint8_t)(127);
        uint16_t v4 = (uint16_t)(7);
        uint16_t v5 = (uint16_t)(uint8_t)v2;
        uint16_t v6 = v3 ? v4 : v5;
        ST(16, d, i, v6);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_72(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_72(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint64_t s0 = (uint64_t)k64;
    for (intptr_t i = 0; i < 16; i++) {
        uint64_t v1 = LD(64, a, i + 1);
        uint64_t v2 = LD(64, b, i + 0);
        int v3 = (int64_t)v1 >= (int64_t)(127);
        uint64_t v4 = (uint64_t)v3;
        s0 = (uint64_t)(s0 ^ v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_73(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_73(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t v1 = LD(32, a, i + 1);
        uint32_t v2 = LD(32, b, i + 0);
        int v3 = (uint32_t)v1 > (uint32_t)(-128);
        uint32_t v4 = (uint32_t)v3;
        s0 = (uint32_t)(s0 + v4);
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    return (int64_t)out;
}
int64_t red_74(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_74(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = 1.5;
    for (intptr_t i = 0; i < 32; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v1 + v2;
        s0 = s0 + v3;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_75(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_75(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t v1 = LD(64, a, i + 0);
        uint64_t v2 = LD(64, b, i + 0);
        int v3 = (uint64_t)v1 <= (uint64_t)(100);
        int v4 = (uint64_t)v1 == (uint64_t)(-128);
        int v5 = v3 & v4;
        uint32_t v6 = (uint32_t)(0);
        uint32_t v7 = (uint32_t)(0);
        uint32_t v8 = v5 ? v6 : v7;
        ST(32, d, i, v8);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_76(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_76(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    for (intptr_t i = 0; i < 8; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 3);
        int v3 = (uint8_t)v1 >= (uint8_t)(1);
        int v4 = (uint8_t)v1 == (uint8_t)(3);
        int v5 = v3 | v4;
        uint32_t v6 = (uint32_t)(uint8_t)v1;
        uint32_t v7 = (uint32_t)(uint8_t)v2;
        uint32_t v8 = v5 ? v6 : v7;
        ST(32, d, i, v8);
    }
    uint64_t out = 0;
    return (int64_t)out;
}
int64_t red_77(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_77(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = -0.0;
    for (intptr_t i = 0; i < 24; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 0];
        double v3 = v1 * v2;
        double v4 = sqrt(v1);
        double v5 = v4 - v4;
        double v6 = sqrt(v2);
        s0 = s0 - v6;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
int64_t red_78(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_78(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    uint32_t s0 = (uint32_t)k64;
    uint32_t s1 = (uint32_t)k64;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v1 = LD(8, a, i + 0);
        uint8_t v2 = LD(8, b, i + 0);
        int v3 = (int8_t)v1 >= (int8_t)(-1);
        int v4 = (int8_t)v1 >= (int8_t)v2;
        int v5 = v3 | v4;
        uint32_t v6 = (uint32_t)(int8_t)v1;
        uint32_t v7 = (uint32_t)((uint64_t)s0 & (uint64_t)v6);
        s0 = v5 ? s0 : v7;
        uint32_t v8 = (uint32_t)((uint64_t)s1 + (uint64_t)(3ll));
        s1 = v5 ? s1 : v8;
    }
    uint64_t out = 0;
    out = (out << 9 | out >> 55) ^ s0;
    out = (out << 9 | out >> 55) ^ s1;
    return (int64_t)out;
}
int64_t red_79(const void *, const void *, void *, intptr_t, int64_t);
static int64_t ref_red_79(const void *a, const void *b, void *d, intptr_t n, int64_t k64) {
    (void)a; (void)b; (void)d; (void)n; (void)k64;
    double s0 = -0.0;
    for (intptr_t i = 0; i < n; i++) {
        double v1 = ((double *)a)[i + 0];
        double v2 = ((double *)b)[i + 2];
        double v3 = v2 - v1;
        double v4 = -v2;
        s0 = v4 + s0;
    }
    uint64_t out = 0;
    { uint64_t u; memcpy(&u, &s0, sizeof u); if (s0 != s0) u = 1; out = (out << 9 | out >> 55) ^ u; }
    return (int64_t)out;
}
typedef int64_t fn(const void *, const void *, void *, intptr_t, int64_t);
static const struct { const char *name; fn *f, *ref; int kind; } fns[] = {
    {"red_0", red_0, ref_red_0, 0},
    {"red_1", red_1, ref_red_1, 4},
    {"red_2", red_2, ref_red_2, 4},
    {"red_3", red_3, ref_red_3, 0},
    {"red_4", red_4, ref_red_4, 8},
    {"red_5", red_5, ref_red_5, 0},
    {"red_6", red_6, ref_red_6, 8},
    {"red_7", red_7, ref_red_7, 4},
    {"red_8", red_8, ref_red_8, 4},
    {"red_9", red_9, ref_red_9, 0},
    {"red_10", red_10, ref_red_10, 0},
    {"red_11", red_11, ref_red_11, 8},
    {"red_12", red_12, ref_red_12, 0},
    {"red_13", red_13, ref_red_13, 0},
    {"red_14", red_14, ref_red_14, 0},
    {"red_15", red_15, ref_red_15, 8},
    {"red_16", red_16, ref_red_16, 8},
    {"red_17", red_17, ref_red_17, 0},
    {"red_18", red_18, ref_red_18, 0},
    {"red_19", red_19, ref_red_19, 0},
    {"red_20", red_20, ref_red_20, 8},
    {"red_21", red_21, ref_red_21, 0},
    {"red_22", red_22, ref_red_22, 4},
    {"red_23", red_23, ref_red_23, 0},
    {"red_24", red_24, ref_red_24, 8},
    {"red_25", red_25, ref_red_25, 0},
    {"red_26", red_26, ref_red_26, 4},
    {"red_27", red_27, ref_red_27, 8},
    {"red_28", red_28, ref_red_28, 0},
    {"red_29", red_29, ref_red_29, 0},
    {"red_30", red_30, ref_red_30, 0},
    {"red_31", red_31, ref_red_31, 0},
    {"red_32", red_32, ref_red_32, 0},
    {"red_33", red_33, ref_red_33, 0},
    {"red_34", red_34, ref_red_34, 0},
    {"red_35", red_35, ref_red_35, 0},
    {"red_36", red_36, ref_red_36, 0},
    {"red_37", red_37, ref_red_37, 0},
    {"red_38", red_38, ref_red_38, 0},
    {"red_39", red_39, ref_red_39, 0},
    {"red_40", red_40, ref_red_40, 0},
    {"red_41", red_41, ref_red_41, 0},
    {"red_42", red_42, ref_red_42, 8},
    {"red_43", red_43, ref_red_43, 0},
    {"red_44", red_44, ref_red_44, 0},
    {"red_45", red_45, ref_red_45, 8},
    {"red_46", red_46, ref_red_46, 0},
    {"red_47", red_47, ref_red_47, 0},
    {"red_48", red_48, ref_red_48, 0},
    {"red_49", red_49, ref_red_49, 0},
    {"red_50", red_50, ref_red_50, 0},
    {"red_51", red_51, ref_red_51, 0},
    {"red_52", red_52, ref_red_52, 0},
    {"red_53", red_53, ref_red_53, 0},
    {"red_54", red_54, ref_red_54, 4},
    {"red_55", red_55, ref_red_55, 0},
    {"red_56", red_56, ref_red_56, 4},
    {"red_57", red_57, ref_red_57, 8},
    {"red_58", red_58, ref_red_58, 0},
    {"red_59", red_59, ref_red_59, 0},
    {"red_60", red_60, ref_red_60, 0},
    {"red_61", red_61, ref_red_61, 0},
    {"red_62", red_62, ref_red_62, 0},
    {"red_63", red_63, ref_red_63, 0},
    {"red_64", red_64, ref_red_64, 0},
    {"red_65", red_65, ref_red_65, 0},
    {"red_66", red_66, ref_red_66, 0},
    {"red_67", red_67, ref_red_67, 0},
    {"red_68", red_68, ref_red_68, 8},
    {"red_69", red_69, ref_red_69, 0},
    {"red_70", red_70, ref_red_70, 8},
    {"red_71", red_71, ref_red_71, 0},
    {"red_72", red_72, ref_red_72, 0},
    {"red_73", red_73, ref_red_73, 0},
    {"red_74", red_74, ref_red_74, 8},
    {"red_75", red_75, ref_red_75, 0},
    {"red_76", red_76, ref_red_76, 0},
    {"red_77", red_77, ref_red_77, 8},
    {"red_78", red_78, ref_red_78, 0},
    {"red_79", red_79, ref_red_79, 8},
};
enum { SIZE = 8192 };
static _Alignas(16) unsigned char x[SIZE], y[SIZE];
static uint64_t s = 88172645463325252ull;
static uint64_t rnd(void) { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s; }
/* Values of very different sizes, so that another order of additions gives another sum. */
static double real(int kind) {
    uint64_t v = rnd();
    double r = (double)(int64_t)(v >> 12) * (1.0 / 4503599627370496.0) - 0.5;
    if (kind == 1) r *= (double)(1ull << (v & 31));
    if (kind == 2) r = (v & 7) == 0 ? -0.0 : (v & 7) == 1 ? 1e-40 : r;
    if (kind == 3) r = (v & 255) == 0 ? HUGE_VAL : (v & 255) == 1 ? -HUGE_VAL : r * 1e18;
    return r;
}
static void fill(int type, int kind) {
    for (int i = 0; i < SIZE; i += 8) {
        uint64_t v = rnd();
        if (type == 8) { double d = real(kind); memcpy(&v, &d, 8); }
        else if (type == 4) { float f[2] = {(float)real(kind), (float)real(kind)}; memcpy(&v, f, 8); }
        else {
            if (kind == 1) v = (v & 0x0101010101010101ull) * 255;          /* 00 and ff */
            if (kind == 2) v = (v & 0x0101010101010101ull) + 0x7f7f7f7f7f7f7f7full; /* 7f and 80 */
            if (kind == 3) v &= 0x0003000300030003ull;
        }
        memcpy(x + i, &v, 8);
    }
    memcpy(y, x, SIZE);
}
int main(void) {
    static const int ns[] = {0, 1, 2, 3, 7, 8, 9, 15, 16, 17, 24, 31, 32, 33, 47, 63, 64, 65, 100, 129, 150, 700};
    static const int ds[][3] = {{64, 64, 6000}, {64, 64, 64}, {64, 2000, 72}, {128, 64, 136}, {1024, 80, 64}, {64, 1032, 1024}};
    static const int64_t ks[] = {0, -1, 0x7fffffff7fff7f7fll, (int64_t)0x8000000080008080ull, 1000, -77};
    int bad = 0; long checks = 0;
    for (unsigned f = 0; f < sizeof fns / sizeof *fns; f++)
        for (unsigned q = 0; q < sizeof ns / sizeof *ns; q++)
            for (unsigned o = 0; o < 6; o++) {
                int kind = (int)((q + o + f) & 3); int64_t k = ks[(q * 7 + o + f) % 6];
                int n = ns[q] == 700 ? 250 : ns[q];
                fill(fns[f].kind, kind);
                int64_t g = fns[f].f(x + ds[o][0], x + ds[o][1], x + ds[o][2], n, k);
                int64_t e = fns[f].ref(y + ds[o][0], y + ds[o][1], y + ds[o][2], n, k);
                checks++;
                if (g != e || memcmp(x, y, SIZE)) {
                    if (bad++ < 10) printf("FAIL %s n=%d layout=%u fill=%d k=%lld: %llx, want %llx\n", fns[f].name, n, o, kind, (long long)k, (unsigned long long)g, (unsigned long long)e);
                }
            }
    printf("cond_red: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
