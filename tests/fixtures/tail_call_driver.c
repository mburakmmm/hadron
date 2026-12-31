/* Checks of the tail calls of tailabi.py, seed 4, win. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <stddef.h>
#include <stdarg.h>
typedef float v4f32 __attribute__((vector_size(16)));
typedef int64_t v2i64 __attribute__((vector_size(16)));
typedef int8_t v16i8 __attribute__((vector_size(16)));
typedef double v2f64 __attribute__((vector_size(16)));
typedef struct __attribute__((packed)) { float m0[7]; float m1; float m2; float m3; } S0;
typedef struct { S0 m0; v4f32 m1; S0 m2; } S1;
typedef struct __attribute__((packed)) { int8_t m0; int8_t m1; _Bool m2; float m3[4]; } S2;
typedef struct { _Bool m0; _Bool m1; v2i64 m2[4]; } S3;
typedef struct { __int128 m0; S3 m1; float m2; int8_t m3; } S4;
typedef struct { int32_t m0[20]; _Bool m1; int32_t m2[4]; int64_t m3; } S5;
typedef struct { uint16_t m0; double m1; } S6;
typedef struct { void * m0; S2 m1; } S7;
typedef struct { uint16_t m0; int8_t m1; uint16_t m2; } S8;
typedef struct { int64_t m0; _Bool m1; S0 m2; __int128 m3; _Bool m4; intptr_t m5; void * m6; } S9;
typedef struct __attribute__((packed)) { S2 m0; __int128 m1; int64_t m2; void * m3; } S10;
typedef struct { uint16_t m0; uint16_t m1; } S11;
typedef struct { __int128 m0; S6 m1; } S12;
typedef struct __attribute__((packed)) { int64_t m0[7]; v4f32 m1[2]; int32_t m2; uint16_t m3[3]; } S13;
typedef struct { S3 m0; float m1; float m2; float m3; float m4[3]; } S14;
typedef struct { intptr_t m0; v16i8 m1[4]; int64_t m2; } S15;
typedef struct { S5 m0; double m1; } S16;
typedef struct { void * m0[7]; double m1; S12 m2; _Bool m3; } S17;
typedef struct { int8_t m0; v2f64 m1; } S18;
typedef struct __attribute__((packed)) { int8_t m0; float m1[2]; S2 m2; v2f64 m3; } S19;
typedef struct { int8_t m0; } S20;
typedef struct { v4f32 m0; v4f32 m1[4]; v4f32 m2; v4f32 m3; } S21;
typedef struct { v4f32 m0; v4f32 m1; S6 m2; } S22;
typedef struct { __int128 m0[20]; void * m1[4]; v4f32 m2; int8_t m3[1]; } S23;
typedef struct { S22 m0; } S24;
typedef struct { v16i8 m0; } S25;
typedef struct { _Bool m0; int32_t m1; } S26;
typedef struct { v2i64 m0[7]; __int128 m1; __int128 m2; } S27;
typedef struct { float m0; float m1; double m2; float m3; S12 m4; } S28;
typedef struct { int32_t m0; S0 m1; } S29;
_Alignas(32) unsigned char tail_in_buf[26624], tail_out_buf[26624];
static int checks, bad; static int64_t steps;
int64_t tail_touch(void *p) { return *(volatile int64_t *)p + 1; }
static uint64_t rs = 88172645463325252ull; static uint64_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs * 2685821657736338717ull; }
static void put(int slot, int off, int size, int boolean) { for (int k = 0; k < size; k += 8) { uint64_t v = rnd(); if (boolean) v &= 1; memcpy(tail_in_buf + slot * 1024 + off + k, &v, size - k < 8 ? size - k : 8); } }
static void eq(const char *f, int a, int b, int off, int size) { checks++; if (memcmp(tail_out_buf + a * 1024 + off, tail_in_buf + b * 1024 + off, size)) { if (bad++ < 10) printf("FAIL %s slot %d offset %d\n", f, a, off); } }
v16i8 tail_c0(int64_t n, uint16_t a0, uint16_t a1, S26 a2, uint16_t a3, uint16_t a4, S20 a5, int64_t a6, float a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); v16i8 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
v16i8 tail_f0(int64_t n, float a0, int64_t a1, uint16_t a2, uint16_t a3, S20 a4, uint16_t a5, S26 a6, uint16_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31);
v16i8 tail_l0(int64_t n, uint16_t a0, uint16_t a1, S26 a2, uint16_t a3, uint16_t a4, S20 a5, int64_t a6, float a7);
v16i8 tail_o0(int64_t n, uint16_t a0, uint16_t a1, S26 a2, uint16_t a3, uint16_t a4, S20 a5, int64_t a6, float a7);
static void t0(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 2, 0);
    put(1, 0, 2, 0);
    put(2, 0, 1, 1);
    put(2, 4, 4, 0);
    put(3, 0, 2, 0);
    put(4, 0, 2, 0);
    put(5, 0, 1, 0);
    put(6, 0, 8, 0);
    put(7, 0, 4, 0);
    put(25, 0, 16, 0);
    uint16_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    uint16_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S26 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    uint16_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    S20 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    int64_t a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    float a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_f0(7, a7, a6, a3, a4, a5, a1, a2, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f0 steps %lld\n", (long long)steps); }
    eq("tail_f0", 0, 0, 0, 2);
    eq("tail_f0", 1, 1, 0, 2);
    eq("tail_f0", 2, 2, 0, 1);
    eq("tail_f0", 2, 2, 4, 4);
    eq("tail_f0", 3, 3, 0, 2);
    eq("tail_f0", 4, 4, 0, 2);
    eq("tail_f0", 5, 5, 0, 1);
    eq("tail_f0", 6, 6, 0, 8);
    eq("tail_f0", 7, 7, 0, 4);
    eq("tail_f0", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l0(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l0 steps %lld\n", (long long)steps); }
    eq("tail_l0", 0, 0, 0, 2);
    eq("tail_l0", 1, 1, 0, 2);
    eq("tail_l0", 2, 2, 0, 1);
    eq("tail_l0", 2, 2, 4, 4);
    eq("tail_l0", 3, 3, 0, 2);
    eq("tail_l0", 4, 4, 0, 2);
    eq("tail_l0", 5, 5, 0, 1);
    eq("tail_l0", 6, 6, 0, 8);
    eq("tail_l0", 7, 7, 0, 4);
    eq("tail_l0", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l0(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l0 steps %lld\n", (long long)steps); }
    eq("tail_l0", 0, 1, 0, 2);
    eq("tail_l0", 1, 3, 0, 2);
    eq("tail_l0", 2, 2, 0, 1);
    eq("tail_l0", 2, 2, 4, 4);
    eq("tail_l0", 3, 4, 0, 2);
    eq("tail_l0", 4, 0, 0, 2);
    eq("tail_l0", 5, 5, 0, 1);
    eq("tail_l0", 6, 6, 0, 8);
    eq("tail_l0", 7, 7, 0, 4);
    eq("tail_l0", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l0(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l0 steps %lld\n", (long long)steps); }
    eq("tail_l0", 0, 3, 0, 2);
    eq("tail_l0", 1, 4, 0, 2);
    eq("tail_l0", 2, 2, 0, 1);
    eq("tail_l0", 2, 2, 4, 4);
    eq("tail_l0", 3, 0, 0, 2);
    eq("tail_l0", 4, 1, 0, 2);
    eq("tail_l0", 5, 5, 0, 1);
    eq("tail_l0", 6, 6, 0, 8);
    eq("tail_l0", 7, 7, 0, 4);
    eq("tail_l0", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l0(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l0 steps %lld\n", (long long)steps); }
    eq("tail_l0", 0, 1, 0, 2);
    eq("tail_l0", 1, 3, 0, 2);
    eq("tail_l0", 2, 2, 0, 1);
    eq("tail_l0", 2, 2, 4, 4);
    eq("tail_l0", 3, 4, 0, 2);
    eq("tail_l0", 4, 0, 0, 2);
    eq("tail_l0", 5, 5, 0, 1);
    eq("tail_l0", 6, 6, 0, 8);
    eq("tail_l0", 7, 7, 0, 4);
    eq("tail_l0", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_o0(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o0 steps %lld\n", (long long)steps); }
    eq("tail_o0", 0, 3, 0, 2);
    eq("tail_o0", 1, 4, 0, 2);
    eq("tail_o0", 2, 2, 0, 1);
    eq("tail_o0", 2, 2, 4, 4);
    eq("tail_o0", 3, 0, 0, 2);
    eq("tail_o0", 4, 1, 0, 2);
    eq("tail_o0", 5, 5, 0, 1);
    eq("tail_o0", 6, 6, 0, 8);
    eq("tail_o0", 7, 7, 0, 4);
    eq("tail_o0", 25, 25, 0, 16);
  }
  { uint16_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { uint16_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S26 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { uint16_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { S20 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { int64_t a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { float a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l0(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l0\n"); }
  steps = -1; tail_o0(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o0 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
int32_t tail_c1(int64_t n, double a0, void * a1, int32_t a2, _Bool a3, double a4, float a5, float a6, _Bool a7, uint16_t a8, S11 a9, S11 a10) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); int32_t r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
int32_t tail_f1(int64_t n, float a0, void * a1, S11 a2, double a3, double a4, S11 a5, int32_t a6, uint16_t a7, _Bool a8, float a9, _Bool a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34);
int32_t tail_l1(int64_t n, double a0, void * a1, int32_t a2, _Bool a3, double a4, float a5, float a6, _Bool a7, uint16_t a8, S11 a9, S11 a10);
int32_t tail_o1(int64_t n, double a0, void * a1, int32_t a2, _Bool a3, double a4, float a5, float a6, _Bool a7, uint16_t a8, S11 a9, S11 a10);
static void t1(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(1, 0, 8, 0);
    put(2, 0, 4, 0);
    put(3, 0, 1, 1);
    put(4, 0, 8, 0);
    put(5, 0, 4, 0);
    put(6, 0, 4, 0);
    put(7, 0, 1, 1);
    put(8, 0, 2, 0);
    put(9, 0, 2, 0);
    put(9, 2, 2, 0);
    put(10, 0, 2, 0);
    put(10, 2, 2, 0);
    put(25, 0, 4, 0);
    double a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    _Bool a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    double a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    float a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    float a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    _Bool a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    uint16_t a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    S11 a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    S11 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int32_t r = tail_f1(7, a5, a1, a9, a4, a0, a10, a2, a8, a7, a6, a3, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f1 steps %lld\n", (long long)steps); }
    eq("tail_f1", 0, 0, 0, 8);
    eq("tail_f1", 1, 1, 0, 8);
    eq("tail_f1", 2, 2, 0, 4);
    eq("tail_f1", 3, 3, 0, 1);
    eq("tail_f1", 4, 4, 0, 8);
    eq("tail_f1", 5, 5, 0, 4);
    eq("tail_f1", 6, 6, 0, 4);
    eq("tail_f1", 7, 7, 0, 1);
    eq("tail_f1", 8, 8, 0, 2);
    eq("tail_f1", 9, 9, 0, 2);
    eq("tail_f1", 9, 9, 2, 2);
    eq("tail_f1", 10, 10, 0, 2);
    eq("tail_f1", 10, 10, 2, 2);
    eq("tail_f1", 25, 25, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int32_t r = tail_l1(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l1 steps %lld\n", (long long)steps); }
    eq("tail_l1", 0, 0, 0, 8);
    eq("tail_l1", 1, 1, 0, 8);
    eq("tail_l1", 2, 2, 0, 4);
    eq("tail_l1", 3, 3, 0, 1);
    eq("tail_l1", 4, 4, 0, 8);
    eq("tail_l1", 5, 5, 0, 4);
    eq("tail_l1", 6, 6, 0, 4);
    eq("tail_l1", 7, 7, 0, 1);
    eq("tail_l1", 8, 8, 0, 2);
    eq("tail_l1", 9, 9, 0, 2);
    eq("tail_l1", 9, 9, 2, 2);
    eq("tail_l1", 10, 10, 0, 2);
    eq("tail_l1", 10, 10, 2, 2);
    eq("tail_l1", 25, 25, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int32_t r = tail_l1(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l1 steps %lld\n", (long long)steps); }
    eq("tail_l1", 0, 4, 0, 8);
    eq("tail_l1", 1, 1, 0, 8);
    eq("tail_l1", 2, 2, 0, 4);
    eq("tail_l1", 3, 7, 0, 1);
    eq("tail_l1", 4, 0, 0, 8);
    eq("tail_l1", 5, 6, 0, 4);
    eq("tail_l1", 6, 5, 0, 4);
    eq("tail_l1", 7, 3, 0, 1);
    eq("tail_l1", 8, 8, 0, 2);
    eq("tail_l1", 9, 10, 0, 2);
    eq("tail_l1", 9, 10, 2, 2);
    eq("tail_l1", 10, 9, 0, 2);
    eq("tail_l1", 10, 9, 2, 2);
    eq("tail_l1", 25, 25, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int32_t r = tail_l1(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l1 steps %lld\n", (long long)steps); }
    eq("tail_l1", 0, 0, 0, 8);
    eq("tail_l1", 1, 1, 0, 8);
    eq("tail_l1", 2, 2, 0, 4);
    eq("tail_l1", 3, 3, 0, 1);
    eq("tail_l1", 4, 4, 0, 8);
    eq("tail_l1", 5, 5, 0, 4);
    eq("tail_l1", 6, 6, 0, 4);
    eq("tail_l1", 7, 7, 0, 1);
    eq("tail_l1", 8, 8, 0, 2);
    eq("tail_l1", 9, 9, 0, 2);
    eq("tail_l1", 9, 9, 2, 2);
    eq("tail_l1", 10, 10, 0, 2);
    eq("tail_l1", 10, 10, 2, 2);
    eq("tail_l1", 25, 25, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int32_t r = tail_l1(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l1 steps %lld\n", (long long)steps); }
    eq("tail_l1", 0, 4, 0, 8);
    eq("tail_l1", 1, 1, 0, 8);
    eq("tail_l1", 2, 2, 0, 4);
    eq("tail_l1", 3, 7, 0, 1);
    eq("tail_l1", 4, 0, 0, 8);
    eq("tail_l1", 5, 6, 0, 4);
    eq("tail_l1", 6, 5, 0, 4);
    eq("tail_l1", 7, 3, 0, 1);
    eq("tail_l1", 8, 8, 0, 2);
    eq("tail_l1", 9, 10, 0, 2);
    eq("tail_l1", 9, 10, 2, 2);
    eq("tail_l1", 10, 9, 0, 2);
    eq("tail_l1", 10, 9, 2, 2);
    eq("tail_l1", 25, 25, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int32_t r = tail_o1(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o1 steps %lld\n", (long long)steps); }
    eq("tail_o1", 0, 0, 0, 8);
    eq("tail_o1", 1, 1, 0, 8);
    eq("tail_o1", 2, 2, 0, 4);
    eq("tail_o1", 3, 3, 0, 1);
    eq("tail_o1", 4, 4, 0, 8);
    eq("tail_o1", 5, 5, 0, 4);
    eq("tail_o1", 6, 6, 0, 4);
    eq("tail_o1", 7, 7, 0, 1);
    eq("tail_o1", 8, 8, 0, 2);
    eq("tail_o1", 9, 9, 0, 2);
    eq("tail_o1", 9, 9, 2, 2);
    eq("tail_o1", 10, 10, 0, 2);
    eq("tail_o1", 10, 10, 2, 2);
    eq("tail_o1", 25, 25, 0, 4);
  }
  { double a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { _Bool a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { double a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { float a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { float a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { _Bool a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { uint16_t a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { S11 a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { S11 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  steps = -1; tail_l1(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l1\n"); }
  steps = -1; tail_o1(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o1 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
S25 tail_c2(int64_t n, S26 a0, S20 a1, S20 a2, uint16_t a3, int32_t a4, float a5, float a6, double a7, S11 a8, int8_t a9, S26 a10) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); S25 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S25 tail_f2(int64_t n, S20 a0, S11 a1, uint16_t a2, S20 a3, int8_t a4, int32_t a5, S26 a6, float a7, float a8, double a9, S26 a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34);
S25 tail_l2(int64_t n, S26 a0, S20 a1, S20 a2, uint16_t a3, int32_t a4, float a5, float a6, double a7, S11 a8, int8_t a9, S26 a10);
S25 tail_o2(int64_t n, S26 a0, S20 a1, S20 a2, uint16_t a3, int32_t a4, float a5, float a6, double a7, S11 a8, int8_t a9, S26 a10);
static void t2(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 1);
    put(0, 4, 4, 0);
    put(1, 0, 1, 0);
    put(2, 0, 1, 0);
    put(3, 0, 2, 0);
    put(4, 0, 4, 0);
    put(5, 0, 4, 0);
    put(6, 0, 4, 0);
    put(7, 0, 8, 0);
    put(8, 0, 2, 0);
    put(8, 2, 2, 0);
    put(9, 0, 1, 0);
    put(10, 0, 1, 1);
    put(10, 4, 4, 0);
    put(25, 0, 16, 0);
    S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    uint16_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    int32_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    float a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    float a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    double a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    S11 a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    int8_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    S26 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_f2(7, a2, a8, a3, a1, a9, a4, a10, a5, a6, a7, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f2 steps %lld\n", (long long)steps); }
    eq("tail_f2", 0, 0, 0, 1);
    eq("tail_f2", 0, 0, 4, 4);
    eq("tail_f2", 1, 1, 0, 1);
    eq("tail_f2", 2, 2, 0, 1);
    eq("tail_f2", 3, 3, 0, 2);
    eq("tail_f2", 4, 4, 0, 4);
    eq("tail_f2", 5, 5, 0, 4);
    eq("tail_f2", 6, 6, 0, 4);
    eq("tail_f2", 7, 7, 0, 8);
    eq("tail_f2", 8, 8, 0, 2);
    eq("tail_f2", 8, 8, 2, 2);
    eq("tail_f2", 9, 9, 0, 1);
    eq("tail_f2", 10, 10, 0, 1);
    eq("tail_f2", 10, 10, 4, 4);
    eq("tail_f2", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_l2(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l2 steps %lld\n", (long long)steps); }
    eq("tail_l2", 0, 0, 0, 1);
    eq("tail_l2", 0, 0, 4, 4);
    eq("tail_l2", 1, 1, 0, 1);
    eq("tail_l2", 2, 2, 0, 1);
    eq("tail_l2", 3, 3, 0, 2);
    eq("tail_l2", 4, 4, 0, 4);
    eq("tail_l2", 5, 5, 0, 4);
    eq("tail_l2", 6, 6, 0, 4);
    eq("tail_l2", 7, 7, 0, 8);
    eq("tail_l2", 8, 8, 0, 2);
    eq("tail_l2", 8, 8, 2, 2);
    eq("tail_l2", 9, 9, 0, 1);
    eq("tail_l2", 10, 10, 0, 1);
    eq("tail_l2", 10, 10, 4, 4);
    eq("tail_l2", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_l2(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l2 steps %lld\n", (long long)steps); }
    eq("tail_l2", 0, 10, 0, 1);
    eq("tail_l2", 0, 10, 4, 4);
    eq("tail_l2", 1, 2, 0, 1);
    eq("tail_l2", 2, 1, 0, 1);
    eq("tail_l2", 3, 3, 0, 2);
    eq("tail_l2", 4, 4, 0, 4);
    eq("tail_l2", 5, 6, 0, 4);
    eq("tail_l2", 6, 5, 0, 4);
    eq("tail_l2", 7, 7, 0, 8);
    eq("tail_l2", 8, 8, 0, 2);
    eq("tail_l2", 8, 8, 2, 2);
    eq("tail_l2", 9, 9, 0, 1);
    eq("tail_l2", 10, 0, 0, 1);
    eq("tail_l2", 10, 0, 4, 4);
    eq("tail_l2", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_l2(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l2 steps %lld\n", (long long)steps); }
    eq("tail_l2", 0, 0, 0, 1);
    eq("tail_l2", 0, 0, 4, 4);
    eq("tail_l2", 1, 1, 0, 1);
    eq("tail_l2", 2, 2, 0, 1);
    eq("tail_l2", 3, 3, 0, 2);
    eq("tail_l2", 4, 4, 0, 4);
    eq("tail_l2", 5, 5, 0, 4);
    eq("tail_l2", 6, 6, 0, 4);
    eq("tail_l2", 7, 7, 0, 8);
    eq("tail_l2", 8, 8, 0, 2);
    eq("tail_l2", 8, 8, 2, 2);
    eq("tail_l2", 9, 9, 0, 1);
    eq("tail_l2", 10, 10, 0, 1);
    eq("tail_l2", 10, 10, 4, 4);
    eq("tail_l2", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_l2(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l2 steps %lld\n", (long long)steps); }
    eq("tail_l2", 0, 10, 0, 1);
    eq("tail_l2", 0, 10, 4, 4);
    eq("tail_l2", 1, 2, 0, 1);
    eq("tail_l2", 2, 1, 0, 1);
    eq("tail_l2", 3, 3, 0, 2);
    eq("tail_l2", 4, 4, 0, 4);
    eq("tail_l2", 5, 6, 0, 4);
    eq("tail_l2", 6, 5, 0, 4);
    eq("tail_l2", 7, 7, 0, 8);
    eq("tail_l2", 8, 8, 0, 2);
    eq("tail_l2", 8, 8, 2, 2);
    eq("tail_l2", 9, 9, 0, 1);
    eq("tail_l2", 10, 0, 0, 1);
    eq("tail_l2", 10, 0, 4, 4);
    eq("tail_l2", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_o2(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o2 steps %lld\n", (long long)steps); }
    eq("tail_o2", 0, 0, 0, 1);
    eq("tail_o2", 0, 0, 4, 4);
    eq("tail_o2", 1, 1, 0, 1);
    eq("tail_o2", 2, 2, 0, 1);
    eq("tail_o2", 3, 3, 0, 2);
    eq("tail_o2", 4, 4, 0, 4);
    eq("tail_o2", 5, 5, 0, 4);
    eq("tail_o2", 6, 6, 0, 4);
    eq("tail_o2", 7, 7, 0, 8);
    eq("tail_o2", 8, 8, 0, 2);
    eq("tail_o2", 8, 8, 2, 2);
    eq("tail_o2", 9, 9, 0, 1);
    eq("tail_o2", 10, 10, 0, 1);
    eq("tail_o2", 10, 10, 4, 4);
    eq("tail_o2", 25, 25, 0, 16);
  }
  { S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { uint16_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { int32_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { float a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { float a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { double a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { S11 a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { int8_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { S26 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  steps = -1; tail_l2(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l2\n"); }
  steps = -1; tail_o2(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o2 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
_Bool tail_c3(int64_t n, S20 a0, double a1, uint16_t a2, double a3, int8_t a4, _Bool a5, double a6, int32_t a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); _Bool r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
_Bool tail_f3(int64_t n, int8_t a0, S20 a1, int32_t a2, _Bool a3, double a4, double a5, uint16_t a6, double a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31);
_Bool tail_l3(int64_t n, S20 a0, double a1, uint16_t a2, double a3, int8_t a4, _Bool a5, double a6, int32_t a7);
_Bool tail_o3(int64_t n, S20 a0, double a1, uint16_t a2, double a3, int8_t a4, _Bool a5, double a6, int32_t a7);
static void t3(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 8, 0);
    put(2, 0, 2, 0);
    put(3, 0, 8, 0);
    put(4, 0, 1, 0);
    put(5, 0, 1, 1);
    put(6, 0, 8, 0);
    put(7, 0, 4, 0);
    put(25, 0, 1, 1);
    S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    double a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    uint16_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    int8_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    double a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    int32_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_f3(7, a4, a0, a7, a5, a6, a3, a2, a1, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f3 steps %lld\n", (long long)steps); }
    eq("tail_f3", 0, 0, 0, 1);
    eq("tail_f3", 1, 1, 0, 8);
    eq("tail_f3", 2, 2, 0, 2);
    eq("tail_f3", 3, 3, 0, 8);
    eq("tail_f3", 4, 4, 0, 1);
    eq("tail_f3", 5, 5, 0, 1);
    eq("tail_f3", 6, 6, 0, 8);
    eq("tail_f3", 7, 7, 0, 4);
    eq("tail_f3", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l3(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l3 steps %lld\n", (long long)steps); }
    eq("tail_l3", 0, 0, 0, 1);
    eq("tail_l3", 1, 1, 0, 8);
    eq("tail_l3", 2, 2, 0, 2);
    eq("tail_l3", 3, 3, 0, 8);
    eq("tail_l3", 4, 4, 0, 1);
    eq("tail_l3", 5, 5, 0, 1);
    eq("tail_l3", 6, 6, 0, 8);
    eq("tail_l3", 7, 7, 0, 4);
    eq("tail_l3", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l3(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l3 steps %lld\n", (long long)steps); }
    eq("tail_l3", 0, 0, 0, 1);
    eq("tail_l3", 1, 3, 0, 8);
    eq("tail_l3", 2, 2, 0, 2);
    eq("tail_l3", 3, 6, 0, 8);
    eq("tail_l3", 4, 4, 0, 1);
    eq("tail_l3", 5, 5, 0, 1);
    eq("tail_l3", 6, 1, 0, 8);
    eq("tail_l3", 7, 7, 0, 4);
    eq("tail_l3", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l3(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l3 steps %lld\n", (long long)steps); }
    eq("tail_l3", 0, 0, 0, 1);
    eq("tail_l3", 1, 6, 0, 8);
    eq("tail_l3", 2, 2, 0, 2);
    eq("tail_l3", 3, 1, 0, 8);
    eq("tail_l3", 4, 4, 0, 1);
    eq("tail_l3", 5, 5, 0, 1);
    eq("tail_l3", 6, 3, 0, 8);
    eq("tail_l3", 7, 7, 0, 4);
    eq("tail_l3", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l3(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l3 steps %lld\n", (long long)steps); }
    eq("tail_l3", 0, 0, 0, 1);
    eq("tail_l3", 1, 6, 0, 8);
    eq("tail_l3", 2, 2, 0, 2);
    eq("tail_l3", 3, 1, 0, 8);
    eq("tail_l3", 4, 4, 0, 1);
    eq("tail_l3", 5, 5, 0, 1);
    eq("tail_l3", 6, 3, 0, 8);
    eq("tail_l3", 7, 7, 0, 4);
    eq("tail_l3", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_o3(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o3 steps %lld\n", (long long)steps); }
    eq("tail_o3", 0, 0, 0, 1);
    eq("tail_o3", 1, 6, 0, 8);
    eq("tail_o3", 2, 2, 0, 2);
    eq("tail_o3", 3, 1, 0, 8);
    eq("tail_o3", 4, 4, 0, 1);
    eq("tail_o3", 5, 5, 0, 1);
    eq("tail_o3", 6, 3, 0, 8);
    eq("tail_o3", 7, 7, 0, 4);
    eq("tail_o3", 25, 25, 0, 1);
  }
  { S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { double a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { uint16_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { int8_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { double a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { int32_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l3(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l3\n"); }
  steps = -1; tail_o3(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o3 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
S2 tail_c4(int64_t n, int64_t a0, double a1, float a2, void * a3, S20 a4) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); S2 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S2 tail_f4(int64_t n, int64_t a0, void * a1, double a2, float a3, S20 a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28);
S2 tail_l4(int64_t n, int64_t a0, double a1, float a2, void * a3, S20 a4);
S2 tail_o4(int64_t n, int64_t a0, double a1, float a2, void * a3, S20 a4);
static void t4(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(1, 0, 8, 0);
    put(2, 0, 4, 0);
    put(3, 0, 8, 0);
    put(4, 0, 1, 0);
    put(25, 0, 1, 0);
    put(25, 1, 1, 0);
    put(25, 2, 1, 1);
    put(25, 3, 4, 0);
    put(25, 7, 4, 0);
    put(25, 11, 4, 0);
    put(25, 15, 4, 0);
    int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    double a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    void * a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S2 r = tail_f4(7, a0, a3, a1, a2, a4, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f4 steps %lld\n", (long long)steps); }
    eq("tail_f4", 0, 0, 0, 8);
    eq("tail_f4", 1, 1, 0, 8);
    eq("tail_f4", 2, 2, 0, 4);
    eq("tail_f4", 3, 3, 0, 8);
    eq("tail_f4", 4, 4, 0, 1);
    eq("tail_f4", 25, 25, 0, 1);
    eq("tail_f4", 25, 25, 1, 1);
    eq("tail_f4", 25, 25, 2, 1);
    eq("tail_f4", 25, 25, 3, 4);
    eq("tail_f4", 25, 25, 7, 4);
    eq("tail_f4", 25, 25, 11, 4);
    eq("tail_f4", 25, 25, 15, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S2 r = tail_l4(0, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l4 steps %lld\n", (long long)steps); }
    eq("tail_l4", 0, 0, 0, 8);
    eq("tail_l4", 1, 1, 0, 8);
    eq("tail_l4", 2, 2, 0, 4);
    eq("tail_l4", 3, 3, 0, 8);
    eq("tail_l4", 4, 4, 0, 1);
    eq("tail_l4", 25, 25, 0, 1);
    eq("tail_l4", 25, 25, 1, 1);
    eq("tail_l4", 25, 25, 2, 1);
    eq("tail_l4", 25, 25, 3, 4);
    eq("tail_l4", 25, 25, 7, 4);
    eq("tail_l4", 25, 25, 11, 4);
    eq("tail_l4", 25, 25, 15, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S2 r = tail_l4(1, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l4 steps %lld\n", (long long)steps); }
    eq("tail_l4", 0, 0, 0, 8);
    eq("tail_l4", 1, 1, 0, 8);
    eq("tail_l4", 2, 2, 0, 4);
    eq("tail_l4", 3, 3, 0, 8);
    eq("tail_l4", 4, 4, 0, 1);
    eq("tail_l4", 25, 25, 0, 1);
    eq("tail_l4", 25, 25, 1, 1);
    eq("tail_l4", 25, 25, 2, 1);
    eq("tail_l4", 25, 25, 3, 4);
    eq("tail_l4", 25, 25, 7, 4);
    eq("tail_l4", 25, 25, 11, 4);
    eq("tail_l4", 25, 25, 15, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S2 r = tail_l4(2, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l4 steps %lld\n", (long long)steps); }
    eq("tail_l4", 0, 0, 0, 8);
    eq("tail_l4", 1, 1, 0, 8);
    eq("tail_l4", 2, 2, 0, 4);
    eq("tail_l4", 3, 3, 0, 8);
    eq("tail_l4", 4, 4, 0, 1);
    eq("tail_l4", 25, 25, 0, 1);
    eq("tail_l4", 25, 25, 1, 1);
    eq("tail_l4", 25, 25, 2, 1);
    eq("tail_l4", 25, 25, 3, 4);
    eq("tail_l4", 25, 25, 7, 4);
    eq("tail_l4", 25, 25, 11, 4);
    eq("tail_l4", 25, 25, 15, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S2 r = tail_l4(5, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l4 steps %lld\n", (long long)steps); }
    eq("tail_l4", 0, 0, 0, 8);
    eq("tail_l4", 1, 1, 0, 8);
    eq("tail_l4", 2, 2, 0, 4);
    eq("tail_l4", 3, 3, 0, 8);
    eq("tail_l4", 4, 4, 0, 1);
    eq("tail_l4", 25, 25, 0, 1);
    eq("tail_l4", 25, 25, 1, 1);
    eq("tail_l4", 25, 25, 2, 1);
    eq("tail_l4", 25, 25, 3, 4);
    eq("tail_l4", 25, 25, 7, 4);
    eq("tail_l4", 25, 25, 11, 4);
    eq("tail_l4", 25, 25, 15, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S2 r = tail_o4(5, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o4 steps %lld\n", (long long)steps); }
    eq("tail_o4", 0, 0, 0, 8);
    eq("tail_o4", 1, 1, 0, 8);
    eq("tail_o4", 2, 2, 0, 4);
    eq("tail_o4", 3, 3, 0, 8);
    eq("tail_o4", 4, 4, 0, 1);
    eq("tail_o4", 25, 25, 0, 1);
    eq("tail_o4", 25, 25, 1, 1);
    eq("tail_o4", 25, 25, 2, 1);
    eq("tail_o4", 25, 25, 3, 4);
    eq("tail_o4", 25, 25, 7, 4);
    eq("tail_o4", 25, 25, 11, 4);
    eq("tail_o4", 25, 25, 15, 4);
  }
  { int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { double a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { void * a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  steps = -1; tail_l4(1000000, a0, a1, a2, a3, a4); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l4\n"); }
  steps = -1; tail_o4(1000001, a0, a1, a2, a3, a4); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o4 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
}
S9 tail_c5(int64_t n, int64_t a0, S26 a1, S20 a2) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); S9 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S9 tail_f5(int64_t n, int64_t a0, S20 a1, S26 a2, int64_t a3, int64_t a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26);
S9 tail_l5(int64_t n, int64_t a0, S26 a1, S20 a2);
S9 tail_o5(int64_t n, int64_t a0, S26 a1, S20 a2);
static void t5(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(1, 0, 1, 1);
    put(1, 4, 4, 0);
    put(2, 0, 1, 0);
    put(25, 0, 8, 0);
    put(25, 8, 1, 1);
    put(25, 9, 4, 0);
    put(25, 13, 4, 0);
    put(25, 17, 4, 0);
    put(25, 21, 4, 0);
    put(25, 25, 4, 0);
    put(25, 29, 4, 0);
    put(25, 33, 4, 0);
    put(25, 37, 4, 0);
    put(25, 41, 4, 0);
    put(25, 45, 4, 0);
    put(25, 64, 16, 0);
    put(25, 80, 1, 1);
    put(25, 88, 8, 0);
    put(25, 96, 8, 0);
    int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S26 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_f5(7, a0, a2, a1, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f5 steps %lld\n", (long long)steps); }
    eq("tail_f5", 0, 0, 0, 8);
    eq("tail_f5", 1, 1, 0, 1);
    eq("tail_f5", 1, 1, 4, 4);
    eq("tail_f5", 2, 2, 0, 1);
    eq("tail_f5", 25, 25, 0, 8);
    eq("tail_f5", 25, 25, 8, 1);
    eq("tail_f5", 25, 25, 9, 4);
    eq("tail_f5", 25, 25, 13, 4);
    eq("tail_f5", 25, 25, 17, 4);
    eq("tail_f5", 25, 25, 21, 4);
    eq("tail_f5", 25, 25, 25, 4);
    eq("tail_f5", 25, 25, 29, 4);
    eq("tail_f5", 25, 25, 33, 4);
    eq("tail_f5", 25, 25, 37, 4);
    eq("tail_f5", 25, 25, 41, 4);
    eq("tail_f5", 25, 25, 45, 4);
    eq("tail_f5", 25, 25, 64, 16);
    eq("tail_f5", 25, 25, 80, 1);
    eq("tail_f5", 25, 25, 88, 8);
    eq("tail_f5", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_l5(0, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l5 steps %lld\n", (long long)steps); }
    eq("tail_l5", 0, 0, 0, 8);
    eq("tail_l5", 1, 1, 0, 1);
    eq("tail_l5", 1, 1, 4, 4);
    eq("tail_l5", 2, 2, 0, 1);
    eq("tail_l5", 25, 25, 0, 8);
    eq("tail_l5", 25, 25, 8, 1);
    eq("tail_l5", 25, 25, 9, 4);
    eq("tail_l5", 25, 25, 13, 4);
    eq("tail_l5", 25, 25, 17, 4);
    eq("tail_l5", 25, 25, 21, 4);
    eq("tail_l5", 25, 25, 25, 4);
    eq("tail_l5", 25, 25, 29, 4);
    eq("tail_l5", 25, 25, 33, 4);
    eq("tail_l5", 25, 25, 37, 4);
    eq("tail_l5", 25, 25, 41, 4);
    eq("tail_l5", 25, 25, 45, 4);
    eq("tail_l5", 25, 25, 64, 16);
    eq("tail_l5", 25, 25, 80, 1);
    eq("tail_l5", 25, 25, 88, 8);
    eq("tail_l5", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_l5(1, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l5 steps %lld\n", (long long)steps); }
    eq("tail_l5", 0, 0, 0, 8);
    eq("tail_l5", 1, 1, 0, 1);
    eq("tail_l5", 1, 1, 4, 4);
    eq("tail_l5", 2, 2, 0, 1);
    eq("tail_l5", 25, 25, 0, 8);
    eq("tail_l5", 25, 25, 8, 1);
    eq("tail_l5", 25, 25, 9, 4);
    eq("tail_l5", 25, 25, 13, 4);
    eq("tail_l5", 25, 25, 17, 4);
    eq("tail_l5", 25, 25, 21, 4);
    eq("tail_l5", 25, 25, 25, 4);
    eq("tail_l5", 25, 25, 29, 4);
    eq("tail_l5", 25, 25, 33, 4);
    eq("tail_l5", 25, 25, 37, 4);
    eq("tail_l5", 25, 25, 41, 4);
    eq("tail_l5", 25, 25, 45, 4);
    eq("tail_l5", 25, 25, 64, 16);
    eq("tail_l5", 25, 25, 80, 1);
    eq("tail_l5", 25, 25, 88, 8);
    eq("tail_l5", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_l5(2, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l5 steps %lld\n", (long long)steps); }
    eq("tail_l5", 0, 0, 0, 8);
    eq("tail_l5", 1, 1, 0, 1);
    eq("tail_l5", 1, 1, 4, 4);
    eq("tail_l5", 2, 2, 0, 1);
    eq("tail_l5", 25, 25, 0, 8);
    eq("tail_l5", 25, 25, 8, 1);
    eq("tail_l5", 25, 25, 9, 4);
    eq("tail_l5", 25, 25, 13, 4);
    eq("tail_l5", 25, 25, 17, 4);
    eq("tail_l5", 25, 25, 21, 4);
    eq("tail_l5", 25, 25, 25, 4);
    eq("tail_l5", 25, 25, 29, 4);
    eq("tail_l5", 25, 25, 33, 4);
    eq("tail_l5", 25, 25, 37, 4);
    eq("tail_l5", 25, 25, 41, 4);
    eq("tail_l5", 25, 25, 45, 4);
    eq("tail_l5", 25, 25, 64, 16);
    eq("tail_l5", 25, 25, 80, 1);
    eq("tail_l5", 25, 25, 88, 8);
    eq("tail_l5", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_l5(5, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l5 steps %lld\n", (long long)steps); }
    eq("tail_l5", 0, 0, 0, 8);
    eq("tail_l5", 1, 1, 0, 1);
    eq("tail_l5", 1, 1, 4, 4);
    eq("tail_l5", 2, 2, 0, 1);
    eq("tail_l5", 25, 25, 0, 8);
    eq("tail_l5", 25, 25, 8, 1);
    eq("tail_l5", 25, 25, 9, 4);
    eq("tail_l5", 25, 25, 13, 4);
    eq("tail_l5", 25, 25, 17, 4);
    eq("tail_l5", 25, 25, 21, 4);
    eq("tail_l5", 25, 25, 25, 4);
    eq("tail_l5", 25, 25, 29, 4);
    eq("tail_l5", 25, 25, 33, 4);
    eq("tail_l5", 25, 25, 37, 4);
    eq("tail_l5", 25, 25, 41, 4);
    eq("tail_l5", 25, 25, 45, 4);
    eq("tail_l5", 25, 25, 64, 16);
    eq("tail_l5", 25, 25, 80, 1);
    eq("tail_l5", 25, 25, 88, 8);
    eq("tail_l5", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_o5(5, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o5 steps %lld\n", (long long)steps); }
    eq("tail_o5", 0, 0, 0, 8);
    eq("tail_o5", 1, 1, 0, 1);
    eq("tail_o5", 1, 1, 4, 4);
    eq("tail_o5", 2, 2, 0, 1);
    eq("tail_o5", 25, 25, 0, 8);
    eq("tail_o5", 25, 25, 8, 1);
    eq("tail_o5", 25, 25, 9, 4);
    eq("tail_o5", 25, 25, 13, 4);
    eq("tail_o5", 25, 25, 17, 4);
    eq("tail_o5", 25, 25, 21, 4);
    eq("tail_o5", 25, 25, 25, 4);
    eq("tail_o5", 25, 25, 29, 4);
    eq("tail_o5", 25, 25, 33, 4);
    eq("tail_o5", 25, 25, 37, 4);
    eq("tail_o5", 25, 25, 41, 4);
    eq("tail_o5", 25, 25, 45, 4);
    eq("tail_o5", 25, 25, 64, 16);
    eq("tail_o5", 25, 25, 80, 1);
    eq("tail_o5", 25, 25, 88, 8);
    eq("tail_o5", 25, 25, 96, 8);
  }
  { int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S26 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  steps = -1; tail_l5(1000000, a0, a1, a2); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l5\n"); }
  steps = -1; tail_o5(1000001, a0, a1, a2); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o5 %lld\n", (long long)steps); }
  }
  }
  }
}
v16i8 tail_c6(int64_t n, S20 a0, S26 a1, int32_t a2, S26 a3, uint16_t a4, double a5, S26 a6, int32_t a7, uint16_t a8, int32_t a9, int8_t a10, int32_t a11, float a12, S20 a13) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); memcpy(tail_out_buf + 11264, &a11, sizeof a11); memcpy(tail_out_buf + 12288, &a12, sizeof a12); memcpy(tail_out_buf + 13312, &a13, sizeof a13); v16i8 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
v16i8 tail_f6(int64_t n, S26 a0, float a1, int32_t a2, S26 a3, int32_t a4, uint16_t a5, int32_t a6, uint16_t a7, int32_t a8, double a9, S20 a10, int8_t a11, S26 a12, S20 a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34, int64_t a35, int64_t a36, int64_t a37);
v16i8 tail_l6(int64_t n, S20 a0, S26 a1, int32_t a2, S26 a3, uint16_t a4, double a5, S26 a6, int32_t a7, uint16_t a8, int32_t a9, int8_t a10, int32_t a11, float a12, S20 a13);
v16i8 tail_o6(int64_t n, S20 a0, S26 a1, int32_t a2, S26 a3, uint16_t a4, double a5, S26 a6, int32_t a7, uint16_t a8, int32_t a9, int8_t a10, int32_t a11, float a12, S20 a13);
static void t6(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 1, 1);
    put(1, 4, 4, 0);
    put(2, 0, 4, 0);
    put(3, 0, 1, 1);
    put(3, 4, 4, 0);
    put(4, 0, 2, 0);
    put(5, 0, 8, 0);
    put(6, 0, 1, 1);
    put(6, 4, 4, 0);
    put(7, 0, 4, 0);
    put(8, 0, 2, 0);
    put(9, 0, 4, 0);
    put(10, 0, 1, 0);
    put(11, 0, 4, 0);
    put(12, 0, 4, 0);
    put(13, 0, 1, 0);
    put(25, 0, 16, 0);
    S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S26 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    S26 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S26 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    int32_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    uint16_t a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    int32_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    int8_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    int32_t a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
    float a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
    S20 a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_f6(7, a3, a12, a2, a6, a7, a8, a9, a4, a11, a5, a13, a10, a1, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f6 steps %lld\n", (long long)steps); }
    eq("tail_f6", 0, 0, 0, 1);
    eq("tail_f6", 1, 1, 0, 1);
    eq("tail_f6", 1, 1, 4, 4);
    eq("tail_f6", 2, 2, 0, 4);
    eq("tail_f6", 3, 3, 0, 1);
    eq("tail_f6", 3, 3, 4, 4);
    eq("tail_f6", 4, 4, 0, 2);
    eq("tail_f6", 5, 5, 0, 8);
    eq("tail_f6", 6, 6, 0, 1);
    eq("tail_f6", 6, 6, 4, 4);
    eq("tail_f6", 7, 7, 0, 4);
    eq("tail_f6", 8, 8, 0, 2);
    eq("tail_f6", 9, 9, 0, 4);
    eq("tail_f6", 10, 10, 0, 1);
    eq("tail_f6", 11, 11, 0, 4);
    eq("tail_f6", 12, 12, 0, 4);
    eq("tail_f6", 13, 13, 0, 1);
    eq("tail_f6", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l6(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l6 steps %lld\n", (long long)steps); }
    eq("tail_l6", 0, 0, 0, 1);
    eq("tail_l6", 1, 1, 0, 1);
    eq("tail_l6", 1, 1, 4, 4);
    eq("tail_l6", 2, 2, 0, 4);
    eq("tail_l6", 3, 3, 0, 1);
    eq("tail_l6", 3, 3, 4, 4);
    eq("tail_l6", 4, 4, 0, 2);
    eq("tail_l6", 5, 5, 0, 8);
    eq("tail_l6", 6, 6, 0, 1);
    eq("tail_l6", 6, 6, 4, 4);
    eq("tail_l6", 7, 7, 0, 4);
    eq("tail_l6", 8, 8, 0, 2);
    eq("tail_l6", 9, 9, 0, 4);
    eq("tail_l6", 10, 10, 0, 1);
    eq("tail_l6", 11, 11, 0, 4);
    eq("tail_l6", 12, 12, 0, 4);
    eq("tail_l6", 13, 13, 0, 1);
    eq("tail_l6", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l6(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l6 steps %lld\n", (long long)steps); }
    eq("tail_l6", 0, 0, 0, 1);
    eq("tail_l6", 1, 3, 0, 1);
    eq("tail_l6", 1, 3, 4, 4);
    eq("tail_l6", 2, 7, 0, 4);
    eq("tail_l6", 3, 6, 0, 1);
    eq("tail_l6", 3, 6, 4, 4);
    eq("tail_l6", 4, 8, 0, 2);
    eq("tail_l6", 5, 5, 0, 8);
    eq("tail_l6", 6, 1, 0, 1);
    eq("tail_l6", 6, 1, 4, 4);
    eq("tail_l6", 7, 9, 0, 4);
    eq("tail_l6", 8, 4, 0, 2);
    eq("tail_l6", 9, 11, 0, 4);
    eq("tail_l6", 10, 10, 0, 1);
    eq("tail_l6", 11, 2, 0, 4);
    eq("tail_l6", 12, 12, 0, 4);
    eq("tail_l6", 13, 13, 0, 1);
    eq("tail_l6", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l6(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l6 steps %lld\n", (long long)steps); }
    eq("tail_l6", 0, 0, 0, 1);
    eq("tail_l6", 1, 6, 0, 1);
    eq("tail_l6", 1, 6, 4, 4);
    eq("tail_l6", 2, 9, 0, 4);
    eq("tail_l6", 3, 1, 0, 1);
    eq("tail_l6", 3, 1, 4, 4);
    eq("tail_l6", 4, 4, 0, 2);
    eq("tail_l6", 5, 5, 0, 8);
    eq("tail_l6", 6, 3, 0, 1);
    eq("tail_l6", 6, 3, 4, 4);
    eq("tail_l6", 7, 11, 0, 4);
    eq("tail_l6", 8, 8, 0, 2);
    eq("tail_l6", 9, 2, 0, 4);
    eq("tail_l6", 10, 10, 0, 1);
    eq("tail_l6", 11, 7, 0, 4);
    eq("tail_l6", 12, 12, 0, 4);
    eq("tail_l6", 13, 13, 0, 1);
    eq("tail_l6", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l6(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l6 steps %lld\n", (long long)steps); }
    eq("tail_l6", 0, 0, 0, 1);
    eq("tail_l6", 1, 6, 0, 1);
    eq("tail_l6", 1, 6, 4, 4);
    eq("tail_l6", 2, 7, 0, 4);
    eq("tail_l6", 3, 1, 0, 1);
    eq("tail_l6", 3, 1, 4, 4);
    eq("tail_l6", 4, 8, 0, 2);
    eq("tail_l6", 5, 5, 0, 8);
    eq("tail_l6", 6, 3, 0, 1);
    eq("tail_l6", 6, 3, 4, 4);
    eq("tail_l6", 7, 9, 0, 4);
    eq("tail_l6", 8, 4, 0, 2);
    eq("tail_l6", 9, 11, 0, 4);
    eq("tail_l6", 10, 10, 0, 1);
    eq("tail_l6", 11, 2, 0, 4);
    eq("tail_l6", 12, 12, 0, 4);
    eq("tail_l6", 13, 13, 0, 1);
    eq("tail_l6", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_o6(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o6 steps %lld\n", (long long)steps); }
    eq("tail_o6", 0, 0, 0, 1);
    eq("tail_o6", 1, 6, 0, 1);
    eq("tail_o6", 1, 6, 4, 4);
    eq("tail_o6", 2, 9, 0, 4);
    eq("tail_o6", 3, 1, 0, 1);
    eq("tail_o6", 3, 1, 4, 4);
    eq("tail_o6", 4, 4, 0, 2);
    eq("tail_o6", 5, 5, 0, 8);
    eq("tail_o6", 6, 3, 0, 1);
    eq("tail_o6", 6, 3, 4, 4);
    eq("tail_o6", 7, 11, 0, 4);
    eq("tail_o6", 8, 8, 0, 2);
    eq("tail_o6", 9, 2, 0, 4);
    eq("tail_o6", 10, 10, 0, 1);
    eq("tail_o6", 11, 7, 0, 4);
    eq("tail_o6", 12, 12, 0, 4);
    eq("tail_o6", 13, 13, 0, 1);
    eq("tail_o6", 25, 25, 0, 16);
  }
  { S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S26 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { S26 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S26 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { int32_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { uint16_t a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { int32_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { int8_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  { int32_t a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
  { float a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
  { S20 a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
  steps = -1; tail_l6(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l6\n"); }
  steps = -1; tail_o6(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o6 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
S17 tail_c7(int64_t n, int64_t a0, double a1) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); S17 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S17 tail_f7(int64_t n, int64_t a0, double a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25);
S17 tail_l7(int64_t n, int64_t a0, double a1);
S17 tail_o7(int64_t n, int64_t a0, double a1);
static void t7(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(1, 0, 8, 0);
    put(25, 0, 8, 0);
    put(25, 8, 8, 0);
    put(25, 16, 8, 0);
    put(25, 24, 8, 0);
    put(25, 32, 8, 0);
    put(25, 40, 8, 0);
    put(25, 48, 8, 0);
    put(25, 56, 8, 0);
    put(25, 64, 16, 0);
    put(25, 80, 2, 0);
    put(25, 88, 8, 0);
    put(25, 96, 1, 1);
    int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    double a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S17 r = tail_f7(7, a0, a1, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f7 steps %lld\n", (long long)steps); }
    eq("tail_f7", 0, 0, 0, 8);
    eq("tail_f7", 1, 1, 0, 8);
    eq("tail_f7", 25, 25, 0, 8);
    eq("tail_f7", 25, 25, 8, 8);
    eq("tail_f7", 25, 25, 16, 8);
    eq("tail_f7", 25, 25, 24, 8);
    eq("tail_f7", 25, 25, 32, 8);
    eq("tail_f7", 25, 25, 40, 8);
    eq("tail_f7", 25, 25, 48, 8);
    eq("tail_f7", 25, 25, 56, 8);
    eq("tail_f7", 25, 25, 64, 16);
    eq("tail_f7", 25, 25, 80, 2);
    eq("tail_f7", 25, 25, 88, 8);
    eq("tail_f7", 25, 25, 96, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S17 r = tail_l7(0, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l7 steps %lld\n", (long long)steps); }
    eq("tail_l7", 0, 0, 0, 8);
    eq("tail_l7", 1, 1, 0, 8);
    eq("tail_l7", 25, 25, 0, 8);
    eq("tail_l7", 25, 25, 8, 8);
    eq("tail_l7", 25, 25, 16, 8);
    eq("tail_l7", 25, 25, 24, 8);
    eq("tail_l7", 25, 25, 32, 8);
    eq("tail_l7", 25, 25, 40, 8);
    eq("tail_l7", 25, 25, 48, 8);
    eq("tail_l7", 25, 25, 56, 8);
    eq("tail_l7", 25, 25, 64, 16);
    eq("tail_l7", 25, 25, 80, 2);
    eq("tail_l7", 25, 25, 88, 8);
    eq("tail_l7", 25, 25, 96, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S17 r = tail_l7(1, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l7 steps %lld\n", (long long)steps); }
    eq("tail_l7", 0, 0, 0, 8);
    eq("tail_l7", 1, 1, 0, 8);
    eq("tail_l7", 25, 25, 0, 8);
    eq("tail_l7", 25, 25, 8, 8);
    eq("tail_l7", 25, 25, 16, 8);
    eq("tail_l7", 25, 25, 24, 8);
    eq("tail_l7", 25, 25, 32, 8);
    eq("tail_l7", 25, 25, 40, 8);
    eq("tail_l7", 25, 25, 48, 8);
    eq("tail_l7", 25, 25, 56, 8);
    eq("tail_l7", 25, 25, 64, 16);
    eq("tail_l7", 25, 25, 80, 2);
    eq("tail_l7", 25, 25, 88, 8);
    eq("tail_l7", 25, 25, 96, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S17 r = tail_l7(2, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l7 steps %lld\n", (long long)steps); }
    eq("tail_l7", 0, 0, 0, 8);
    eq("tail_l7", 1, 1, 0, 8);
    eq("tail_l7", 25, 25, 0, 8);
    eq("tail_l7", 25, 25, 8, 8);
    eq("tail_l7", 25, 25, 16, 8);
    eq("tail_l7", 25, 25, 24, 8);
    eq("tail_l7", 25, 25, 32, 8);
    eq("tail_l7", 25, 25, 40, 8);
    eq("tail_l7", 25, 25, 48, 8);
    eq("tail_l7", 25, 25, 56, 8);
    eq("tail_l7", 25, 25, 64, 16);
    eq("tail_l7", 25, 25, 80, 2);
    eq("tail_l7", 25, 25, 88, 8);
    eq("tail_l7", 25, 25, 96, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S17 r = tail_l7(5, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l7 steps %lld\n", (long long)steps); }
    eq("tail_l7", 0, 0, 0, 8);
    eq("tail_l7", 1, 1, 0, 8);
    eq("tail_l7", 25, 25, 0, 8);
    eq("tail_l7", 25, 25, 8, 8);
    eq("tail_l7", 25, 25, 16, 8);
    eq("tail_l7", 25, 25, 24, 8);
    eq("tail_l7", 25, 25, 32, 8);
    eq("tail_l7", 25, 25, 40, 8);
    eq("tail_l7", 25, 25, 48, 8);
    eq("tail_l7", 25, 25, 56, 8);
    eq("tail_l7", 25, 25, 64, 16);
    eq("tail_l7", 25, 25, 80, 2);
    eq("tail_l7", 25, 25, 88, 8);
    eq("tail_l7", 25, 25, 96, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S17 r = tail_o7(5, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o7 steps %lld\n", (long long)steps); }
    eq("tail_o7", 0, 0, 0, 8);
    eq("tail_o7", 1, 1, 0, 8);
    eq("tail_o7", 25, 25, 0, 8);
    eq("tail_o7", 25, 25, 8, 8);
    eq("tail_o7", 25, 25, 16, 8);
    eq("tail_o7", 25, 25, 24, 8);
    eq("tail_o7", 25, 25, 32, 8);
    eq("tail_o7", 25, 25, 40, 8);
    eq("tail_o7", 25, 25, 48, 8);
    eq("tail_o7", 25, 25, 56, 8);
    eq("tail_o7", 25, 25, 64, 16);
    eq("tail_o7", 25, 25, 80, 2);
    eq("tail_o7", 25, 25, 88, 8);
    eq("tail_o7", 25, 25, 96, 1);
  }
  { int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { double a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  steps = -1; tail_l7(1000000, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l7\n"); }
  steps = -1; tail_o7(1000001, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o7 %lld\n", (long long)steps); }
  }
  }
}
S9 tail_c8(int64_t n, int8_t a0, void * a1, S20 a2, double a3, _Bool a4, _Bool a5, S26 a6, int64_t a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); S9 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S9 tail_f8(int64_t n, int8_t a0, void * a1, S20 a2, double a3, _Bool a4, _Bool a5, S26 a6, int64_t a7);
S9 tail_l8(int64_t n, int8_t a0, void * a1, S20 a2, double a3, _Bool a4, _Bool a5, S26 a6, int64_t a7);
S9 tail_o8(int64_t n, int8_t a0, void * a1, S20 a2, double a3, _Bool a4, _Bool a5, S26 a6, int64_t a7);
static void t8(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 8, 0);
    put(2, 0, 1, 0);
    put(3, 0, 8, 0);
    put(4, 0, 1, 1);
    put(5, 0, 1, 1);
    put(6, 0, 1, 1);
    put(6, 4, 4, 0);
    put(7, 0, 8, 0);
    put(25, 0, 8, 0);
    put(25, 8, 1, 1);
    put(25, 9, 4, 0);
    put(25, 13, 4, 0);
    put(25, 17, 4, 0);
    put(25, 21, 4, 0);
    put(25, 25, 4, 0);
    put(25, 29, 4, 0);
    put(25, 33, 4, 0);
    put(25, 37, 4, 0);
    put(25, 41, 4, 0);
    put(25, 45, 4, 0);
    put(25, 64, 16, 0);
    put(25, 80, 1, 1);
    put(25, 88, 8, 0);
    put(25, 96, 8, 0);
    int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    _Bool a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S26 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    int64_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_f8(7, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f8 steps %lld\n", (long long)steps); }
    eq("tail_f8", 0, 0, 0, 1);
    eq("tail_f8", 1, 1, 0, 8);
    eq("tail_f8", 2, 2, 0, 1);
    eq("tail_f8", 3, 3, 0, 8);
    eq("tail_f8", 4, 4, 0, 1);
    eq("tail_f8", 5, 5, 0, 1);
    eq("tail_f8", 6, 6, 0, 1);
    eq("tail_f8", 6, 6, 4, 4);
    eq("tail_f8", 7, 7, 0, 8);
    eq("tail_f8", 25, 25, 0, 8);
    eq("tail_f8", 25, 25, 8, 1);
    eq("tail_f8", 25, 25, 9, 4);
    eq("tail_f8", 25, 25, 13, 4);
    eq("tail_f8", 25, 25, 17, 4);
    eq("tail_f8", 25, 25, 21, 4);
    eq("tail_f8", 25, 25, 25, 4);
    eq("tail_f8", 25, 25, 29, 4);
    eq("tail_f8", 25, 25, 33, 4);
    eq("tail_f8", 25, 25, 37, 4);
    eq("tail_f8", 25, 25, 41, 4);
    eq("tail_f8", 25, 25, 45, 4);
    eq("tail_f8", 25, 25, 64, 16);
    eq("tail_f8", 25, 25, 80, 1);
    eq("tail_f8", 25, 25, 88, 8);
    eq("tail_f8", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_l8(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l8 steps %lld\n", (long long)steps); }
    eq("tail_l8", 0, 0, 0, 1);
    eq("tail_l8", 1, 1, 0, 8);
    eq("tail_l8", 2, 2, 0, 1);
    eq("tail_l8", 3, 3, 0, 8);
    eq("tail_l8", 4, 4, 0, 1);
    eq("tail_l8", 5, 5, 0, 1);
    eq("tail_l8", 6, 6, 0, 1);
    eq("tail_l8", 6, 6, 4, 4);
    eq("tail_l8", 7, 7, 0, 8);
    eq("tail_l8", 25, 25, 0, 8);
    eq("tail_l8", 25, 25, 8, 1);
    eq("tail_l8", 25, 25, 9, 4);
    eq("tail_l8", 25, 25, 13, 4);
    eq("tail_l8", 25, 25, 17, 4);
    eq("tail_l8", 25, 25, 21, 4);
    eq("tail_l8", 25, 25, 25, 4);
    eq("tail_l8", 25, 25, 29, 4);
    eq("tail_l8", 25, 25, 33, 4);
    eq("tail_l8", 25, 25, 37, 4);
    eq("tail_l8", 25, 25, 41, 4);
    eq("tail_l8", 25, 25, 45, 4);
    eq("tail_l8", 25, 25, 64, 16);
    eq("tail_l8", 25, 25, 80, 1);
    eq("tail_l8", 25, 25, 88, 8);
    eq("tail_l8", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_l8(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l8 steps %lld\n", (long long)steps); }
    eq("tail_l8", 0, 0, 0, 1);
    eq("tail_l8", 1, 1, 0, 8);
    eq("tail_l8", 2, 2, 0, 1);
    eq("tail_l8", 3, 3, 0, 8);
    eq("tail_l8", 4, 5, 0, 1);
    eq("tail_l8", 5, 4, 0, 1);
    eq("tail_l8", 6, 6, 0, 1);
    eq("tail_l8", 6, 6, 4, 4);
    eq("tail_l8", 7, 7, 0, 8);
    eq("tail_l8", 25, 25, 0, 8);
    eq("tail_l8", 25, 25, 8, 1);
    eq("tail_l8", 25, 25, 9, 4);
    eq("tail_l8", 25, 25, 13, 4);
    eq("tail_l8", 25, 25, 17, 4);
    eq("tail_l8", 25, 25, 21, 4);
    eq("tail_l8", 25, 25, 25, 4);
    eq("tail_l8", 25, 25, 29, 4);
    eq("tail_l8", 25, 25, 33, 4);
    eq("tail_l8", 25, 25, 37, 4);
    eq("tail_l8", 25, 25, 41, 4);
    eq("tail_l8", 25, 25, 45, 4);
    eq("tail_l8", 25, 25, 64, 16);
    eq("tail_l8", 25, 25, 80, 1);
    eq("tail_l8", 25, 25, 88, 8);
    eq("tail_l8", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_l8(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l8 steps %lld\n", (long long)steps); }
    eq("tail_l8", 0, 0, 0, 1);
    eq("tail_l8", 1, 1, 0, 8);
    eq("tail_l8", 2, 2, 0, 1);
    eq("tail_l8", 3, 3, 0, 8);
    eq("tail_l8", 4, 4, 0, 1);
    eq("tail_l8", 5, 5, 0, 1);
    eq("tail_l8", 6, 6, 0, 1);
    eq("tail_l8", 6, 6, 4, 4);
    eq("tail_l8", 7, 7, 0, 8);
    eq("tail_l8", 25, 25, 0, 8);
    eq("tail_l8", 25, 25, 8, 1);
    eq("tail_l8", 25, 25, 9, 4);
    eq("tail_l8", 25, 25, 13, 4);
    eq("tail_l8", 25, 25, 17, 4);
    eq("tail_l8", 25, 25, 21, 4);
    eq("tail_l8", 25, 25, 25, 4);
    eq("tail_l8", 25, 25, 29, 4);
    eq("tail_l8", 25, 25, 33, 4);
    eq("tail_l8", 25, 25, 37, 4);
    eq("tail_l8", 25, 25, 41, 4);
    eq("tail_l8", 25, 25, 45, 4);
    eq("tail_l8", 25, 25, 64, 16);
    eq("tail_l8", 25, 25, 80, 1);
    eq("tail_l8", 25, 25, 88, 8);
    eq("tail_l8", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_l8(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l8 steps %lld\n", (long long)steps); }
    eq("tail_l8", 0, 0, 0, 1);
    eq("tail_l8", 1, 1, 0, 8);
    eq("tail_l8", 2, 2, 0, 1);
    eq("tail_l8", 3, 3, 0, 8);
    eq("tail_l8", 4, 5, 0, 1);
    eq("tail_l8", 5, 4, 0, 1);
    eq("tail_l8", 6, 6, 0, 1);
    eq("tail_l8", 6, 6, 4, 4);
    eq("tail_l8", 7, 7, 0, 8);
    eq("tail_l8", 25, 25, 0, 8);
    eq("tail_l8", 25, 25, 8, 1);
    eq("tail_l8", 25, 25, 9, 4);
    eq("tail_l8", 25, 25, 13, 4);
    eq("tail_l8", 25, 25, 17, 4);
    eq("tail_l8", 25, 25, 21, 4);
    eq("tail_l8", 25, 25, 25, 4);
    eq("tail_l8", 25, 25, 29, 4);
    eq("tail_l8", 25, 25, 33, 4);
    eq("tail_l8", 25, 25, 37, 4);
    eq("tail_l8", 25, 25, 41, 4);
    eq("tail_l8", 25, 25, 45, 4);
    eq("tail_l8", 25, 25, 64, 16);
    eq("tail_l8", 25, 25, 80, 1);
    eq("tail_l8", 25, 25, 88, 8);
    eq("tail_l8", 25, 25, 96, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S9 r = tail_o8(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o8 steps %lld\n", (long long)steps); }
    eq("tail_o8", 0, 0, 0, 1);
    eq("tail_o8", 1, 1, 0, 8);
    eq("tail_o8", 2, 2, 0, 1);
    eq("tail_o8", 3, 3, 0, 8);
    eq("tail_o8", 4, 4, 0, 1);
    eq("tail_o8", 5, 5, 0, 1);
    eq("tail_o8", 6, 6, 0, 1);
    eq("tail_o8", 6, 6, 4, 4);
    eq("tail_o8", 7, 7, 0, 8);
    eq("tail_o8", 25, 25, 0, 8);
    eq("tail_o8", 25, 25, 8, 1);
    eq("tail_o8", 25, 25, 9, 4);
    eq("tail_o8", 25, 25, 13, 4);
    eq("tail_o8", 25, 25, 17, 4);
    eq("tail_o8", 25, 25, 21, 4);
    eq("tail_o8", 25, 25, 25, 4);
    eq("tail_o8", 25, 25, 29, 4);
    eq("tail_o8", 25, 25, 33, 4);
    eq("tail_o8", 25, 25, 37, 4);
    eq("tail_o8", 25, 25, 41, 4);
    eq("tail_o8", 25, 25, 45, 4);
    eq("tail_o8", 25, 25, 64, 16);
    eq("tail_o8", 25, 25, 80, 1);
    eq("tail_o8", 25, 25, 88, 8);
    eq("tail_o8", 25, 25, 96, 8);
  }
  { int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { _Bool a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S26 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { int64_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l8(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l8\n"); }
  steps = -1; tail_o8(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o8 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
S26 tail_c9(int64_t n, int8_t a0, S26 a1, S20 a2, double a3, S20 a4, double a5, S20 a6, int8_t a7, double a8, int64_t a9, uint16_t a10, S26 a11, int32_t a12, S26 a13) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); memcpy(tail_out_buf + 11264, &a11, sizeof a11); memcpy(tail_out_buf + 12288, &a12, sizeof a12); memcpy(tail_out_buf + 13312, &a13, sizeof a13); S26 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S26 tail_f9(int64_t n, int8_t a0, S26 a1, S20 a2, double a3, S20 a4, double a5, S20 a6, int8_t a7, double a8, int64_t a9, uint16_t a10, S26 a11, int32_t a12, S26 a13);
S26 tail_l9(int64_t n, int8_t a0, S26 a1, S20 a2, double a3, S20 a4, double a5, S20 a6, int8_t a7, double a8, int64_t a9, uint16_t a10, S26 a11, int32_t a12, S26 a13);
S26 tail_o9(int64_t n, int8_t a0, S26 a1, S20 a2, double a3, S20 a4, double a5, S20 a6, int8_t a7, double a8, int64_t a9, uint16_t a10, S26 a11, int32_t a12, S26 a13);
static void t9(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 1, 1);
    put(1, 4, 4, 0);
    put(2, 0, 1, 0);
    put(3, 0, 8, 0);
    put(4, 0, 1, 0);
    put(5, 0, 8, 0);
    put(6, 0, 1, 0);
    put(7, 0, 1, 0);
    put(8, 0, 8, 0);
    put(9, 0, 8, 0);
    put(10, 0, 2, 0);
    put(11, 0, 1, 1);
    put(11, 4, 4, 0);
    put(12, 0, 4, 0);
    put(13, 0, 1, 1);
    put(13, 4, 4, 0);
    put(25, 0, 1, 1);
    put(25, 4, 4, 0);
    int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S26 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S20 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    int8_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    double a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    int64_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    uint16_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    S26 a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
    int32_t a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
    S26 a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S26 r = tail_f9(7, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f9 steps %lld\n", (long long)steps); }
    eq("tail_f9", 0, 0, 0, 1);
    eq("tail_f9", 1, 1, 0, 1);
    eq("tail_f9", 1, 1, 4, 4);
    eq("tail_f9", 2, 2, 0, 1);
    eq("tail_f9", 3, 3, 0, 8);
    eq("tail_f9", 4, 4, 0, 1);
    eq("tail_f9", 5, 5, 0, 8);
    eq("tail_f9", 6, 6, 0, 1);
    eq("tail_f9", 7, 7, 0, 1);
    eq("tail_f9", 8, 8, 0, 8);
    eq("tail_f9", 9, 9, 0, 8);
    eq("tail_f9", 10, 10, 0, 2);
    eq("tail_f9", 11, 11, 0, 1);
    eq("tail_f9", 11, 11, 4, 4);
    eq("tail_f9", 12, 12, 0, 4);
    eq("tail_f9", 13, 13, 0, 1);
    eq("tail_f9", 13, 13, 4, 4);
    eq("tail_f9", 25, 25, 0, 1);
    eq("tail_f9", 25, 25, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S26 r = tail_l9(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l9 steps %lld\n", (long long)steps); }
    eq("tail_l9", 0, 0, 0, 1);
    eq("tail_l9", 1, 1, 0, 1);
    eq("tail_l9", 1, 1, 4, 4);
    eq("tail_l9", 2, 2, 0, 1);
    eq("tail_l9", 3, 3, 0, 8);
    eq("tail_l9", 4, 4, 0, 1);
    eq("tail_l9", 5, 5, 0, 8);
    eq("tail_l9", 6, 6, 0, 1);
    eq("tail_l9", 7, 7, 0, 1);
    eq("tail_l9", 8, 8, 0, 8);
    eq("tail_l9", 9, 9, 0, 8);
    eq("tail_l9", 10, 10, 0, 2);
    eq("tail_l9", 11, 11, 0, 1);
    eq("tail_l9", 11, 11, 4, 4);
    eq("tail_l9", 12, 12, 0, 4);
    eq("tail_l9", 13, 13, 0, 1);
    eq("tail_l9", 13, 13, 4, 4);
    eq("tail_l9", 25, 25, 0, 1);
    eq("tail_l9", 25, 25, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S26 r = tail_l9(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l9 steps %lld\n", (long long)steps); }
    eq("tail_l9", 0, 7, 0, 1);
    eq("tail_l9", 1, 11, 0, 1);
    eq("tail_l9", 1, 11, 4, 4);
    eq("tail_l9", 2, 4, 0, 1);
    eq("tail_l9", 3, 3, 0, 8);
    eq("tail_l9", 4, 6, 0, 1);
    eq("tail_l9", 5, 8, 0, 8);
    eq("tail_l9", 6, 2, 0, 1);
    eq("tail_l9", 7, 0, 0, 1);
    eq("tail_l9", 8, 5, 0, 8);
    eq("tail_l9", 9, 9, 0, 8);
    eq("tail_l9", 10, 10, 0, 2);
    eq("tail_l9", 11, 13, 0, 1);
    eq("tail_l9", 11, 13, 4, 4);
    eq("tail_l9", 12, 12, 0, 4);
    eq("tail_l9", 13, 1, 0, 1);
    eq("tail_l9", 13, 1, 4, 4);
    eq("tail_l9", 25, 25, 0, 1);
    eq("tail_l9", 25, 25, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S26 r = tail_l9(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l9 steps %lld\n", (long long)steps); }
    eq("tail_l9", 0, 0, 0, 1);
    eq("tail_l9", 1, 13, 0, 1);
    eq("tail_l9", 1, 13, 4, 4);
    eq("tail_l9", 2, 6, 0, 1);
    eq("tail_l9", 3, 3, 0, 8);
    eq("tail_l9", 4, 2, 0, 1);
    eq("tail_l9", 5, 5, 0, 8);
    eq("tail_l9", 6, 4, 0, 1);
    eq("tail_l9", 7, 7, 0, 1);
    eq("tail_l9", 8, 8, 0, 8);
    eq("tail_l9", 9, 9, 0, 8);
    eq("tail_l9", 10, 10, 0, 2);
    eq("tail_l9", 11, 1, 0, 1);
    eq("tail_l9", 11, 1, 4, 4);
    eq("tail_l9", 12, 12, 0, 4);
    eq("tail_l9", 13, 11, 0, 1);
    eq("tail_l9", 13, 11, 4, 4);
    eq("tail_l9", 25, 25, 0, 1);
    eq("tail_l9", 25, 25, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S26 r = tail_l9(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l9 steps %lld\n", (long long)steps); }
    eq("tail_l9", 0, 7, 0, 1);
    eq("tail_l9", 1, 13, 0, 1);
    eq("tail_l9", 1, 13, 4, 4);
    eq("tail_l9", 2, 6, 0, 1);
    eq("tail_l9", 3, 3, 0, 8);
    eq("tail_l9", 4, 2, 0, 1);
    eq("tail_l9", 5, 8, 0, 8);
    eq("tail_l9", 6, 4, 0, 1);
    eq("tail_l9", 7, 0, 0, 1);
    eq("tail_l9", 8, 5, 0, 8);
    eq("tail_l9", 9, 9, 0, 8);
    eq("tail_l9", 10, 10, 0, 2);
    eq("tail_l9", 11, 1, 0, 1);
    eq("tail_l9", 11, 1, 4, 4);
    eq("tail_l9", 12, 12, 0, 4);
    eq("tail_l9", 13, 11, 0, 1);
    eq("tail_l9", 13, 11, 4, 4);
    eq("tail_l9", 25, 25, 0, 1);
    eq("tail_l9", 25, 25, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S26 r = tail_o9(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o9 steps %lld\n", (long long)steps); }
    eq("tail_o9", 0, 0, 0, 1);
    eq("tail_o9", 1, 13, 0, 1);
    eq("tail_o9", 1, 13, 4, 4);
    eq("tail_o9", 2, 6, 0, 1);
    eq("tail_o9", 3, 3, 0, 8);
    eq("tail_o9", 4, 2, 0, 1);
    eq("tail_o9", 5, 5, 0, 8);
    eq("tail_o9", 6, 4, 0, 1);
    eq("tail_o9", 7, 7, 0, 1);
    eq("tail_o9", 8, 8, 0, 8);
    eq("tail_o9", 9, 9, 0, 8);
    eq("tail_o9", 10, 10, 0, 2);
    eq("tail_o9", 11, 1, 0, 1);
    eq("tail_o9", 11, 1, 4, 4);
    eq("tail_o9", 12, 12, 0, 4);
    eq("tail_o9", 13, 11, 0, 1);
    eq("tail_o9", 13, 11, 4, 4);
    eq("tail_o9", 25, 25, 0, 1);
    eq("tail_o9", 25, 25, 4, 4);
  }
  { int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S26 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S20 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { int8_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { double a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { int64_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { uint16_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  { S26 a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
  { int32_t a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
  { S26 a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
  steps = -1; tail_l9(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l9\n"); }
  steps = -1; tail_o9(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o9 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
void tail_c10(int64_t n, S20 a0, S20 a1) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); }
void tail_f10(int64_t n, S20 a0, S20 a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25);
void tail_l10(int64_t n, S20 a0, S20 a1);
void tail_o10(int64_t n, S20 a0, S20 a1);
static void t10(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 1, 0);
    S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_f10(7, a0, a1, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k);
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f10 steps %lld\n", (long long)steps); }
    eq("tail_f10", 0, 0, 0, 1);
    eq("tail_f10", 1, 1, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l10(0, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l10 steps %lld\n", (long long)steps); }
    eq("tail_l10", 0, 0, 0, 1);
    eq("tail_l10", 1, 1, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l10(1, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l10 steps %lld\n", (long long)steps); }
    eq("tail_l10", 0, 1, 0, 1);
    eq("tail_l10", 1, 0, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l10(2, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l10 steps %lld\n", (long long)steps); }
    eq("tail_l10", 0, 0, 0, 1);
    eq("tail_l10", 1, 1, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l10(5, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l10 steps %lld\n", (long long)steps); }
    eq("tail_l10", 0, 1, 0, 1);
    eq("tail_l10", 1, 0, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_o10(5, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o10 steps %lld\n", (long long)steps); }
    eq("tail_o10", 0, 0, 0, 1);
    eq("tail_o10", 1, 1, 0, 1);
  }
  { S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  steps = -1; tail_l10(1000000, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l10\n"); }
  steps = -1; tail_o10(1000001, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o10 %lld\n", (long long)steps); }
  }
  }
}
int8_t tail_c11(int64_t n, int64_t a0, uint16_t a1) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); int8_t r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
int8_t tail_f11(int64_t n, int64_t a0, uint16_t a1);
int8_t tail_l11(int64_t n, int64_t a0, uint16_t a1);
int8_t tail_o11(int64_t n, int64_t a0, uint16_t a1);
static void t11(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(1, 0, 2, 0);
    put(25, 0, 1, 0);
    int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    uint16_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_f11(7, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f11 steps %lld\n", (long long)steps); }
    eq("tail_f11", 0, 0, 0, 8);
    eq("tail_f11", 1, 1, 0, 2);
    eq("tail_f11", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_l11(0, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l11 steps %lld\n", (long long)steps); }
    eq("tail_l11", 0, 0, 0, 8);
    eq("tail_l11", 1, 1, 0, 2);
    eq("tail_l11", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_l11(1, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l11 steps %lld\n", (long long)steps); }
    eq("tail_l11", 0, 0, 0, 8);
    eq("tail_l11", 1, 1, 0, 2);
    eq("tail_l11", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_l11(2, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l11 steps %lld\n", (long long)steps); }
    eq("tail_l11", 0, 0, 0, 8);
    eq("tail_l11", 1, 1, 0, 2);
    eq("tail_l11", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_l11(5, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l11 steps %lld\n", (long long)steps); }
    eq("tail_l11", 0, 0, 0, 8);
    eq("tail_l11", 1, 1, 0, 2);
    eq("tail_l11", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_o11(5, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o11 steps %lld\n", (long long)steps); }
    eq("tail_o11", 0, 0, 0, 8);
    eq("tail_o11", 1, 1, 0, 2);
    eq("tail_o11", 25, 25, 0, 1);
  }
  { int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { uint16_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  steps = -1; tail_l11(1000000, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l11\n"); }
  steps = -1; tail_o11(1000001, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o11 %lld\n", (long long)steps); }
  }
  }
}
S4 tail_c12(int64_t n, int8_t a0, uint16_t a1) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); S4 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S4 tail_f12(int64_t n, int8_t a0, uint16_t a1);
S4 tail_l12(int64_t n, int8_t a0, uint16_t a1);
S4 tail_o12(int64_t n, int8_t a0, uint16_t a1);
static void t12(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 2, 0);
    put(25, 0, 16, 0);
    put(25, 16, 1, 1);
    put(25, 17, 1, 1);
    put(25, 32, 16, 0);
    put(25, 48, 16, 0);
    put(25, 64, 16, 0);
    put(25, 80, 16, 0);
    put(25, 96, 4, 0);
    put(25, 100, 1, 0);
    int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    uint16_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S4 r = tail_f12(7, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f12 steps %lld\n", (long long)steps); }
    eq("tail_f12", 0, 0, 0, 1);
    eq("tail_f12", 1, 1, 0, 2);
    eq("tail_f12", 25, 25, 0, 16);
    eq("tail_f12", 25, 25, 16, 1);
    eq("tail_f12", 25, 25, 17, 1);
    eq("tail_f12", 25, 25, 32, 16);
    eq("tail_f12", 25, 25, 48, 16);
    eq("tail_f12", 25, 25, 64, 16);
    eq("tail_f12", 25, 25, 80, 16);
    eq("tail_f12", 25, 25, 96, 4);
    eq("tail_f12", 25, 25, 100, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S4 r = tail_l12(0, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l12 steps %lld\n", (long long)steps); }
    eq("tail_l12", 0, 0, 0, 1);
    eq("tail_l12", 1, 1, 0, 2);
    eq("tail_l12", 25, 25, 0, 16);
    eq("tail_l12", 25, 25, 16, 1);
    eq("tail_l12", 25, 25, 17, 1);
    eq("tail_l12", 25, 25, 32, 16);
    eq("tail_l12", 25, 25, 48, 16);
    eq("tail_l12", 25, 25, 64, 16);
    eq("tail_l12", 25, 25, 80, 16);
    eq("tail_l12", 25, 25, 96, 4);
    eq("tail_l12", 25, 25, 100, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S4 r = tail_l12(1, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l12 steps %lld\n", (long long)steps); }
    eq("tail_l12", 0, 0, 0, 1);
    eq("tail_l12", 1, 1, 0, 2);
    eq("tail_l12", 25, 25, 0, 16);
    eq("tail_l12", 25, 25, 16, 1);
    eq("tail_l12", 25, 25, 17, 1);
    eq("tail_l12", 25, 25, 32, 16);
    eq("tail_l12", 25, 25, 48, 16);
    eq("tail_l12", 25, 25, 64, 16);
    eq("tail_l12", 25, 25, 80, 16);
    eq("tail_l12", 25, 25, 96, 4);
    eq("tail_l12", 25, 25, 100, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S4 r = tail_l12(2, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l12 steps %lld\n", (long long)steps); }
    eq("tail_l12", 0, 0, 0, 1);
    eq("tail_l12", 1, 1, 0, 2);
    eq("tail_l12", 25, 25, 0, 16);
    eq("tail_l12", 25, 25, 16, 1);
    eq("tail_l12", 25, 25, 17, 1);
    eq("tail_l12", 25, 25, 32, 16);
    eq("tail_l12", 25, 25, 48, 16);
    eq("tail_l12", 25, 25, 64, 16);
    eq("tail_l12", 25, 25, 80, 16);
    eq("tail_l12", 25, 25, 96, 4);
    eq("tail_l12", 25, 25, 100, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S4 r = tail_l12(5, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l12 steps %lld\n", (long long)steps); }
    eq("tail_l12", 0, 0, 0, 1);
    eq("tail_l12", 1, 1, 0, 2);
    eq("tail_l12", 25, 25, 0, 16);
    eq("tail_l12", 25, 25, 16, 1);
    eq("tail_l12", 25, 25, 17, 1);
    eq("tail_l12", 25, 25, 32, 16);
    eq("tail_l12", 25, 25, 48, 16);
    eq("tail_l12", 25, 25, 64, 16);
    eq("tail_l12", 25, 25, 80, 16);
    eq("tail_l12", 25, 25, 96, 4);
    eq("tail_l12", 25, 25, 100, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S4 r = tail_o12(5, a0, a1); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o12 steps %lld\n", (long long)steps); }
    eq("tail_o12", 0, 0, 0, 1);
    eq("tail_o12", 1, 1, 0, 2);
    eq("tail_o12", 25, 25, 0, 16);
    eq("tail_o12", 25, 25, 16, 1);
    eq("tail_o12", 25, 25, 17, 1);
    eq("tail_o12", 25, 25, 32, 16);
    eq("tail_o12", 25, 25, 48, 16);
    eq("tail_o12", 25, 25, 64, 16);
    eq("tail_o12", 25, 25, 80, 16);
    eq("tail_o12", 25, 25, 96, 4);
    eq("tail_o12", 25, 25, 100, 1);
  }
  { int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { uint16_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  steps = -1; tail_l12(1000000, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l12\n"); }
  steps = -1; tail_o12(1000001, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o12 %lld\n", (long long)steps); }
  }
  }
}
v4f32 tail_c13(int64_t n, int32_t a0, S20 a1, void * a2, double a3, int32_t a4, _Bool a5, S26 a6, _Bool a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); v4f32 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
v4f32 tail_f13(int64_t n, int32_t a0, S26 a1, void * a2, S20 a3, double a4, _Bool a5, _Bool a6, int32_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31);
v4f32 tail_l13(int64_t n, int32_t a0, S20 a1, void * a2, double a3, int32_t a4, _Bool a5, S26 a6, _Bool a7);
v4f32 tail_o13(int64_t n, int32_t a0, S20 a1, void * a2, double a3, int32_t a4, _Bool a5, S26 a6, _Bool a7);
static void t13(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 4, 0);
    put(1, 0, 1, 0);
    put(2, 0, 8, 0);
    put(3, 0, 8, 0);
    put(4, 0, 4, 0);
    put(5, 0, 1, 1);
    put(6, 0, 1, 1);
    put(6, 4, 4, 0);
    put(7, 0, 1, 1);
    put(25, 0, 16, 0);
    int32_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    void * a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    int32_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S26 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    _Bool a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_f13(7, a4, a6, a2, a1, a3, a5, a7, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f13 steps %lld\n", (long long)steps); }
    eq("tail_f13", 0, 0, 0, 4);
    eq("tail_f13", 1, 1, 0, 1);
    eq("tail_f13", 2, 2, 0, 8);
    eq("tail_f13", 3, 3, 0, 8);
    eq("tail_f13", 4, 4, 0, 4);
    eq("tail_f13", 5, 5, 0, 1);
    eq("tail_f13", 6, 6, 0, 1);
    eq("tail_f13", 6, 6, 4, 4);
    eq("tail_f13", 7, 7, 0, 1);
    eq("tail_f13", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l13(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l13 steps %lld\n", (long long)steps); }
    eq("tail_l13", 0, 0, 0, 4);
    eq("tail_l13", 1, 1, 0, 1);
    eq("tail_l13", 2, 2, 0, 8);
    eq("tail_l13", 3, 3, 0, 8);
    eq("tail_l13", 4, 4, 0, 4);
    eq("tail_l13", 5, 5, 0, 1);
    eq("tail_l13", 6, 6, 0, 1);
    eq("tail_l13", 6, 6, 4, 4);
    eq("tail_l13", 7, 7, 0, 1);
    eq("tail_l13", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l13(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l13 steps %lld\n", (long long)steps); }
    eq("tail_l13", 0, 0, 0, 4);
    eq("tail_l13", 1, 1, 0, 1);
    eq("tail_l13", 2, 2, 0, 8);
    eq("tail_l13", 3, 3, 0, 8);
    eq("tail_l13", 4, 4, 0, 4);
    eq("tail_l13", 5, 7, 0, 1);
    eq("tail_l13", 6, 6, 0, 1);
    eq("tail_l13", 6, 6, 4, 4);
    eq("tail_l13", 7, 5, 0, 1);
    eq("tail_l13", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l13(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l13 steps %lld\n", (long long)steps); }
    eq("tail_l13", 0, 0, 0, 4);
    eq("tail_l13", 1, 1, 0, 1);
    eq("tail_l13", 2, 2, 0, 8);
    eq("tail_l13", 3, 3, 0, 8);
    eq("tail_l13", 4, 4, 0, 4);
    eq("tail_l13", 5, 5, 0, 1);
    eq("tail_l13", 6, 6, 0, 1);
    eq("tail_l13", 6, 6, 4, 4);
    eq("tail_l13", 7, 7, 0, 1);
    eq("tail_l13", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l13(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l13 steps %lld\n", (long long)steps); }
    eq("tail_l13", 0, 0, 0, 4);
    eq("tail_l13", 1, 1, 0, 1);
    eq("tail_l13", 2, 2, 0, 8);
    eq("tail_l13", 3, 3, 0, 8);
    eq("tail_l13", 4, 4, 0, 4);
    eq("tail_l13", 5, 7, 0, 1);
    eq("tail_l13", 6, 6, 0, 1);
    eq("tail_l13", 6, 6, 4, 4);
    eq("tail_l13", 7, 5, 0, 1);
    eq("tail_l13", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_o13(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o13 steps %lld\n", (long long)steps); }
    eq("tail_o13", 0, 0, 0, 4);
    eq("tail_o13", 1, 1, 0, 1);
    eq("tail_o13", 2, 2, 0, 8);
    eq("tail_o13", 3, 3, 0, 8);
    eq("tail_o13", 4, 4, 0, 4);
    eq("tail_o13", 5, 5, 0, 1);
    eq("tail_o13", 6, 6, 0, 1);
    eq("tail_o13", 6, 6, 4, 4);
    eq("tail_o13", 7, 7, 0, 1);
    eq("tail_o13", 25, 25, 0, 16);
  }
  { int32_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { void * a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { int32_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S26 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { _Bool a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l13(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l13\n"); }
  steps = -1; tail_o13(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o13 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
void * tail_c14(int64_t n, int64_t a0, S11 a1, float a2, S11 a3, S11 a4, int32_t a5, S11 a6, void * a7, _Bool a8, void * a9, S11 a10, S11 a11, S11 a12, void * a13) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); memcpy(tail_out_buf + 11264, &a11, sizeof a11); memcpy(tail_out_buf + 12288, &a12, sizeof a12); memcpy(tail_out_buf + 13312, &a13, sizeof a13); void * r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
void * tail_f14(int64_t n, int32_t a0, S11 a1, S11 a2, void * a3, S11 a4, void * a5, void * a6, S11 a7, S11 a8, S11 a9, int64_t a10, S11 a11, _Bool a12, float a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34, int64_t a35, int64_t a36, int64_t a37);
void * tail_l14(int64_t n, int64_t a0, S11 a1, float a2, S11 a3, S11 a4, int32_t a5, S11 a6, void * a7, _Bool a8, void * a9, S11 a10, S11 a11, S11 a12, void * a13);
void * tail_o14(int64_t n, int64_t a0, S11 a1, float a2, S11 a3, S11 a4, int32_t a5, S11 a6, void * a7, _Bool a8, void * a9, S11 a10, S11 a11, S11 a12, void * a13);
static void t14(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(1, 0, 2, 0);
    put(1, 2, 2, 0);
    put(2, 0, 4, 0);
    put(3, 0, 2, 0);
    put(3, 2, 2, 0);
    put(4, 0, 2, 0);
    put(4, 2, 2, 0);
    put(5, 0, 4, 0);
    put(6, 0, 2, 0);
    put(6, 2, 2, 0);
    put(7, 0, 8, 0);
    put(8, 0, 1, 1);
    put(9, 0, 8, 0);
    put(10, 0, 2, 0);
    put(10, 2, 2, 0);
    put(11, 0, 2, 0);
    put(11, 2, 2, 0);
    put(12, 0, 2, 0);
    put(12, 2, 2, 0);
    put(13, 0, 8, 0);
    put(25, 0, 8, 0);
    int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S11 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    S11 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S11 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    int32_t a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    void * a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    _Bool a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    void * a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    S11 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    S11 a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
    S11 a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
    void * a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { void * r = tail_f14(7, a5, a1, a6, a9, a3, a7, a13, a4, a10, a11, a0, a12, a8, a2, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f14 steps %lld\n", (long long)steps); }
    eq("tail_f14", 0, 0, 0, 8);
    eq("tail_f14", 1, 1, 0, 2);
    eq("tail_f14", 1, 1, 2, 2);
    eq("tail_f14", 2, 2, 0, 4);
    eq("tail_f14", 3, 3, 0, 2);
    eq("tail_f14", 3, 3, 2, 2);
    eq("tail_f14", 4, 4, 0, 2);
    eq("tail_f14", 4, 4, 2, 2);
    eq("tail_f14", 5, 5, 0, 4);
    eq("tail_f14", 6, 6, 0, 2);
    eq("tail_f14", 6, 6, 2, 2);
    eq("tail_f14", 7, 7, 0, 8);
    eq("tail_f14", 8, 8, 0, 1);
    eq("tail_f14", 9, 9, 0, 8);
    eq("tail_f14", 10, 10, 0, 2);
    eq("tail_f14", 10, 10, 2, 2);
    eq("tail_f14", 11, 11, 0, 2);
    eq("tail_f14", 11, 11, 2, 2);
    eq("tail_f14", 12, 12, 0, 2);
    eq("tail_f14", 12, 12, 2, 2);
    eq("tail_f14", 13, 13, 0, 8);
    eq("tail_f14", 25, 25, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { void * r = tail_l14(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l14 steps %lld\n", (long long)steps); }
    eq("tail_l14", 0, 0, 0, 8);
    eq("tail_l14", 1, 1, 0, 2);
    eq("tail_l14", 1, 1, 2, 2);
    eq("tail_l14", 2, 2, 0, 4);
    eq("tail_l14", 3, 3, 0, 2);
    eq("tail_l14", 3, 3, 2, 2);
    eq("tail_l14", 4, 4, 0, 2);
    eq("tail_l14", 4, 4, 2, 2);
    eq("tail_l14", 5, 5, 0, 4);
    eq("tail_l14", 6, 6, 0, 2);
    eq("tail_l14", 6, 6, 2, 2);
    eq("tail_l14", 7, 7, 0, 8);
    eq("tail_l14", 8, 8, 0, 1);
    eq("tail_l14", 9, 9, 0, 8);
    eq("tail_l14", 10, 10, 0, 2);
    eq("tail_l14", 10, 10, 2, 2);
    eq("tail_l14", 11, 11, 0, 2);
    eq("tail_l14", 11, 11, 2, 2);
    eq("tail_l14", 12, 12, 0, 2);
    eq("tail_l14", 12, 12, 2, 2);
    eq("tail_l14", 13, 13, 0, 8);
    eq("tail_l14", 25, 25, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { void * r = tail_l14(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l14 steps %lld\n", (long long)steps); }
    eq("tail_l14", 0, 0, 0, 8);
    eq("tail_l14", 1, 3, 0, 2);
    eq("tail_l14", 1, 3, 2, 2);
    eq("tail_l14", 2, 2, 0, 4);
    eq("tail_l14", 3, 4, 0, 2);
    eq("tail_l14", 3, 4, 2, 2);
    eq("tail_l14", 4, 6, 0, 2);
    eq("tail_l14", 4, 6, 2, 2);
    eq("tail_l14", 5, 5, 0, 4);
    eq("tail_l14", 6, 10, 0, 2);
    eq("tail_l14", 6, 10, 2, 2);
    eq("tail_l14", 7, 9, 0, 8);
    eq("tail_l14", 8, 8, 0, 1);
    eq("tail_l14", 9, 13, 0, 8);
    eq("tail_l14", 10, 11, 0, 2);
    eq("tail_l14", 10, 11, 2, 2);
    eq("tail_l14", 11, 12, 0, 2);
    eq("tail_l14", 11, 12, 2, 2);
    eq("tail_l14", 12, 1, 0, 2);
    eq("tail_l14", 12, 1, 2, 2);
    eq("tail_l14", 13, 7, 0, 8);
    eq("tail_l14", 25, 25, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { void * r = tail_l14(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l14 steps %lld\n", (long long)steps); }
    eq("tail_l14", 0, 0, 0, 8);
    eq("tail_l14", 1, 4, 0, 2);
    eq("tail_l14", 1, 4, 2, 2);
    eq("tail_l14", 2, 2, 0, 4);
    eq("tail_l14", 3, 6, 0, 2);
    eq("tail_l14", 3, 6, 2, 2);
    eq("tail_l14", 4, 10, 0, 2);
    eq("tail_l14", 4, 10, 2, 2);
    eq("tail_l14", 5, 5, 0, 4);
    eq("tail_l14", 6, 11, 0, 2);
    eq("tail_l14", 6, 11, 2, 2);
    eq("tail_l14", 7, 13, 0, 8);
    eq("tail_l14", 8, 8, 0, 1);
    eq("tail_l14", 9, 7, 0, 8);
    eq("tail_l14", 10, 12, 0, 2);
    eq("tail_l14", 10, 12, 2, 2);
    eq("tail_l14", 11, 1, 0, 2);
    eq("tail_l14", 11, 1, 2, 2);
    eq("tail_l14", 12, 3, 0, 2);
    eq("tail_l14", 12, 3, 2, 2);
    eq("tail_l14", 13, 9, 0, 8);
    eq("tail_l14", 25, 25, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { void * r = tail_l14(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l14 steps %lld\n", (long long)steps); }
    eq("tail_l14", 0, 0, 0, 8);
    eq("tail_l14", 1, 11, 0, 2);
    eq("tail_l14", 1, 11, 2, 2);
    eq("tail_l14", 2, 2, 0, 4);
    eq("tail_l14", 3, 12, 0, 2);
    eq("tail_l14", 3, 12, 2, 2);
    eq("tail_l14", 4, 1, 0, 2);
    eq("tail_l14", 4, 1, 2, 2);
    eq("tail_l14", 5, 5, 0, 4);
    eq("tail_l14", 6, 3, 0, 2);
    eq("tail_l14", 6, 3, 2, 2);
    eq("tail_l14", 7, 13, 0, 8);
    eq("tail_l14", 8, 8, 0, 1);
    eq("tail_l14", 9, 7, 0, 8);
    eq("tail_l14", 10, 4, 0, 2);
    eq("tail_l14", 10, 4, 2, 2);
    eq("tail_l14", 11, 6, 0, 2);
    eq("tail_l14", 11, 6, 2, 2);
    eq("tail_l14", 12, 10, 0, 2);
    eq("tail_l14", 12, 10, 2, 2);
    eq("tail_l14", 13, 9, 0, 8);
    eq("tail_l14", 25, 25, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { void * r = tail_o14(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o14 steps %lld\n", (long long)steps); }
    eq("tail_o14", 0, 0, 0, 8);
    eq("tail_o14", 1, 4, 0, 2);
    eq("tail_o14", 1, 4, 2, 2);
    eq("tail_o14", 2, 2, 0, 4);
    eq("tail_o14", 3, 6, 0, 2);
    eq("tail_o14", 3, 6, 2, 2);
    eq("tail_o14", 4, 10, 0, 2);
    eq("tail_o14", 4, 10, 2, 2);
    eq("tail_o14", 5, 5, 0, 4);
    eq("tail_o14", 6, 11, 0, 2);
    eq("tail_o14", 6, 11, 2, 2);
    eq("tail_o14", 7, 13, 0, 8);
    eq("tail_o14", 8, 8, 0, 1);
    eq("tail_o14", 9, 7, 0, 8);
    eq("tail_o14", 10, 12, 0, 2);
    eq("tail_o14", 10, 12, 2, 2);
    eq("tail_o14", 11, 1, 0, 2);
    eq("tail_o14", 11, 1, 2, 2);
    eq("tail_o14", 12, 3, 0, 2);
    eq("tail_o14", 12, 3, 2, 2);
    eq("tail_o14", 13, 9, 0, 8);
    eq("tail_o14", 25, 25, 0, 8);
  }
  { int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S11 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { S11 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S11 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { int32_t a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { void * a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { _Bool a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { void * a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { S11 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  { S11 a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
  { S11 a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
  { void * a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
  steps = -1; tail_l14(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l14\n"); }
  steps = -1; tail_o14(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o14 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
S11 tail_c15(int64_t n, S20 a0) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); S11 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S11 tail_f15(int64_t n, S20 a0, int64_t a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24);
S11 tail_l15(int64_t n, S20 a0);
S11 tail_o15(int64_t n, S20 a0);
static void t15(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(25, 0, 2, 0);
    put(25, 2, 2, 0);
    S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S11 r = tail_f15(7, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f15 steps %lld\n", (long long)steps); }
    eq("tail_f15", 0, 0, 0, 1);
    eq("tail_f15", 25, 25, 0, 2);
    eq("tail_f15", 25, 25, 2, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S11 r = tail_l15(0, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l15 steps %lld\n", (long long)steps); }
    eq("tail_l15", 0, 0, 0, 1);
    eq("tail_l15", 25, 25, 0, 2);
    eq("tail_l15", 25, 25, 2, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S11 r = tail_l15(1, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l15 steps %lld\n", (long long)steps); }
    eq("tail_l15", 0, 0, 0, 1);
    eq("tail_l15", 25, 25, 0, 2);
    eq("tail_l15", 25, 25, 2, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S11 r = tail_l15(2, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l15 steps %lld\n", (long long)steps); }
    eq("tail_l15", 0, 0, 0, 1);
    eq("tail_l15", 25, 25, 0, 2);
    eq("tail_l15", 25, 25, 2, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S11 r = tail_l15(5, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l15 steps %lld\n", (long long)steps); }
    eq("tail_l15", 0, 0, 0, 1);
    eq("tail_l15", 25, 25, 0, 2);
    eq("tail_l15", 25, 25, 2, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S11 r = tail_o15(5, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o15 steps %lld\n", (long long)steps); }
    eq("tail_o15", 0, 0, 0, 1);
    eq("tail_o15", 25, 25, 0, 2);
    eq("tail_o15", 25, 25, 2, 2);
  }
  { S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  steps = -1; tail_l15(1000000, a0); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l15\n"); }
  steps = -1; tail_o15(1000001, a0); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o15 %lld\n", (long long)steps); }
  }
}
v4f32 tail_c16(int64_t n, uint16_t a0, void * a1, double a2) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); v4f32 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
v4f32 f16(int64_t n, uint16_t a0, void * a1, double a2);
v4f32 tail_l16(int64_t n, uint16_t a0, void * a1, double a2);
v4f32 tail_o16(int64_t n, uint16_t a0, void * a1, double a2);
static void t16(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 2, 0);
    put(1, 0, 8, 0);
    put(2, 0, 8, 0);
    put(25, 0, 16, 0);
    uint16_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    double a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = f16(7, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL f16 steps %lld\n", (long long)steps); }
    eq("f16", 0, 0, 0, 2);
    eq("f16", 1, 1, 0, 8);
    eq("f16", 2, 2, 0, 8);
    eq("f16", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l16(0, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l16 steps %lld\n", (long long)steps); }
    eq("tail_l16", 0, 0, 0, 2);
    eq("tail_l16", 1, 1, 0, 8);
    eq("tail_l16", 2, 2, 0, 8);
    eq("tail_l16", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l16(1, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l16 steps %lld\n", (long long)steps); }
    eq("tail_l16", 0, 0, 0, 2);
    eq("tail_l16", 1, 1, 0, 8);
    eq("tail_l16", 2, 2, 0, 8);
    eq("tail_l16", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l16(2, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l16 steps %lld\n", (long long)steps); }
    eq("tail_l16", 0, 0, 0, 2);
    eq("tail_l16", 1, 1, 0, 8);
    eq("tail_l16", 2, 2, 0, 8);
    eq("tail_l16", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l16(5, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l16 steps %lld\n", (long long)steps); }
    eq("tail_l16", 0, 0, 0, 2);
    eq("tail_l16", 1, 1, 0, 8);
    eq("tail_l16", 2, 2, 0, 8);
    eq("tail_l16", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_o16(5, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o16 steps %lld\n", (long long)steps); }
    eq("tail_o16", 0, 0, 0, 2);
    eq("tail_o16", 1, 1, 0, 8);
    eq("tail_o16", 2, 2, 0, 8);
    eq("tail_o16", 25, 25, 0, 16);
  }
  { uint16_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { double a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  steps = -1; tail_l16(1000000, a0, a1, a2); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l16\n"); }
  steps = -1; tail_o16(1000001, a0, a1, a2); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o16 %lld\n", (long long)steps); }
  }
  }
  }
}
S10 tail_c17(int64_t n, S20 a0, S26 a1, void * a2, uint16_t a3, int8_t a4, void * a5, _Bool a6, float a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); S10 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S10 tail_f17(int64_t n, S20 a0, S26 a1, void * a2, uint16_t a3, int8_t a4, void * a5, _Bool a6, float a7);
S10 tail_l17(int64_t n, S20 a0, S26 a1, void * a2, uint16_t a3, int8_t a4, void * a5, _Bool a6, float a7);
S10 tail_o17(int64_t n, S20 a0, S26 a1, void * a2, uint16_t a3, int8_t a4, void * a5, _Bool a6, float a7);
static void t17(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 1, 1);
    put(1, 4, 4, 0);
    put(2, 0, 8, 0);
    put(3, 0, 2, 0);
    put(4, 0, 1, 0);
    put(5, 0, 8, 0);
    put(6, 0, 1, 1);
    put(7, 0, 4, 0);
    put(25, 0, 1, 0);
    put(25, 1, 1, 0);
    put(25, 2, 1, 1);
    put(25, 3, 4, 0);
    put(25, 7, 4, 0);
    put(25, 11, 4, 0);
    put(25, 15, 4, 0);
    put(25, 19, 16, 0);
    put(25, 35, 8, 0);
    put(25, 43, 8, 0);
    S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S26 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    void * a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    uint16_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    int8_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    void * a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    _Bool a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    float a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S10 r = tail_f17(7, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f17 steps %lld\n", (long long)steps); }
    eq("tail_f17", 0, 0, 0, 1);
    eq("tail_f17", 1, 1, 0, 1);
    eq("tail_f17", 1, 1, 4, 4);
    eq("tail_f17", 2, 2, 0, 8);
    eq("tail_f17", 3, 3, 0, 2);
    eq("tail_f17", 4, 4, 0, 1);
    eq("tail_f17", 5, 5, 0, 8);
    eq("tail_f17", 6, 6, 0, 1);
    eq("tail_f17", 7, 7, 0, 4);
    eq("tail_f17", 25, 25, 0, 1);
    eq("tail_f17", 25, 25, 1, 1);
    eq("tail_f17", 25, 25, 2, 1);
    eq("tail_f17", 25, 25, 3, 4);
    eq("tail_f17", 25, 25, 7, 4);
    eq("tail_f17", 25, 25, 11, 4);
    eq("tail_f17", 25, 25, 15, 4);
    eq("tail_f17", 25, 25, 19, 16);
    eq("tail_f17", 25, 25, 35, 8);
    eq("tail_f17", 25, 25, 43, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S10 r = tail_l17(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l17 steps %lld\n", (long long)steps); }
    eq("tail_l17", 0, 0, 0, 1);
    eq("tail_l17", 1, 1, 0, 1);
    eq("tail_l17", 1, 1, 4, 4);
    eq("tail_l17", 2, 2, 0, 8);
    eq("tail_l17", 3, 3, 0, 2);
    eq("tail_l17", 4, 4, 0, 1);
    eq("tail_l17", 5, 5, 0, 8);
    eq("tail_l17", 6, 6, 0, 1);
    eq("tail_l17", 7, 7, 0, 4);
    eq("tail_l17", 25, 25, 0, 1);
    eq("tail_l17", 25, 25, 1, 1);
    eq("tail_l17", 25, 25, 2, 1);
    eq("tail_l17", 25, 25, 3, 4);
    eq("tail_l17", 25, 25, 7, 4);
    eq("tail_l17", 25, 25, 11, 4);
    eq("tail_l17", 25, 25, 15, 4);
    eq("tail_l17", 25, 25, 19, 16);
    eq("tail_l17", 25, 25, 35, 8);
    eq("tail_l17", 25, 25, 43, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S10 r = tail_l17(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l17 steps %lld\n", (long long)steps); }
    eq("tail_l17", 0, 0, 0, 1);
    eq("tail_l17", 1, 1, 0, 1);
    eq("tail_l17", 1, 1, 4, 4);
    eq("tail_l17", 2, 5, 0, 8);
    eq("tail_l17", 3, 3, 0, 2);
    eq("tail_l17", 4, 4, 0, 1);
    eq("tail_l17", 5, 2, 0, 8);
    eq("tail_l17", 6, 6, 0, 1);
    eq("tail_l17", 7, 7, 0, 4);
    eq("tail_l17", 25, 25, 0, 1);
    eq("tail_l17", 25, 25, 1, 1);
    eq("tail_l17", 25, 25, 2, 1);
    eq("tail_l17", 25, 25, 3, 4);
    eq("tail_l17", 25, 25, 7, 4);
    eq("tail_l17", 25, 25, 11, 4);
    eq("tail_l17", 25, 25, 15, 4);
    eq("tail_l17", 25, 25, 19, 16);
    eq("tail_l17", 25, 25, 35, 8);
    eq("tail_l17", 25, 25, 43, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S10 r = tail_l17(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l17 steps %lld\n", (long long)steps); }
    eq("tail_l17", 0, 0, 0, 1);
    eq("tail_l17", 1, 1, 0, 1);
    eq("tail_l17", 1, 1, 4, 4);
    eq("tail_l17", 2, 2, 0, 8);
    eq("tail_l17", 3, 3, 0, 2);
    eq("tail_l17", 4, 4, 0, 1);
    eq("tail_l17", 5, 5, 0, 8);
    eq("tail_l17", 6, 6, 0, 1);
    eq("tail_l17", 7, 7, 0, 4);
    eq("tail_l17", 25, 25, 0, 1);
    eq("tail_l17", 25, 25, 1, 1);
    eq("tail_l17", 25, 25, 2, 1);
    eq("tail_l17", 25, 25, 3, 4);
    eq("tail_l17", 25, 25, 7, 4);
    eq("tail_l17", 25, 25, 11, 4);
    eq("tail_l17", 25, 25, 15, 4);
    eq("tail_l17", 25, 25, 19, 16);
    eq("tail_l17", 25, 25, 35, 8);
    eq("tail_l17", 25, 25, 43, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S10 r = tail_l17(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l17 steps %lld\n", (long long)steps); }
    eq("tail_l17", 0, 0, 0, 1);
    eq("tail_l17", 1, 1, 0, 1);
    eq("tail_l17", 1, 1, 4, 4);
    eq("tail_l17", 2, 5, 0, 8);
    eq("tail_l17", 3, 3, 0, 2);
    eq("tail_l17", 4, 4, 0, 1);
    eq("tail_l17", 5, 2, 0, 8);
    eq("tail_l17", 6, 6, 0, 1);
    eq("tail_l17", 7, 7, 0, 4);
    eq("tail_l17", 25, 25, 0, 1);
    eq("tail_l17", 25, 25, 1, 1);
    eq("tail_l17", 25, 25, 2, 1);
    eq("tail_l17", 25, 25, 3, 4);
    eq("tail_l17", 25, 25, 7, 4);
    eq("tail_l17", 25, 25, 11, 4);
    eq("tail_l17", 25, 25, 15, 4);
    eq("tail_l17", 25, 25, 19, 16);
    eq("tail_l17", 25, 25, 35, 8);
    eq("tail_l17", 25, 25, 43, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S10 r = tail_o17(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o17 steps %lld\n", (long long)steps); }
    eq("tail_o17", 0, 0, 0, 1);
    eq("tail_o17", 1, 1, 0, 1);
    eq("tail_o17", 1, 1, 4, 4);
    eq("tail_o17", 2, 2, 0, 8);
    eq("tail_o17", 3, 3, 0, 2);
    eq("tail_o17", 4, 4, 0, 1);
    eq("tail_o17", 5, 5, 0, 8);
    eq("tail_o17", 6, 6, 0, 1);
    eq("tail_o17", 7, 7, 0, 4);
    eq("tail_o17", 25, 25, 0, 1);
    eq("tail_o17", 25, 25, 1, 1);
    eq("tail_o17", 25, 25, 2, 1);
    eq("tail_o17", 25, 25, 3, 4);
    eq("tail_o17", 25, 25, 7, 4);
    eq("tail_o17", 25, 25, 11, 4);
    eq("tail_o17", 25, 25, 15, 4);
    eq("tail_o17", 25, 25, 19, 16);
    eq("tail_o17", 25, 25, 35, 8);
    eq("tail_o17", 25, 25, 43, 8);
  }
  { S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S26 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { void * a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { uint16_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { int8_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { void * a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { _Bool a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { float a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l17(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l17\n"); }
  steps = -1; tail_o17(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o17 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
v4f32 tail_c18(int64_t n, int32_t a0, int32_t a1, _Bool a2) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); v4f32 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
v4f32 tail_f18(int64_t n, int32_t a0, int32_t a1, _Bool a2);
v4f32 tail_l18(int64_t n, int32_t a0, int32_t a1, _Bool a2);
v4f32 tail_o18(int64_t n, int32_t a0, int32_t a1, _Bool a2);
static void t18(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 4, 0);
    put(1, 0, 4, 0);
    put(2, 0, 1, 1);
    put(25, 0, 16, 0);
    int32_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    int32_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    _Bool a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_f18(7, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f18 steps %lld\n", (long long)steps); }
    eq("tail_f18", 0, 0, 0, 4);
    eq("tail_f18", 1, 1, 0, 4);
    eq("tail_f18", 2, 2, 0, 1);
    eq("tail_f18", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l18(0, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l18 steps %lld\n", (long long)steps); }
    eq("tail_l18", 0, 0, 0, 4);
    eq("tail_l18", 1, 1, 0, 4);
    eq("tail_l18", 2, 2, 0, 1);
    eq("tail_l18", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l18(1, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l18 steps %lld\n", (long long)steps); }
    eq("tail_l18", 0, 1, 0, 4);
    eq("tail_l18", 1, 0, 0, 4);
    eq("tail_l18", 2, 2, 0, 1);
    eq("tail_l18", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l18(2, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l18 steps %lld\n", (long long)steps); }
    eq("tail_l18", 0, 0, 0, 4);
    eq("tail_l18", 1, 1, 0, 4);
    eq("tail_l18", 2, 2, 0, 1);
    eq("tail_l18", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l18(5, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l18 steps %lld\n", (long long)steps); }
    eq("tail_l18", 0, 1, 0, 4);
    eq("tail_l18", 1, 0, 0, 4);
    eq("tail_l18", 2, 2, 0, 1);
    eq("tail_l18", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_o18(5, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o18 steps %lld\n", (long long)steps); }
    eq("tail_o18", 0, 0, 0, 4);
    eq("tail_o18", 1, 1, 0, 4);
    eq("tail_o18", 2, 2, 0, 1);
    eq("tail_o18", 25, 25, 0, 16);
  }
  { int32_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { int32_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { _Bool a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  steps = -1; tail_l18(1000000, a0, a1, a2); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l18\n"); }
  steps = -1; tail_o18(1000001, a0, a1, a2); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o18 %lld\n", (long long)steps); }
  }
  }
  }
}
S0 tail_c19(int64_t n, S11 a0, int8_t a1, int64_t a2, S26 a3, S26 a4, S11 a5, S11 a6, int64_t a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); S0 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S0 tail_f19(int64_t n, S11 a0, int64_t a1, S11 a2, S11 a3, int64_t a4, int8_t a5, S26 a6, S26 a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31);
S0 tail_l19(int64_t n, S11 a0, int8_t a1, int64_t a2, S26 a3, S26 a4, S11 a5, S11 a6, int64_t a7);
S0 tail_o19(int64_t n, S11 a0, int8_t a1, int64_t a2, S26 a3, S26 a4, S11 a5, S11 a6, int64_t a7);
static void t19(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 2, 0);
    put(0, 2, 2, 0);
    put(1, 0, 1, 0);
    put(2, 0, 8, 0);
    put(3, 0, 1, 1);
    put(3, 4, 4, 0);
    put(4, 0, 1, 1);
    put(4, 4, 4, 0);
    put(5, 0, 2, 0);
    put(5, 2, 2, 0);
    put(6, 0, 2, 0);
    put(6, 2, 2, 0);
    put(7, 0, 8, 0);
    put(25, 0, 4, 0);
    put(25, 4, 4, 0);
    put(25, 8, 4, 0);
    put(25, 12, 4, 0);
    put(25, 16, 4, 0);
    put(25, 20, 4, 0);
    put(25, 24, 4, 0);
    put(25, 28, 4, 0);
    put(25, 32, 4, 0);
    put(25, 36, 4, 0);
    S11 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    int8_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    int64_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    S26 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S26 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    S11 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    int64_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S0 r = tail_f19(7, a5, a7, a6, a0, a2, a1, a4, a3, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f19 steps %lld\n", (long long)steps); }
    eq("tail_f19", 0, 0, 0, 2);
    eq("tail_f19", 0, 0, 2, 2);
    eq("tail_f19", 1, 1, 0, 1);
    eq("tail_f19", 2, 2, 0, 8);
    eq("tail_f19", 3, 3, 0, 1);
    eq("tail_f19", 3, 3, 4, 4);
    eq("tail_f19", 4, 4, 0, 1);
    eq("tail_f19", 4, 4, 4, 4);
    eq("tail_f19", 5, 5, 0, 2);
    eq("tail_f19", 5, 5, 2, 2);
    eq("tail_f19", 6, 6, 0, 2);
    eq("tail_f19", 6, 6, 2, 2);
    eq("tail_f19", 7, 7, 0, 8);
    eq("tail_f19", 25, 25, 0, 4);
    eq("tail_f19", 25, 25, 4, 4);
    eq("tail_f19", 25, 25, 8, 4);
    eq("tail_f19", 25, 25, 12, 4);
    eq("tail_f19", 25, 25, 16, 4);
    eq("tail_f19", 25, 25, 20, 4);
    eq("tail_f19", 25, 25, 24, 4);
    eq("tail_f19", 25, 25, 28, 4);
    eq("tail_f19", 25, 25, 32, 4);
    eq("tail_f19", 25, 25, 36, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S0 r = tail_l19(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l19 steps %lld\n", (long long)steps); }
    eq("tail_l19", 0, 0, 0, 2);
    eq("tail_l19", 0, 0, 2, 2);
    eq("tail_l19", 1, 1, 0, 1);
    eq("tail_l19", 2, 2, 0, 8);
    eq("tail_l19", 3, 3, 0, 1);
    eq("tail_l19", 3, 3, 4, 4);
    eq("tail_l19", 4, 4, 0, 1);
    eq("tail_l19", 4, 4, 4, 4);
    eq("tail_l19", 5, 5, 0, 2);
    eq("tail_l19", 5, 5, 2, 2);
    eq("tail_l19", 6, 6, 0, 2);
    eq("tail_l19", 6, 6, 2, 2);
    eq("tail_l19", 7, 7, 0, 8);
    eq("tail_l19", 25, 25, 0, 4);
    eq("tail_l19", 25, 25, 4, 4);
    eq("tail_l19", 25, 25, 8, 4);
    eq("tail_l19", 25, 25, 12, 4);
    eq("tail_l19", 25, 25, 16, 4);
    eq("tail_l19", 25, 25, 20, 4);
    eq("tail_l19", 25, 25, 24, 4);
    eq("tail_l19", 25, 25, 28, 4);
    eq("tail_l19", 25, 25, 32, 4);
    eq("tail_l19", 25, 25, 36, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S0 r = tail_l19(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l19 steps %lld\n", (long long)steps); }
    eq("tail_l19", 0, 5, 0, 2);
    eq("tail_l19", 0, 5, 2, 2);
    eq("tail_l19", 1, 1, 0, 1);
    eq("tail_l19", 2, 7, 0, 8);
    eq("tail_l19", 3, 4, 0, 1);
    eq("tail_l19", 3, 4, 4, 4);
    eq("tail_l19", 4, 3, 0, 1);
    eq("tail_l19", 4, 3, 4, 4);
    eq("tail_l19", 5, 6, 0, 2);
    eq("tail_l19", 5, 6, 2, 2);
    eq("tail_l19", 6, 0, 0, 2);
    eq("tail_l19", 6, 0, 2, 2);
    eq("tail_l19", 7, 2, 0, 8);
    eq("tail_l19", 25, 25, 0, 4);
    eq("tail_l19", 25, 25, 4, 4);
    eq("tail_l19", 25, 25, 8, 4);
    eq("tail_l19", 25, 25, 12, 4);
    eq("tail_l19", 25, 25, 16, 4);
    eq("tail_l19", 25, 25, 20, 4);
    eq("tail_l19", 25, 25, 24, 4);
    eq("tail_l19", 25, 25, 28, 4);
    eq("tail_l19", 25, 25, 32, 4);
    eq("tail_l19", 25, 25, 36, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S0 r = tail_l19(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l19 steps %lld\n", (long long)steps); }
    eq("tail_l19", 0, 6, 0, 2);
    eq("tail_l19", 0, 6, 2, 2);
    eq("tail_l19", 1, 1, 0, 1);
    eq("tail_l19", 2, 2, 0, 8);
    eq("tail_l19", 3, 3, 0, 1);
    eq("tail_l19", 3, 3, 4, 4);
    eq("tail_l19", 4, 4, 0, 1);
    eq("tail_l19", 4, 4, 4, 4);
    eq("tail_l19", 5, 0, 0, 2);
    eq("tail_l19", 5, 0, 2, 2);
    eq("tail_l19", 6, 5, 0, 2);
    eq("tail_l19", 6, 5, 2, 2);
    eq("tail_l19", 7, 7, 0, 8);
    eq("tail_l19", 25, 25, 0, 4);
    eq("tail_l19", 25, 25, 4, 4);
    eq("tail_l19", 25, 25, 8, 4);
    eq("tail_l19", 25, 25, 12, 4);
    eq("tail_l19", 25, 25, 16, 4);
    eq("tail_l19", 25, 25, 20, 4);
    eq("tail_l19", 25, 25, 24, 4);
    eq("tail_l19", 25, 25, 28, 4);
    eq("tail_l19", 25, 25, 32, 4);
    eq("tail_l19", 25, 25, 36, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S0 r = tail_l19(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l19 steps %lld\n", (long long)steps); }
    eq("tail_l19", 0, 6, 0, 2);
    eq("tail_l19", 0, 6, 2, 2);
    eq("tail_l19", 1, 1, 0, 1);
    eq("tail_l19", 2, 7, 0, 8);
    eq("tail_l19", 3, 4, 0, 1);
    eq("tail_l19", 3, 4, 4, 4);
    eq("tail_l19", 4, 3, 0, 1);
    eq("tail_l19", 4, 3, 4, 4);
    eq("tail_l19", 5, 0, 0, 2);
    eq("tail_l19", 5, 0, 2, 2);
    eq("tail_l19", 6, 5, 0, 2);
    eq("tail_l19", 6, 5, 2, 2);
    eq("tail_l19", 7, 2, 0, 8);
    eq("tail_l19", 25, 25, 0, 4);
    eq("tail_l19", 25, 25, 4, 4);
    eq("tail_l19", 25, 25, 8, 4);
    eq("tail_l19", 25, 25, 12, 4);
    eq("tail_l19", 25, 25, 16, 4);
    eq("tail_l19", 25, 25, 20, 4);
    eq("tail_l19", 25, 25, 24, 4);
    eq("tail_l19", 25, 25, 28, 4);
    eq("tail_l19", 25, 25, 32, 4);
    eq("tail_l19", 25, 25, 36, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S0 r = tail_o19(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o19 steps %lld\n", (long long)steps); }
    eq("tail_o19", 0, 6, 0, 2);
    eq("tail_o19", 0, 6, 2, 2);
    eq("tail_o19", 1, 1, 0, 1);
    eq("tail_o19", 2, 2, 0, 8);
    eq("tail_o19", 3, 3, 0, 1);
    eq("tail_o19", 3, 3, 4, 4);
    eq("tail_o19", 4, 4, 0, 1);
    eq("tail_o19", 4, 4, 4, 4);
    eq("tail_o19", 5, 0, 0, 2);
    eq("tail_o19", 5, 0, 2, 2);
    eq("tail_o19", 6, 5, 0, 2);
    eq("tail_o19", 6, 5, 2, 2);
    eq("tail_o19", 7, 7, 0, 8);
    eq("tail_o19", 25, 25, 0, 4);
    eq("tail_o19", 25, 25, 4, 4);
    eq("tail_o19", 25, 25, 8, 4);
    eq("tail_o19", 25, 25, 12, 4);
    eq("tail_o19", 25, 25, 16, 4);
    eq("tail_o19", 25, 25, 20, 4);
    eq("tail_o19", 25, 25, 24, 4);
    eq("tail_o19", 25, 25, 28, 4);
    eq("tail_o19", 25, 25, 32, 4);
    eq("tail_o19", 25, 25, 36, 4);
  }
  { S11 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { int8_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { int64_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { S26 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S26 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { S11 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { int64_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l19(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l19\n"); }
  steps = -1; tail_o19(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o19 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
v16i8 tail_c20(int64_t n, S26 a0, S20 a1, double a2, S26 a3, uint16_t a4) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); v16i8 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
v16i8 tail_f20(int64_t n, S26 a0, S20 a1, double a2, S26 a3, uint16_t a4);
v16i8 tail_l20(int64_t n, S26 a0, S20 a1, double a2, S26 a3, uint16_t a4);
v16i8 tail_o20(int64_t n, S26 a0, S20 a1, double a2, S26 a3, uint16_t a4);
static void t20(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 1);
    put(0, 4, 4, 0);
    put(1, 0, 1, 0);
    put(2, 0, 8, 0);
    put(3, 0, 1, 1);
    put(3, 4, 4, 0);
    put(4, 0, 2, 0);
    put(25, 0, 16, 0);
    S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    double a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    S26 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_f20(7, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f20 steps %lld\n", (long long)steps); }
    eq("tail_f20", 0, 0, 0, 1);
    eq("tail_f20", 0, 0, 4, 4);
    eq("tail_f20", 1, 1, 0, 1);
    eq("tail_f20", 2, 2, 0, 8);
    eq("tail_f20", 3, 3, 0, 1);
    eq("tail_f20", 3, 3, 4, 4);
    eq("tail_f20", 4, 4, 0, 2);
    eq("tail_f20", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l20(0, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l20 steps %lld\n", (long long)steps); }
    eq("tail_l20", 0, 0, 0, 1);
    eq("tail_l20", 0, 0, 4, 4);
    eq("tail_l20", 1, 1, 0, 1);
    eq("tail_l20", 2, 2, 0, 8);
    eq("tail_l20", 3, 3, 0, 1);
    eq("tail_l20", 3, 3, 4, 4);
    eq("tail_l20", 4, 4, 0, 2);
    eq("tail_l20", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l20(1, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l20 steps %lld\n", (long long)steps); }
    eq("tail_l20", 0, 3, 0, 1);
    eq("tail_l20", 0, 3, 4, 4);
    eq("tail_l20", 1, 1, 0, 1);
    eq("tail_l20", 2, 2, 0, 8);
    eq("tail_l20", 3, 0, 0, 1);
    eq("tail_l20", 3, 0, 4, 4);
    eq("tail_l20", 4, 4, 0, 2);
    eq("tail_l20", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l20(2, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l20 steps %lld\n", (long long)steps); }
    eq("tail_l20", 0, 0, 0, 1);
    eq("tail_l20", 0, 0, 4, 4);
    eq("tail_l20", 1, 1, 0, 1);
    eq("tail_l20", 2, 2, 0, 8);
    eq("tail_l20", 3, 3, 0, 1);
    eq("tail_l20", 3, 3, 4, 4);
    eq("tail_l20", 4, 4, 0, 2);
    eq("tail_l20", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l20(5, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l20 steps %lld\n", (long long)steps); }
    eq("tail_l20", 0, 3, 0, 1);
    eq("tail_l20", 0, 3, 4, 4);
    eq("tail_l20", 1, 1, 0, 1);
    eq("tail_l20", 2, 2, 0, 8);
    eq("tail_l20", 3, 0, 0, 1);
    eq("tail_l20", 3, 0, 4, 4);
    eq("tail_l20", 4, 4, 0, 2);
    eq("tail_l20", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_o20(5, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o20 steps %lld\n", (long long)steps); }
    eq("tail_o20", 0, 0, 0, 1);
    eq("tail_o20", 0, 0, 4, 4);
    eq("tail_o20", 1, 1, 0, 1);
    eq("tail_o20", 2, 2, 0, 8);
    eq("tail_o20", 3, 3, 0, 1);
    eq("tail_o20", 3, 3, 4, 4);
    eq("tail_o20", 4, 4, 0, 2);
    eq("tail_o20", 25, 25, 0, 16);
  }
  { S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { double a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { S26 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  steps = -1; tail_l20(1000000, a0, a1, a2, a3, a4); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l20\n"); }
  steps = -1; tail_o20(1000001, a0, a1, a2, a3, a4); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o20 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
}
S24 tail_c21(int64_t n, _Bool a0, void * a1, S26 a2, S26 a3, S20 a4, double a5, float a6, uint16_t a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); S24 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S24 tail_f21(int64_t n, void * a0, S20 a1, double a2, _Bool a3, S26 a4, float a5, S26 a6, uint16_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31);
S24 tail_l21(int64_t n, _Bool a0, void * a1, S26 a2, S26 a3, S20 a4, double a5, float a6, uint16_t a7);
S24 tail_o21(int64_t n, _Bool a0, void * a1, S26 a2, S26 a3, S20 a4, double a5, float a6, uint16_t a7);
static void t21(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 1);
    put(1, 0, 8, 0);
    put(2, 0, 1, 1);
    put(2, 4, 4, 0);
    put(3, 0, 1, 1);
    put(3, 4, 4, 0);
    put(4, 0, 1, 0);
    put(5, 0, 8, 0);
    put(6, 0, 4, 0);
    put(7, 0, 2, 0);
    put(25, 0, 16, 0);
    put(25, 16, 16, 0);
    put(25, 32, 2, 0);
    put(25, 40, 8, 0);
    _Bool a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S26 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    S26 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    float a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S24 r = tail_f21(7, a1, a4, a5, a0, a2, a6, a3, a7, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f21 steps %lld\n", (long long)steps); }
    eq("tail_f21", 0, 0, 0, 1);
    eq("tail_f21", 1, 1, 0, 8);
    eq("tail_f21", 2, 2, 0, 1);
    eq("tail_f21", 2, 2, 4, 4);
    eq("tail_f21", 3, 3, 0, 1);
    eq("tail_f21", 3, 3, 4, 4);
    eq("tail_f21", 4, 4, 0, 1);
    eq("tail_f21", 5, 5, 0, 8);
    eq("tail_f21", 6, 6, 0, 4);
    eq("tail_f21", 7, 7, 0, 2);
    eq("tail_f21", 25, 25, 0, 16);
    eq("tail_f21", 25, 25, 16, 16);
    eq("tail_f21", 25, 25, 32, 2);
    eq("tail_f21", 25, 25, 40, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S24 r = tail_l21(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l21 steps %lld\n", (long long)steps); }
    eq("tail_l21", 0, 0, 0, 1);
    eq("tail_l21", 1, 1, 0, 8);
    eq("tail_l21", 2, 2, 0, 1);
    eq("tail_l21", 2, 2, 4, 4);
    eq("tail_l21", 3, 3, 0, 1);
    eq("tail_l21", 3, 3, 4, 4);
    eq("tail_l21", 4, 4, 0, 1);
    eq("tail_l21", 5, 5, 0, 8);
    eq("tail_l21", 6, 6, 0, 4);
    eq("tail_l21", 7, 7, 0, 2);
    eq("tail_l21", 25, 25, 0, 16);
    eq("tail_l21", 25, 25, 16, 16);
    eq("tail_l21", 25, 25, 32, 2);
    eq("tail_l21", 25, 25, 40, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S24 r = tail_l21(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l21 steps %lld\n", (long long)steps); }
    eq("tail_l21", 0, 0, 0, 1);
    eq("tail_l21", 1, 1, 0, 8);
    eq("tail_l21", 2, 3, 0, 1);
    eq("tail_l21", 2, 3, 4, 4);
    eq("tail_l21", 3, 2, 0, 1);
    eq("tail_l21", 3, 2, 4, 4);
    eq("tail_l21", 4, 4, 0, 1);
    eq("tail_l21", 5, 5, 0, 8);
    eq("tail_l21", 6, 6, 0, 4);
    eq("tail_l21", 7, 7, 0, 2);
    eq("tail_l21", 25, 25, 0, 16);
    eq("tail_l21", 25, 25, 16, 16);
    eq("tail_l21", 25, 25, 32, 2);
    eq("tail_l21", 25, 25, 40, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S24 r = tail_l21(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l21 steps %lld\n", (long long)steps); }
    eq("tail_l21", 0, 0, 0, 1);
    eq("tail_l21", 1, 1, 0, 8);
    eq("tail_l21", 2, 2, 0, 1);
    eq("tail_l21", 2, 2, 4, 4);
    eq("tail_l21", 3, 3, 0, 1);
    eq("tail_l21", 3, 3, 4, 4);
    eq("tail_l21", 4, 4, 0, 1);
    eq("tail_l21", 5, 5, 0, 8);
    eq("tail_l21", 6, 6, 0, 4);
    eq("tail_l21", 7, 7, 0, 2);
    eq("tail_l21", 25, 25, 0, 16);
    eq("tail_l21", 25, 25, 16, 16);
    eq("tail_l21", 25, 25, 32, 2);
    eq("tail_l21", 25, 25, 40, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S24 r = tail_l21(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l21 steps %lld\n", (long long)steps); }
    eq("tail_l21", 0, 0, 0, 1);
    eq("tail_l21", 1, 1, 0, 8);
    eq("tail_l21", 2, 3, 0, 1);
    eq("tail_l21", 2, 3, 4, 4);
    eq("tail_l21", 3, 2, 0, 1);
    eq("tail_l21", 3, 2, 4, 4);
    eq("tail_l21", 4, 4, 0, 1);
    eq("tail_l21", 5, 5, 0, 8);
    eq("tail_l21", 6, 6, 0, 4);
    eq("tail_l21", 7, 7, 0, 2);
    eq("tail_l21", 25, 25, 0, 16);
    eq("tail_l21", 25, 25, 16, 16);
    eq("tail_l21", 25, 25, 32, 2);
    eq("tail_l21", 25, 25, 40, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S24 r = tail_o21(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o21 steps %lld\n", (long long)steps); }
    eq("tail_o21", 0, 0, 0, 1);
    eq("tail_o21", 1, 1, 0, 8);
    eq("tail_o21", 2, 2, 0, 1);
    eq("tail_o21", 2, 2, 4, 4);
    eq("tail_o21", 3, 3, 0, 1);
    eq("tail_o21", 3, 3, 4, 4);
    eq("tail_o21", 4, 4, 0, 1);
    eq("tail_o21", 5, 5, 0, 8);
    eq("tail_o21", 6, 6, 0, 4);
    eq("tail_o21", 7, 7, 0, 2);
    eq("tail_o21", 25, 25, 0, 16);
    eq("tail_o21", 25, 25, 16, 16);
    eq("tail_o21", 25, 25, 32, 2);
    eq("tail_o21", 25, 25, 40, 8);
  }
  { _Bool a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S26 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { S26 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { float a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l21(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l21\n"); }
  steps = -1; tail_o21(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o21 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
void tail_c22(int64_t n, int64_t a0, S20 a1) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); }
void tail_f22(int64_t n, S20 a0, int64_t a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25);
void tail_l22(int64_t n, int64_t a0, S20 a1);
void tail_o22(int64_t n, int64_t a0, S20 a1);
static void t22(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(1, 0, 1, 0);
    int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_f22(7, a1, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k);
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f22 steps %lld\n", (long long)steps); }
    eq("tail_f22", 0, 0, 0, 8);
    eq("tail_f22", 1, 1, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l22(0, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l22 steps %lld\n", (long long)steps); }
    eq("tail_l22", 0, 0, 0, 8);
    eq("tail_l22", 1, 1, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l22(1, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l22 steps %lld\n", (long long)steps); }
    eq("tail_l22", 0, 0, 0, 8);
    eq("tail_l22", 1, 1, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l22(2, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l22 steps %lld\n", (long long)steps); }
    eq("tail_l22", 0, 0, 0, 8);
    eq("tail_l22", 1, 1, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l22(5, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l22 steps %lld\n", (long long)steps); }
    eq("tail_l22", 0, 0, 0, 8);
    eq("tail_l22", 1, 1, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_o22(5, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o22 steps %lld\n", (long long)steps); }
    eq("tail_o22", 0, 0, 0, 8);
    eq("tail_o22", 1, 1, 0, 1);
  }
  { int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  steps = -1; tail_l22(1000000, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l22\n"); }
  steps = -1; tail_o22(1000001, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o22 %lld\n", (long long)steps); }
  }
  }
}
_Bool tail_c23(int64_t n, S20 a0, int32_t a1, int32_t a2, S11 a3, int64_t a4, _Bool a5, double a6, S11 a7, void * a8, _Bool a9, uint16_t a10) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); _Bool r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
_Bool tail_f23(int64_t n, S20 a0, int32_t a1, int32_t a2, S11 a3, int64_t a4, _Bool a5, double a6, S11 a7, void * a8, _Bool a9, uint16_t a10);
_Bool tail_l23(int64_t n, S20 a0, int32_t a1, int32_t a2, S11 a3, int64_t a4, _Bool a5, double a6, S11 a7, void * a8, _Bool a9, uint16_t a10);
_Bool tail_o23(int64_t n, S20 a0, int32_t a1, int32_t a2, S11 a3, int64_t a4, _Bool a5, double a6, S11 a7, void * a8, _Bool a9, uint16_t a10);
static void t23(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 4, 0);
    put(2, 0, 4, 0);
    put(3, 0, 2, 0);
    put(3, 2, 2, 0);
    put(4, 0, 8, 0);
    put(5, 0, 1, 1);
    put(6, 0, 8, 0);
    put(7, 0, 2, 0);
    put(7, 2, 2, 0);
    put(8, 0, 8, 0);
    put(9, 0, 1, 1);
    put(10, 0, 2, 0);
    put(25, 0, 1, 1);
    S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    int32_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    S11 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    int64_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    double a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    S11 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    void * a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    _Bool a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    uint16_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_f23(7, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f23 steps %lld\n", (long long)steps); }
    eq("tail_f23", 0, 0, 0, 1);
    eq("tail_f23", 1, 1, 0, 4);
    eq("tail_f23", 2, 2, 0, 4);
    eq("tail_f23", 3, 3, 0, 2);
    eq("tail_f23", 3, 3, 2, 2);
    eq("tail_f23", 4, 4, 0, 8);
    eq("tail_f23", 5, 5, 0, 1);
    eq("tail_f23", 6, 6, 0, 8);
    eq("tail_f23", 7, 7, 0, 2);
    eq("tail_f23", 7, 7, 2, 2);
    eq("tail_f23", 8, 8, 0, 8);
    eq("tail_f23", 9, 9, 0, 1);
    eq("tail_f23", 10, 10, 0, 2);
    eq("tail_f23", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l23(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l23 steps %lld\n", (long long)steps); }
    eq("tail_l23", 0, 0, 0, 1);
    eq("tail_l23", 1, 1, 0, 4);
    eq("tail_l23", 2, 2, 0, 4);
    eq("tail_l23", 3, 3, 0, 2);
    eq("tail_l23", 3, 3, 2, 2);
    eq("tail_l23", 4, 4, 0, 8);
    eq("tail_l23", 5, 5, 0, 1);
    eq("tail_l23", 6, 6, 0, 8);
    eq("tail_l23", 7, 7, 0, 2);
    eq("tail_l23", 7, 7, 2, 2);
    eq("tail_l23", 8, 8, 0, 8);
    eq("tail_l23", 9, 9, 0, 1);
    eq("tail_l23", 10, 10, 0, 2);
    eq("tail_l23", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l23(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l23 steps %lld\n", (long long)steps); }
    eq("tail_l23", 0, 0, 0, 1);
    eq("tail_l23", 1, 1, 0, 4);
    eq("tail_l23", 2, 2, 0, 4);
    eq("tail_l23", 3, 7, 0, 2);
    eq("tail_l23", 3, 7, 2, 2);
    eq("tail_l23", 4, 4, 0, 8);
    eq("tail_l23", 5, 9, 0, 1);
    eq("tail_l23", 6, 6, 0, 8);
    eq("tail_l23", 7, 3, 0, 2);
    eq("tail_l23", 7, 3, 2, 2);
    eq("tail_l23", 8, 8, 0, 8);
    eq("tail_l23", 9, 5, 0, 1);
    eq("tail_l23", 10, 10, 0, 2);
    eq("tail_l23", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l23(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l23 steps %lld\n", (long long)steps); }
    eq("tail_l23", 0, 0, 0, 1);
    eq("tail_l23", 1, 1, 0, 4);
    eq("tail_l23", 2, 2, 0, 4);
    eq("tail_l23", 3, 3, 0, 2);
    eq("tail_l23", 3, 3, 2, 2);
    eq("tail_l23", 4, 4, 0, 8);
    eq("tail_l23", 5, 5, 0, 1);
    eq("tail_l23", 6, 6, 0, 8);
    eq("tail_l23", 7, 7, 0, 2);
    eq("tail_l23", 7, 7, 2, 2);
    eq("tail_l23", 8, 8, 0, 8);
    eq("tail_l23", 9, 9, 0, 1);
    eq("tail_l23", 10, 10, 0, 2);
    eq("tail_l23", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l23(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l23 steps %lld\n", (long long)steps); }
    eq("tail_l23", 0, 0, 0, 1);
    eq("tail_l23", 1, 1, 0, 4);
    eq("tail_l23", 2, 2, 0, 4);
    eq("tail_l23", 3, 7, 0, 2);
    eq("tail_l23", 3, 7, 2, 2);
    eq("tail_l23", 4, 4, 0, 8);
    eq("tail_l23", 5, 9, 0, 1);
    eq("tail_l23", 6, 6, 0, 8);
    eq("tail_l23", 7, 3, 0, 2);
    eq("tail_l23", 7, 3, 2, 2);
    eq("tail_l23", 8, 8, 0, 8);
    eq("tail_l23", 9, 5, 0, 1);
    eq("tail_l23", 10, 10, 0, 2);
    eq("tail_l23", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_o23(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o23 steps %lld\n", (long long)steps); }
    eq("tail_o23", 0, 0, 0, 1);
    eq("tail_o23", 1, 1, 0, 4);
    eq("tail_o23", 2, 2, 0, 4);
    eq("tail_o23", 3, 3, 0, 2);
    eq("tail_o23", 3, 3, 2, 2);
    eq("tail_o23", 4, 4, 0, 8);
    eq("tail_o23", 5, 5, 0, 1);
    eq("tail_o23", 6, 6, 0, 8);
    eq("tail_o23", 7, 7, 0, 2);
    eq("tail_o23", 7, 7, 2, 2);
    eq("tail_o23", 8, 8, 0, 8);
    eq("tail_o23", 9, 9, 0, 1);
    eq("tail_o23", 10, 10, 0, 2);
    eq("tail_o23", 25, 25, 0, 1);
  }
  { S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { int32_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { S11 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { int64_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { double a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { S11 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { void * a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { _Bool a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { uint16_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  steps = -1; tail_l23(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l23\n"); }
  steps = -1; tail_o23(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o23 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
void tail_c24(int64_t n, S11 a0, void * a1) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); }
void tail_f24(int64_t n, void * a0, S11 a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25);
void tail_l24(int64_t n, S11 a0, void * a1);
void tail_o24(int64_t n, S11 a0, void * a1);
static void t24(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 2, 0);
    put(0, 2, 2, 0);
    put(1, 0, 8, 0);
    S11 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_f24(7, a1, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k);
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f24 steps %lld\n", (long long)steps); }
    eq("tail_f24", 0, 0, 0, 2);
    eq("tail_f24", 0, 0, 2, 2);
    eq("tail_f24", 1, 1, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l24(0, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l24 steps %lld\n", (long long)steps); }
    eq("tail_l24", 0, 0, 0, 2);
    eq("tail_l24", 0, 0, 2, 2);
    eq("tail_l24", 1, 1, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l24(1, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l24 steps %lld\n", (long long)steps); }
    eq("tail_l24", 0, 0, 0, 2);
    eq("tail_l24", 0, 0, 2, 2);
    eq("tail_l24", 1, 1, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l24(2, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l24 steps %lld\n", (long long)steps); }
    eq("tail_l24", 0, 0, 0, 2);
    eq("tail_l24", 0, 0, 2, 2);
    eq("tail_l24", 1, 1, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l24(5, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l24 steps %lld\n", (long long)steps); }
    eq("tail_l24", 0, 0, 0, 2);
    eq("tail_l24", 0, 0, 2, 2);
    eq("tail_l24", 1, 1, 0, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_o24(5, a0, a1);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o24 steps %lld\n", (long long)steps); }
    eq("tail_o24", 0, 0, 0, 2);
    eq("tail_o24", 0, 0, 2, 2);
    eq("tail_o24", 1, 1, 0, 8);
  }
  { S11 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  steps = -1; tail_l24(1000000, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l24\n"); }
  steps = -1; tail_o24(1000001, a0, a1); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o24 %lld\n", (long long)steps); }
  }
  }
}
int8_t tail_c25(int64_t n, int64_t a0) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); int8_t r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
int8_t tail_f25(int64_t n, int64_t a0, int64_t a1, int64_t a2, int64_t a3, int64_t a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24);
int8_t tail_l25(int64_t n, int64_t a0);
int8_t tail_o25(int64_t n, int64_t a0);
static void t25(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(25, 0, 1, 0);
    int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_f25(7, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f25 steps %lld\n", (long long)steps); }
    eq("tail_f25", 0, 0, 0, 8);
    eq("tail_f25", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_l25(0, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l25 steps %lld\n", (long long)steps); }
    eq("tail_l25", 0, 0, 0, 8);
    eq("tail_l25", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_l25(1, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l25 steps %lld\n", (long long)steps); }
    eq("tail_l25", 0, 0, 0, 8);
    eq("tail_l25", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_l25(2, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l25 steps %lld\n", (long long)steps); }
    eq("tail_l25", 0, 0, 0, 8);
    eq("tail_l25", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_l25(5, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l25 steps %lld\n", (long long)steps); }
    eq("tail_l25", 0, 0, 0, 8);
    eq("tail_l25", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { int8_t r = tail_o25(5, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o25 steps %lld\n", (long long)steps); }
    eq("tail_o25", 0, 0, 0, 8);
    eq("tail_o25", 25, 25, 0, 1);
  }
  { int64_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  steps = -1; tail_l25(1000000, a0); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l25\n"); }
  steps = -1; tail_o25(1000001, a0); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o25 %lld\n", (long long)steps); }
  }
}
S13 tail_c26(int64_t n, S20 a0, int8_t a1, int32_t a2) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); S13 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S13 tail_f26(int64_t n, int32_t a0, S20 a1, int8_t a2, int64_t a3, int64_t a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26);
S13 tail_l26(int64_t n, S20 a0, int8_t a1, int32_t a2);
S13 tail_o26(int64_t n, S20 a0, int8_t a1, int32_t a2);
static void t26(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 1, 0);
    put(2, 0, 4, 0);
    put(25, 0, 8, 0);
    put(25, 8, 8, 0);
    put(25, 16, 8, 0);
    put(25, 24, 8, 0);
    put(25, 32, 8, 0);
    put(25, 40, 8, 0);
    put(25, 48, 8, 0);
    put(25, 56, 16, 0);
    put(25, 72, 16, 0);
    put(25, 88, 4, 0);
    put(25, 92, 2, 0);
    put(25, 94, 2, 0);
    put(25, 96, 2, 0);
    S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    int8_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S13 r = tail_f26(7, a2, a0, a1, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f26 steps %lld\n", (long long)steps); }
    eq("tail_f26", 0, 0, 0, 1);
    eq("tail_f26", 1, 1, 0, 1);
    eq("tail_f26", 2, 2, 0, 4);
    eq("tail_f26", 25, 25, 0, 8);
    eq("tail_f26", 25, 25, 8, 8);
    eq("tail_f26", 25, 25, 16, 8);
    eq("tail_f26", 25, 25, 24, 8);
    eq("tail_f26", 25, 25, 32, 8);
    eq("tail_f26", 25, 25, 40, 8);
    eq("tail_f26", 25, 25, 48, 8);
    eq("tail_f26", 25, 25, 56, 16);
    eq("tail_f26", 25, 25, 72, 16);
    eq("tail_f26", 25, 25, 88, 4);
    eq("tail_f26", 25, 25, 92, 2);
    eq("tail_f26", 25, 25, 94, 2);
    eq("tail_f26", 25, 25, 96, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S13 r = tail_l26(0, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l26 steps %lld\n", (long long)steps); }
    eq("tail_l26", 0, 0, 0, 1);
    eq("tail_l26", 1, 1, 0, 1);
    eq("tail_l26", 2, 2, 0, 4);
    eq("tail_l26", 25, 25, 0, 8);
    eq("tail_l26", 25, 25, 8, 8);
    eq("tail_l26", 25, 25, 16, 8);
    eq("tail_l26", 25, 25, 24, 8);
    eq("tail_l26", 25, 25, 32, 8);
    eq("tail_l26", 25, 25, 40, 8);
    eq("tail_l26", 25, 25, 48, 8);
    eq("tail_l26", 25, 25, 56, 16);
    eq("tail_l26", 25, 25, 72, 16);
    eq("tail_l26", 25, 25, 88, 4);
    eq("tail_l26", 25, 25, 92, 2);
    eq("tail_l26", 25, 25, 94, 2);
    eq("tail_l26", 25, 25, 96, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S13 r = tail_l26(1, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l26 steps %lld\n", (long long)steps); }
    eq("tail_l26", 0, 0, 0, 1);
    eq("tail_l26", 1, 1, 0, 1);
    eq("tail_l26", 2, 2, 0, 4);
    eq("tail_l26", 25, 25, 0, 8);
    eq("tail_l26", 25, 25, 8, 8);
    eq("tail_l26", 25, 25, 16, 8);
    eq("tail_l26", 25, 25, 24, 8);
    eq("tail_l26", 25, 25, 32, 8);
    eq("tail_l26", 25, 25, 40, 8);
    eq("tail_l26", 25, 25, 48, 8);
    eq("tail_l26", 25, 25, 56, 16);
    eq("tail_l26", 25, 25, 72, 16);
    eq("tail_l26", 25, 25, 88, 4);
    eq("tail_l26", 25, 25, 92, 2);
    eq("tail_l26", 25, 25, 94, 2);
    eq("tail_l26", 25, 25, 96, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S13 r = tail_l26(2, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l26 steps %lld\n", (long long)steps); }
    eq("tail_l26", 0, 0, 0, 1);
    eq("tail_l26", 1, 1, 0, 1);
    eq("tail_l26", 2, 2, 0, 4);
    eq("tail_l26", 25, 25, 0, 8);
    eq("tail_l26", 25, 25, 8, 8);
    eq("tail_l26", 25, 25, 16, 8);
    eq("tail_l26", 25, 25, 24, 8);
    eq("tail_l26", 25, 25, 32, 8);
    eq("tail_l26", 25, 25, 40, 8);
    eq("tail_l26", 25, 25, 48, 8);
    eq("tail_l26", 25, 25, 56, 16);
    eq("tail_l26", 25, 25, 72, 16);
    eq("tail_l26", 25, 25, 88, 4);
    eq("tail_l26", 25, 25, 92, 2);
    eq("tail_l26", 25, 25, 94, 2);
    eq("tail_l26", 25, 25, 96, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S13 r = tail_l26(5, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l26 steps %lld\n", (long long)steps); }
    eq("tail_l26", 0, 0, 0, 1);
    eq("tail_l26", 1, 1, 0, 1);
    eq("tail_l26", 2, 2, 0, 4);
    eq("tail_l26", 25, 25, 0, 8);
    eq("tail_l26", 25, 25, 8, 8);
    eq("tail_l26", 25, 25, 16, 8);
    eq("tail_l26", 25, 25, 24, 8);
    eq("tail_l26", 25, 25, 32, 8);
    eq("tail_l26", 25, 25, 40, 8);
    eq("tail_l26", 25, 25, 48, 8);
    eq("tail_l26", 25, 25, 56, 16);
    eq("tail_l26", 25, 25, 72, 16);
    eq("tail_l26", 25, 25, 88, 4);
    eq("tail_l26", 25, 25, 92, 2);
    eq("tail_l26", 25, 25, 94, 2);
    eq("tail_l26", 25, 25, 96, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S13 r = tail_o26(5, a0, a1, a2); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o26 steps %lld\n", (long long)steps); }
    eq("tail_o26", 0, 0, 0, 1);
    eq("tail_o26", 1, 1, 0, 1);
    eq("tail_o26", 2, 2, 0, 4);
    eq("tail_o26", 25, 25, 0, 8);
    eq("tail_o26", 25, 25, 8, 8);
    eq("tail_o26", 25, 25, 16, 8);
    eq("tail_o26", 25, 25, 24, 8);
    eq("tail_o26", 25, 25, 32, 8);
    eq("tail_o26", 25, 25, 40, 8);
    eq("tail_o26", 25, 25, 48, 8);
    eq("tail_o26", 25, 25, 56, 16);
    eq("tail_o26", 25, 25, 72, 16);
    eq("tail_o26", 25, 25, 88, 4);
    eq("tail_o26", 25, 25, 92, 2);
    eq("tail_o26", 25, 25, 94, 2);
    eq("tail_o26", 25, 25, 96, 2);
  }
  { S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { int8_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  steps = -1; tail_l26(1000000, a0, a1, a2); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l26\n"); }
  steps = -1; tail_o26(1000001, a0, a1, a2); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o26 %lld\n", (long long)steps); }
  }
  }
  }
}
v16i8 tail_c27(int64_t n, int8_t a0) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); v16i8 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
v16i8 tail_f27(int64_t n, int8_t a0);
v16i8 tail_l27(int64_t n, int8_t a0);
v16i8 tail_o27(int64_t n, int8_t a0);
static void t27(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(25, 0, 16, 0);
    int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_f27(7, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f27 steps %lld\n", (long long)steps); }
    eq("tail_f27", 0, 0, 0, 1);
    eq("tail_f27", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l27(0, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l27 steps %lld\n", (long long)steps); }
    eq("tail_l27", 0, 0, 0, 1);
    eq("tail_l27", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l27(1, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l27 steps %lld\n", (long long)steps); }
    eq("tail_l27", 0, 0, 0, 1);
    eq("tail_l27", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l27(2, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l27 steps %lld\n", (long long)steps); }
    eq("tail_l27", 0, 0, 0, 1);
    eq("tail_l27", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_l27(5, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l27 steps %lld\n", (long long)steps); }
    eq("tail_l27", 0, 0, 0, 1);
    eq("tail_l27", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v16i8 r = tail_o27(5, a0); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o27 steps %lld\n", (long long)steps); }
    eq("tail_o27", 0, 0, 0, 1);
    eq("tail_o27", 25, 25, 0, 16);
  }
  { int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  steps = -1; tail_l27(1000000, a0); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l27\n"); }
  steps = -1; tail_o27(1000001, a0); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o27 %lld\n", (long long)steps); }
  }
}
S28 tail_c28(int64_t n, int8_t a0, S20 a1, float a2, uint16_t a3, float a4, _Bool a5, S11 a6, float a7, S20 a8, S26 a9, void * a10, uint16_t a11, S11 a12, S26 a13) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); memcpy(tail_out_buf + 11264, &a11, sizeof a11); memcpy(tail_out_buf + 12288, &a12, sizeof a12); memcpy(tail_out_buf + 13312, &a13, sizeof a13); S28 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S28 tail_f28(int64_t n, int8_t a0, S20 a1, float a2, uint16_t a3, float a4, _Bool a5, S11 a6, float a7, S20 a8, S26 a9, void * a10, uint16_t a11, S11 a12, S26 a13);
S28 tail_l28(int64_t n, int8_t a0, S20 a1, float a2, uint16_t a3, float a4, _Bool a5, S11 a6, float a7, S20 a8, S26 a9, void * a10, uint16_t a11, S11 a12, S26 a13);
S28 tail_o28(int64_t n, int8_t a0, S20 a1, float a2, uint16_t a3, float a4, _Bool a5, S11 a6, float a7, S20 a8, S26 a9, void * a10, uint16_t a11, S11 a12, S26 a13);
static void t28(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 1, 0);
    put(2, 0, 4, 0);
    put(3, 0, 2, 0);
    put(4, 0, 4, 0);
    put(5, 0, 1, 1);
    put(6, 0, 2, 0);
    put(6, 2, 2, 0);
    put(7, 0, 4, 0);
    put(8, 0, 1, 0);
    put(9, 0, 1, 1);
    put(9, 4, 4, 0);
    put(10, 0, 8, 0);
    put(11, 0, 2, 0);
    put(12, 0, 2, 0);
    put(12, 2, 2, 0);
    put(13, 0, 1, 1);
    put(13, 4, 4, 0);
    put(25, 0, 4, 0);
    put(25, 4, 4, 0);
    put(25, 8, 8, 0);
    put(25, 16, 4, 0);
    put(25, 32, 16, 0);
    put(25, 48, 2, 0);
    put(25, 56, 8, 0);
    int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    uint16_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    float a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    float a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    S20 a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    S26 a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    void * a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    uint16_t a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
    S11 a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
    S26 a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S28 r = tail_f28(7, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f28 steps %lld\n", (long long)steps); }
    eq("tail_f28", 0, 0, 0, 1);
    eq("tail_f28", 1, 1, 0, 1);
    eq("tail_f28", 2, 2, 0, 4);
    eq("tail_f28", 3, 3, 0, 2);
    eq("tail_f28", 4, 4, 0, 4);
    eq("tail_f28", 5, 5, 0, 1);
    eq("tail_f28", 6, 6, 0, 2);
    eq("tail_f28", 6, 6, 2, 2);
    eq("tail_f28", 7, 7, 0, 4);
    eq("tail_f28", 8, 8, 0, 1);
    eq("tail_f28", 9, 9, 0, 1);
    eq("tail_f28", 9, 9, 4, 4);
    eq("tail_f28", 10, 10, 0, 8);
    eq("tail_f28", 11, 11, 0, 2);
    eq("tail_f28", 12, 12, 0, 2);
    eq("tail_f28", 12, 12, 2, 2);
    eq("tail_f28", 13, 13, 0, 1);
    eq("tail_f28", 13, 13, 4, 4);
    eq("tail_f28", 25, 25, 0, 4);
    eq("tail_f28", 25, 25, 4, 4);
    eq("tail_f28", 25, 25, 8, 8);
    eq("tail_f28", 25, 25, 16, 4);
    eq("tail_f28", 25, 25, 32, 16);
    eq("tail_f28", 25, 25, 48, 2);
    eq("tail_f28", 25, 25, 56, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S28 r = tail_l28(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l28 steps %lld\n", (long long)steps); }
    eq("tail_l28", 0, 0, 0, 1);
    eq("tail_l28", 1, 1, 0, 1);
    eq("tail_l28", 2, 2, 0, 4);
    eq("tail_l28", 3, 3, 0, 2);
    eq("tail_l28", 4, 4, 0, 4);
    eq("tail_l28", 5, 5, 0, 1);
    eq("tail_l28", 6, 6, 0, 2);
    eq("tail_l28", 6, 6, 2, 2);
    eq("tail_l28", 7, 7, 0, 4);
    eq("tail_l28", 8, 8, 0, 1);
    eq("tail_l28", 9, 9, 0, 1);
    eq("tail_l28", 9, 9, 4, 4);
    eq("tail_l28", 10, 10, 0, 8);
    eq("tail_l28", 11, 11, 0, 2);
    eq("tail_l28", 12, 12, 0, 2);
    eq("tail_l28", 12, 12, 2, 2);
    eq("tail_l28", 13, 13, 0, 1);
    eq("tail_l28", 13, 13, 4, 4);
    eq("tail_l28", 25, 25, 0, 4);
    eq("tail_l28", 25, 25, 4, 4);
    eq("tail_l28", 25, 25, 8, 8);
    eq("tail_l28", 25, 25, 16, 4);
    eq("tail_l28", 25, 25, 32, 16);
    eq("tail_l28", 25, 25, 48, 2);
    eq("tail_l28", 25, 25, 56, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S28 r = tail_l28(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l28 steps %lld\n", (long long)steps); }
    eq("tail_l28", 0, 0, 0, 1);
    eq("tail_l28", 1, 8, 0, 1);
    eq("tail_l28", 2, 4, 0, 4);
    eq("tail_l28", 3, 11, 0, 2);
    eq("tail_l28", 4, 7, 0, 4);
    eq("tail_l28", 5, 5, 0, 1);
    eq("tail_l28", 6, 12, 0, 2);
    eq("tail_l28", 6, 12, 2, 2);
    eq("tail_l28", 7, 2, 0, 4);
    eq("tail_l28", 8, 1, 0, 1);
    eq("tail_l28", 9, 13, 0, 1);
    eq("tail_l28", 9, 13, 4, 4);
    eq("tail_l28", 10, 10, 0, 8);
    eq("tail_l28", 11, 3, 0, 2);
    eq("tail_l28", 12, 6, 0, 2);
    eq("tail_l28", 12, 6, 2, 2);
    eq("tail_l28", 13, 9, 0, 1);
    eq("tail_l28", 13, 9, 4, 4);
    eq("tail_l28", 25, 25, 0, 4);
    eq("tail_l28", 25, 25, 4, 4);
    eq("tail_l28", 25, 25, 8, 8);
    eq("tail_l28", 25, 25, 16, 4);
    eq("tail_l28", 25, 25, 32, 16);
    eq("tail_l28", 25, 25, 48, 2);
    eq("tail_l28", 25, 25, 56, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S28 r = tail_l28(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l28 steps %lld\n", (long long)steps); }
    eq("tail_l28", 0, 0, 0, 1);
    eq("tail_l28", 1, 1, 0, 1);
    eq("tail_l28", 2, 7, 0, 4);
    eq("tail_l28", 3, 3, 0, 2);
    eq("tail_l28", 4, 2, 0, 4);
    eq("tail_l28", 5, 5, 0, 1);
    eq("tail_l28", 6, 6, 0, 2);
    eq("tail_l28", 6, 6, 2, 2);
    eq("tail_l28", 7, 4, 0, 4);
    eq("tail_l28", 8, 8, 0, 1);
    eq("tail_l28", 9, 9, 0, 1);
    eq("tail_l28", 9, 9, 4, 4);
    eq("tail_l28", 10, 10, 0, 8);
    eq("tail_l28", 11, 11, 0, 2);
    eq("tail_l28", 12, 12, 0, 2);
    eq("tail_l28", 12, 12, 2, 2);
    eq("tail_l28", 13, 13, 0, 1);
    eq("tail_l28", 13, 13, 4, 4);
    eq("tail_l28", 25, 25, 0, 4);
    eq("tail_l28", 25, 25, 4, 4);
    eq("tail_l28", 25, 25, 8, 8);
    eq("tail_l28", 25, 25, 16, 4);
    eq("tail_l28", 25, 25, 32, 16);
    eq("tail_l28", 25, 25, 48, 2);
    eq("tail_l28", 25, 25, 56, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S28 r = tail_l28(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l28 steps %lld\n", (long long)steps); }
    eq("tail_l28", 0, 0, 0, 1);
    eq("tail_l28", 1, 8, 0, 1);
    eq("tail_l28", 2, 7, 0, 4);
    eq("tail_l28", 3, 11, 0, 2);
    eq("tail_l28", 4, 2, 0, 4);
    eq("tail_l28", 5, 5, 0, 1);
    eq("tail_l28", 6, 12, 0, 2);
    eq("tail_l28", 6, 12, 2, 2);
    eq("tail_l28", 7, 4, 0, 4);
    eq("tail_l28", 8, 1, 0, 1);
    eq("tail_l28", 9, 13, 0, 1);
    eq("tail_l28", 9, 13, 4, 4);
    eq("tail_l28", 10, 10, 0, 8);
    eq("tail_l28", 11, 3, 0, 2);
    eq("tail_l28", 12, 6, 0, 2);
    eq("tail_l28", 12, 6, 2, 2);
    eq("tail_l28", 13, 9, 0, 1);
    eq("tail_l28", 13, 9, 4, 4);
    eq("tail_l28", 25, 25, 0, 4);
    eq("tail_l28", 25, 25, 4, 4);
    eq("tail_l28", 25, 25, 8, 8);
    eq("tail_l28", 25, 25, 16, 4);
    eq("tail_l28", 25, 25, 32, 16);
    eq("tail_l28", 25, 25, 48, 2);
    eq("tail_l28", 25, 25, 56, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S28 r = tail_o28(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o28 steps %lld\n", (long long)steps); }
    eq("tail_o28", 0, 0, 0, 1);
    eq("tail_o28", 1, 1, 0, 1);
    eq("tail_o28", 2, 7, 0, 4);
    eq("tail_o28", 3, 3, 0, 2);
    eq("tail_o28", 4, 2, 0, 4);
    eq("tail_o28", 5, 5, 0, 1);
    eq("tail_o28", 6, 6, 0, 2);
    eq("tail_o28", 6, 6, 2, 2);
    eq("tail_o28", 7, 4, 0, 4);
    eq("tail_o28", 8, 8, 0, 1);
    eq("tail_o28", 9, 9, 0, 1);
    eq("tail_o28", 9, 9, 4, 4);
    eq("tail_o28", 10, 10, 0, 8);
    eq("tail_o28", 11, 11, 0, 2);
    eq("tail_o28", 12, 12, 0, 2);
    eq("tail_o28", 12, 12, 2, 2);
    eq("tail_o28", 13, 13, 0, 1);
    eq("tail_o28", 13, 13, 4, 4);
    eq("tail_o28", 25, 25, 0, 4);
    eq("tail_o28", 25, 25, 4, 4);
    eq("tail_o28", 25, 25, 8, 8);
    eq("tail_o28", 25, 25, 16, 4);
    eq("tail_o28", 25, 25, 32, 16);
    eq("tail_o28", 25, 25, 48, 2);
    eq("tail_o28", 25, 25, 56, 8);
  }
  { int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { uint16_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { float a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { _Bool a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { float a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { S20 a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { S26 a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { void * a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  { uint16_t a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
  { S11 a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
  { S26 a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
  steps = -1; tail_l28(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l28\n"); }
  steps = -1; tail_o28(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o28 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
void tail_c29(int64_t n, S26 a0, void * a1, S20 a2, double a3, S26 a4, double a5, S11 a6, uint16_t a7, void * a8, float a9, int32_t a10) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); }
void tail_f29(int64_t n, float a0, S26 a1, S20 a2, double a3, double a4, void * a5, uint16_t a6, void * a7, int32_t a8, S26 a9, S11 a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34);
void tail_l29(int64_t n, S26 a0, void * a1, S20 a2, double a3, S26 a4, double a5, S11 a6, uint16_t a7, void * a8, float a9, int32_t a10);
void tail_o29(int64_t n, S26 a0, void * a1, S20 a2, double a3, S26 a4, double a5, S11 a6, uint16_t a7, void * a8, float a9, int32_t a10);
static void t29(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 1);
    put(0, 4, 4, 0);
    put(1, 0, 8, 0);
    put(2, 0, 1, 0);
    put(3, 0, 8, 0);
    put(4, 0, 1, 1);
    put(4, 4, 4, 0);
    put(5, 0, 8, 0);
    put(6, 0, 2, 0);
    put(6, 2, 2, 0);
    put(7, 0, 2, 0);
    put(8, 0, 8, 0);
    put(9, 0, 4, 0);
    put(10, 0, 4, 0);
    S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S26 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    void * a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    float a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    int32_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_f29(7, a9, a0, a2, a5, a3, a8, a7, a1, a10, a4, a6, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k);
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f29 steps %lld\n", (long long)steps); }
    eq("tail_f29", 0, 0, 0, 1);
    eq("tail_f29", 0, 0, 4, 4);
    eq("tail_f29", 1, 1, 0, 8);
    eq("tail_f29", 2, 2, 0, 1);
    eq("tail_f29", 3, 3, 0, 8);
    eq("tail_f29", 4, 4, 0, 1);
    eq("tail_f29", 4, 4, 4, 4);
    eq("tail_f29", 5, 5, 0, 8);
    eq("tail_f29", 6, 6, 0, 2);
    eq("tail_f29", 6, 6, 2, 2);
    eq("tail_f29", 7, 7, 0, 2);
    eq("tail_f29", 8, 8, 0, 8);
    eq("tail_f29", 9, 9, 0, 4);
    eq("tail_f29", 10, 10, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l29(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l29 steps %lld\n", (long long)steps); }
    eq("tail_l29", 0, 0, 0, 1);
    eq("tail_l29", 0, 0, 4, 4);
    eq("tail_l29", 1, 1, 0, 8);
    eq("tail_l29", 2, 2, 0, 1);
    eq("tail_l29", 3, 3, 0, 8);
    eq("tail_l29", 4, 4, 0, 1);
    eq("tail_l29", 4, 4, 4, 4);
    eq("tail_l29", 5, 5, 0, 8);
    eq("tail_l29", 6, 6, 0, 2);
    eq("tail_l29", 6, 6, 2, 2);
    eq("tail_l29", 7, 7, 0, 2);
    eq("tail_l29", 8, 8, 0, 8);
    eq("tail_l29", 9, 9, 0, 4);
    eq("tail_l29", 10, 10, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l29(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l29 steps %lld\n", (long long)steps); }
    eq("tail_l29", 0, 4, 0, 1);
    eq("tail_l29", 0, 4, 4, 4);
    eq("tail_l29", 1, 8, 0, 8);
    eq("tail_l29", 2, 2, 0, 1);
    eq("tail_l29", 3, 5, 0, 8);
    eq("tail_l29", 4, 0, 0, 1);
    eq("tail_l29", 4, 0, 4, 4);
    eq("tail_l29", 5, 3, 0, 8);
    eq("tail_l29", 6, 6, 0, 2);
    eq("tail_l29", 6, 6, 2, 2);
    eq("tail_l29", 7, 7, 0, 2);
    eq("tail_l29", 8, 1, 0, 8);
    eq("tail_l29", 9, 9, 0, 4);
    eq("tail_l29", 10, 10, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l29(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l29 steps %lld\n", (long long)steps); }
    eq("tail_l29", 0, 0, 0, 1);
    eq("tail_l29", 0, 0, 4, 4);
    eq("tail_l29", 1, 1, 0, 8);
    eq("tail_l29", 2, 2, 0, 1);
    eq("tail_l29", 3, 3, 0, 8);
    eq("tail_l29", 4, 4, 0, 1);
    eq("tail_l29", 4, 4, 4, 4);
    eq("tail_l29", 5, 5, 0, 8);
    eq("tail_l29", 6, 6, 0, 2);
    eq("tail_l29", 6, 6, 2, 2);
    eq("tail_l29", 7, 7, 0, 2);
    eq("tail_l29", 8, 8, 0, 8);
    eq("tail_l29", 9, 9, 0, 4);
    eq("tail_l29", 10, 10, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l29(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l29 steps %lld\n", (long long)steps); }
    eq("tail_l29", 0, 4, 0, 1);
    eq("tail_l29", 0, 4, 4, 4);
    eq("tail_l29", 1, 8, 0, 8);
    eq("tail_l29", 2, 2, 0, 1);
    eq("tail_l29", 3, 5, 0, 8);
    eq("tail_l29", 4, 0, 0, 1);
    eq("tail_l29", 4, 0, 4, 4);
    eq("tail_l29", 5, 3, 0, 8);
    eq("tail_l29", 6, 6, 0, 2);
    eq("tail_l29", 6, 6, 2, 2);
    eq("tail_l29", 7, 7, 0, 2);
    eq("tail_l29", 8, 1, 0, 8);
    eq("tail_l29", 9, 9, 0, 4);
    eq("tail_l29", 10, 10, 0, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_o29(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o29 steps %lld\n", (long long)steps); }
    eq("tail_o29", 0, 0, 0, 1);
    eq("tail_o29", 0, 0, 4, 4);
    eq("tail_o29", 1, 1, 0, 8);
    eq("tail_o29", 2, 2, 0, 1);
    eq("tail_o29", 3, 3, 0, 8);
    eq("tail_o29", 4, 4, 0, 1);
    eq("tail_o29", 4, 4, 4, 4);
    eq("tail_o29", 5, 5, 0, 8);
    eq("tail_o29", 6, 6, 0, 2);
    eq("tail_o29", 6, 6, 2, 2);
    eq("tail_o29", 7, 7, 0, 2);
    eq("tail_o29", 8, 8, 0, 8);
    eq("tail_o29", 9, 9, 0, 4);
    eq("tail_o29", 10, 10, 0, 4);
  }
  { S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S20 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { double a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S26 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { void * a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { float a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { int32_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  steps = -1; tail_l29(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l29\n"); }
  steps = -1; tail_o29(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o29 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
_Bool tail_c30(int64_t n, _Bool a0, _Bool a1, S26 a2, void * a3, int32_t a4, float a5, int32_t a6, int64_t a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); _Bool r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
_Bool tail_f30(int64_t n, _Bool a0, _Bool a1, S26 a2, void * a3, int32_t a4, float a5, int32_t a6, int64_t a7);
_Bool tail_l30(int64_t n, _Bool a0, _Bool a1, S26 a2, void * a3, int32_t a4, float a5, int32_t a6, int64_t a7);
_Bool tail_o30(int64_t n, _Bool a0, _Bool a1, S26 a2, void * a3, int32_t a4, float a5, int32_t a6, int64_t a7);
static void t30(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 1);
    put(1, 0, 1, 1);
    put(2, 0, 1, 1);
    put(2, 4, 4, 0);
    put(3, 0, 8, 0);
    put(4, 0, 4, 0);
    put(5, 0, 4, 0);
    put(6, 0, 4, 0);
    put(7, 0, 8, 0);
    put(25, 0, 1, 1);
    _Bool a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    _Bool a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S26 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    void * a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    int32_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    float a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    int32_t a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    int64_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_f30(7, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f30 steps %lld\n", (long long)steps); }
    eq("tail_f30", 0, 0, 0, 1);
    eq("tail_f30", 1, 1, 0, 1);
    eq("tail_f30", 2, 2, 0, 1);
    eq("tail_f30", 2, 2, 4, 4);
    eq("tail_f30", 3, 3, 0, 8);
    eq("tail_f30", 4, 4, 0, 4);
    eq("tail_f30", 5, 5, 0, 4);
    eq("tail_f30", 6, 6, 0, 4);
    eq("tail_f30", 7, 7, 0, 8);
    eq("tail_f30", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l30(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l30 steps %lld\n", (long long)steps); }
    eq("tail_l30", 0, 0, 0, 1);
    eq("tail_l30", 1, 1, 0, 1);
    eq("tail_l30", 2, 2, 0, 1);
    eq("tail_l30", 2, 2, 4, 4);
    eq("tail_l30", 3, 3, 0, 8);
    eq("tail_l30", 4, 4, 0, 4);
    eq("tail_l30", 5, 5, 0, 4);
    eq("tail_l30", 6, 6, 0, 4);
    eq("tail_l30", 7, 7, 0, 8);
    eq("tail_l30", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l30(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l30 steps %lld\n", (long long)steps); }
    eq("tail_l30", 0, 1, 0, 1);
    eq("tail_l30", 1, 0, 0, 1);
    eq("tail_l30", 2, 2, 0, 1);
    eq("tail_l30", 2, 2, 4, 4);
    eq("tail_l30", 3, 3, 0, 8);
    eq("tail_l30", 4, 4, 0, 4);
    eq("tail_l30", 5, 5, 0, 4);
    eq("tail_l30", 6, 6, 0, 4);
    eq("tail_l30", 7, 7, 0, 8);
    eq("tail_l30", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l30(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l30 steps %lld\n", (long long)steps); }
    eq("tail_l30", 0, 0, 0, 1);
    eq("tail_l30", 1, 1, 0, 1);
    eq("tail_l30", 2, 2, 0, 1);
    eq("tail_l30", 2, 2, 4, 4);
    eq("tail_l30", 3, 3, 0, 8);
    eq("tail_l30", 4, 4, 0, 4);
    eq("tail_l30", 5, 5, 0, 4);
    eq("tail_l30", 6, 6, 0, 4);
    eq("tail_l30", 7, 7, 0, 8);
    eq("tail_l30", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l30(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l30 steps %lld\n", (long long)steps); }
    eq("tail_l30", 0, 1, 0, 1);
    eq("tail_l30", 1, 0, 0, 1);
    eq("tail_l30", 2, 2, 0, 1);
    eq("tail_l30", 2, 2, 4, 4);
    eq("tail_l30", 3, 3, 0, 8);
    eq("tail_l30", 4, 4, 0, 4);
    eq("tail_l30", 5, 5, 0, 4);
    eq("tail_l30", 6, 6, 0, 4);
    eq("tail_l30", 7, 7, 0, 8);
    eq("tail_l30", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_o30(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o30 steps %lld\n", (long long)steps); }
    eq("tail_o30", 0, 0, 0, 1);
    eq("tail_o30", 1, 1, 0, 1);
    eq("tail_o30", 2, 2, 0, 1);
    eq("tail_o30", 2, 2, 4, 4);
    eq("tail_o30", 3, 3, 0, 8);
    eq("tail_o30", 4, 4, 0, 4);
    eq("tail_o30", 5, 5, 0, 4);
    eq("tail_o30", 6, 6, 0, 4);
    eq("tail_o30", 7, 7, 0, 8);
    eq("tail_o30", 25, 25, 0, 1);
  }
  { _Bool a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { _Bool a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S26 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { void * a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { int32_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { float a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { int32_t a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { int64_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l30(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l30\n"); }
  steps = -1; tail_o30(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o30 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
void tail_c31(int64_t n, S20 a0, float a1, S11 a2, int64_t a3, uint16_t a4, double a5, S11 a6, uint16_t a7, S20 a8, int32_t a9, S20 a10, S20 a11, int32_t a12, uint16_t a13) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); memcpy(tail_out_buf + 11264, &a11, sizeof a11); memcpy(tail_out_buf + 12288, &a12, sizeof a12); memcpy(tail_out_buf + 13312, &a13, sizeof a13); }
void tail_f31(int64_t n, uint16_t a0, S20 a1, S20 a2, uint16_t a3, double a4, S20 a5, int64_t a6, int32_t a7, S11 a8, uint16_t a9, float a10, S20 a11, S11 a12, int32_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34, int64_t a35, int64_t a36, int64_t a37);
void tail_l31(int64_t n, S20 a0, float a1, S11 a2, int64_t a3, uint16_t a4, double a5, S11 a6, uint16_t a7, S20 a8, int32_t a9, S20 a10, S20 a11, int32_t a12, uint16_t a13);
void tail_o31(int64_t n, S20 a0, float a1, S11 a2, int64_t a3, uint16_t a4, double a5, S11 a6, uint16_t a7, S20 a8, int32_t a9, S20 a10, S20 a11, int32_t a12, uint16_t a13);
static void t31(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 4, 0);
    put(2, 0, 2, 0);
    put(2, 2, 2, 0);
    put(3, 0, 8, 0);
    put(4, 0, 2, 0);
    put(5, 0, 8, 0);
    put(6, 0, 2, 0);
    put(6, 2, 2, 0);
    put(7, 0, 2, 0);
    put(8, 0, 1, 0);
    put(9, 0, 4, 0);
    put(10, 0, 1, 0);
    put(11, 0, 1, 0);
    put(12, 0, 4, 0);
    put(13, 0, 2, 0);
    S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    float a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    S11 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    int64_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    S20 a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    int32_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    S20 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    S20 a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
    int32_t a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
    uint16_t a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_f31(7, a7, a8, a11, a13, a5, a0, a3, a9, a6, a4, a1, a10, a2, a12, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k);
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f31 steps %lld\n", (long long)steps); }
    eq("tail_f31", 0, 0, 0, 1);
    eq("tail_f31", 1, 1, 0, 4);
    eq("tail_f31", 2, 2, 0, 2);
    eq("tail_f31", 2, 2, 2, 2);
    eq("tail_f31", 3, 3, 0, 8);
    eq("tail_f31", 4, 4, 0, 2);
    eq("tail_f31", 5, 5, 0, 8);
    eq("tail_f31", 6, 6, 0, 2);
    eq("tail_f31", 6, 6, 2, 2);
    eq("tail_f31", 7, 7, 0, 2);
    eq("tail_f31", 8, 8, 0, 1);
    eq("tail_f31", 9, 9, 0, 4);
    eq("tail_f31", 10, 10, 0, 1);
    eq("tail_f31", 11, 11, 0, 1);
    eq("tail_f31", 12, 12, 0, 4);
    eq("tail_f31", 13, 13, 0, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l31(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l31 steps %lld\n", (long long)steps); }
    eq("tail_l31", 0, 0, 0, 1);
    eq("tail_l31", 1, 1, 0, 4);
    eq("tail_l31", 2, 2, 0, 2);
    eq("tail_l31", 2, 2, 2, 2);
    eq("tail_l31", 3, 3, 0, 8);
    eq("tail_l31", 4, 4, 0, 2);
    eq("tail_l31", 5, 5, 0, 8);
    eq("tail_l31", 6, 6, 0, 2);
    eq("tail_l31", 6, 6, 2, 2);
    eq("tail_l31", 7, 7, 0, 2);
    eq("tail_l31", 8, 8, 0, 1);
    eq("tail_l31", 9, 9, 0, 4);
    eq("tail_l31", 10, 10, 0, 1);
    eq("tail_l31", 11, 11, 0, 1);
    eq("tail_l31", 12, 12, 0, 4);
    eq("tail_l31", 13, 13, 0, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l31(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l31 steps %lld\n", (long long)steps); }
    eq("tail_l31", 0, 10, 0, 1);
    eq("tail_l31", 1, 1, 0, 4);
    eq("tail_l31", 2, 6, 0, 2);
    eq("tail_l31", 2, 6, 2, 2);
    eq("tail_l31", 3, 3, 0, 8);
    eq("tail_l31", 4, 13, 0, 2);
    eq("tail_l31", 5, 5, 0, 8);
    eq("tail_l31", 6, 2, 0, 2);
    eq("tail_l31", 6, 2, 2, 2);
    eq("tail_l31", 7, 7, 0, 2);
    eq("tail_l31", 8, 0, 0, 1);
    eq("tail_l31", 9, 12, 0, 4);
    eq("tail_l31", 10, 8, 0, 1);
    eq("tail_l31", 11, 11, 0, 1);
    eq("tail_l31", 12, 9, 0, 4);
    eq("tail_l31", 13, 4, 0, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l31(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l31 steps %lld\n", (long long)steps); }
    eq("tail_l31", 0, 8, 0, 1);
    eq("tail_l31", 1, 1, 0, 4);
    eq("tail_l31", 2, 2, 0, 2);
    eq("tail_l31", 2, 2, 2, 2);
    eq("tail_l31", 3, 3, 0, 8);
    eq("tail_l31", 4, 4, 0, 2);
    eq("tail_l31", 5, 5, 0, 8);
    eq("tail_l31", 6, 6, 0, 2);
    eq("tail_l31", 6, 6, 2, 2);
    eq("tail_l31", 7, 7, 0, 2);
    eq("tail_l31", 8, 10, 0, 1);
    eq("tail_l31", 9, 9, 0, 4);
    eq("tail_l31", 10, 0, 0, 1);
    eq("tail_l31", 11, 11, 0, 1);
    eq("tail_l31", 12, 12, 0, 4);
    eq("tail_l31", 13, 13, 0, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l31(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l31 steps %lld\n", (long long)steps); }
    eq("tail_l31", 0, 8, 0, 1);
    eq("tail_l31", 1, 1, 0, 4);
    eq("tail_l31", 2, 6, 0, 2);
    eq("tail_l31", 2, 6, 2, 2);
    eq("tail_l31", 3, 3, 0, 8);
    eq("tail_l31", 4, 13, 0, 2);
    eq("tail_l31", 5, 5, 0, 8);
    eq("tail_l31", 6, 2, 0, 2);
    eq("tail_l31", 6, 2, 2, 2);
    eq("tail_l31", 7, 7, 0, 2);
    eq("tail_l31", 8, 10, 0, 1);
    eq("tail_l31", 9, 12, 0, 4);
    eq("tail_l31", 10, 0, 0, 1);
    eq("tail_l31", 11, 11, 0, 1);
    eq("tail_l31", 12, 9, 0, 4);
    eq("tail_l31", 13, 4, 0, 2);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_o31(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o31 steps %lld\n", (long long)steps); }
    eq("tail_o31", 0, 8, 0, 1);
    eq("tail_o31", 1, 1, 0, 4);
    eq("tail_o31", 2, 2, 0, 2);
    eq("tail_o31", 2, 2, 2, 2);
    eq("tail_o31", 3, 3, 0, 8);
    eq("tail_o31", 4, 4, 0, 2);
    eq("tail_o31", 5, 5, 0, 8);
    eq("tail_o31", 6, 6, 0, 2);
    eq("tail_o31", 6, 6, 2, 2);
    eq("tail_o31", 7, 7, 0, 2);
    eq("tail_o31", 8, 10, 0, 1);
    eq("tail_o31", 9, 9, 0, 4);
    eq("tail_o31", 10, 0, 0, 1);
    eq("tail_o31", 11, 11, 0, 1);
    eq("tail_o31", 12, 12, 0, 4);
    eq("tail_o31", 13, 13, 0, 2);
  }
  { S20 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { float a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { S11 a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { int64_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { double a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { S20 a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { int32_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { S20 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  { S20 a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
  { int32_t a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
  { uint16_t a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
  steps = -1; tail_l31(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l31\n"); }
  steps = -1; tail_o31(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o31 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
S7 tail_c32(int64_t n, double a0, S11 a1, float a2, _Bool a3, S11 a4, uint16_t a5, int32_t a6, uint16_t a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); S7 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S7 f32(int64_t n, S11 a0, _Bool a1, int32_t a2, uint16_t a3, float a4, S11 a5, uint16_t a6, double a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31);
S7 tail_l32(int64_t n, double a0, S11 a1, float a2, _Bool a3, S11 a4, uint16_t a5, int32_t a6, uint16_t a7);
S7 tail_o32(int64_t n, double a0, S11 a1, float a2, _Bool a3, S11 a4, uint16_t a5, int32_t a6, uint16_t a7);
static void t32(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 8, 0);
    put(1, 0, 2, 0);
    put(1, 2, 2, 0);
    put(2, 0, 4, 0);
    put(3, 0, 1, 1);
    put(4, 0, 2, 0);
    put(4, 2, 2, 0);
    put(5, 0, 2, 0);
    put(6, 0, 4, 0);
    put(7, 0, 2, 0);
    put(25, 0, 8, 0);
    put(25, 8, 1, 0);
    put(25, 9, 1, 0);
    put(25, 10, 1, 1);
    put(25, 11, 4, 0);
    put(25, 15, 4, 0);
    put(25, 19, 4, 0);
    put(25, 23, 4, 0);
    double a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S11 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    _Bool a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S11 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    uint16_t a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    int32_t a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S7 r = f32(7, a1, a3, a6, a5, a2, a4, a7, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL f32 steps %lld\n", (long long)steps); }
    eq("f32", 0, 0, 0, 8);
    eq("f32", 1, 1, 0, 2);
    eq("f32", 1, 1, 2, 2);
    eq("f32", 2, 2, 0, 4);
    eq("f32", 3, 3, 0, 1);
    eq("f32", 4, 4, 0, 2);
    eq("f32", 4, 4, 2, 2);
    eq("f32", 5, 5, 0, 2);
    eq("f32", 6, 6, 0, 4);
    eq("f32", 7, 7, 0, 2);
    eq("f32", 25, 25, 0, 8);
    eq("f32", 25, 25, 8, 1);
    eq("f32", 25, 25, 9, 1);
    eq("f32", 25, 25, 10, 1);
    eq("f32", 25, 25, 11, 4);
    eq("f32", 25, 25, 15, 4);
    eq("f32", 25, 25, 19, 4);
    eq("f32", 25, 25, 23, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S7 r = tail_l32(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l32 steps %lld\n", (long long)steps); }
    eq("tail_l32", 0, 0, 0, 8);
    eq("tail_l32", 1, 1, 0, 2);
    eq("tail_l32", 1, 1, 2, 2);
    eq("tail_l32", 2, 2, 0, 4);
    eq("tail_l32", 3, 3, 0, 1);
    eq("tail_l32", 4, 4, 0, 2);
    eq("tail_l32", 4, 4, 2, 2);
    eq("tail_l32", 5, 5, 0, 2);
    eq("tail_l32", 6, 6, 0, 4);
    eq("tail_l32", 7, 7, 0, 2);
    eq("tail_l32", 25, 25, 0, 8);
    eq("tail_l32", 25, 25, 8, 1);
    eq("tail_l32", 25, 25, 9, 1);
    eq("tail_l32", 25, 25, 10, 1);
    eq("tail_l32", 25, 25, 11, 4);
    eq("tail_l32", 25, 25, 15, 4);
    eq("tail_l32", 25, 25, 19, 4);
    eq("tail_l32", 25, 25, 23, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S7 r = tail_l32(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l32 steps %lld\n", (long long)steps); }
    eq("tail_l32", 0, 0, 0, 8);
    eq("tail_l32", 1, 4, 0, 2);
    eq("tail_l32", 1, 4, 2, 2);
    eq("tail_l32", 2, 2, 0, 4);
    eq("tail_l32", 3, 3, 0, 1);
    eq("tail_l32", 4, 1, 0, 2);
    eq("tail_l32", 4, 1, 2, 2);
    eq("tail_l32", 5, 7, 0, 2);
    eq("tail_l32", 6, 6, 0, 4);
    eq("tail_l32", 7, 5, 0, 2);
    eq("tail_l32", 25, 25, 0, 8);
    eq("tail_l32", 25, 25, 8, 1);
    eq("tail_l32", 25, 25, 9, 1);
    eq("tail_l32", 25, 25, 10, 1);
    eq("tail_l32", 25, 25, 11, 4);
    eq("tail_l32", 25, 25, 15, 4);
    eq("tail_l32", 25, 25, 19, 4);
    eq("tail_l32", 25, 25, 23, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S7 r = tail_l32(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l32 steps %lld\n", (long long)steps); }
    eq("tail_l32", 0, 0, 0, 8);
    eq("tail_l32", 1, 1, 0, 2);
    eq("tail_l32", 1, 1, 2, 2);
    eq("tail_l32", 2, 2, 0, 4);
    eq("tail_l32", 3, 3, 0, 1);
    eq("tail_l32", 4, 4, 0, 2);
    eq("tail_l32", 4, 4, 2, 2);
    eq("tail_l32", 5, 5, 0, 2);
    eq("tail_l32", 6, 6, 0, 4);
    eq("tail_l32", 7, 7, 0, 2);
    eq("tail_l32", 25, 25, 0, 8);
    eq("tail_l32", 25, 25, 8, 1);
    eq("tail_l32", 25, 25, 9, 1);
    eq("tail_l32", 25, 25, 10, 1);
    eq("tail_l32", 25, 25, 11, 4);
    eq("tail_l32", 25, 25, 15, 4);
    eq("tail_l32", 25, 25, 19, 4);
    eq("tail_l32", 25, 25, 23, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S7 r = tail_l32(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l32 steps %lld\n", (long long)steps); }
    eq("tail_l32", 0, 0, 0, 8);
    eq("tail_l32", 1, 4, 0, 2);
    eq("tail_l32", 1, 4, 2, 2);
    eq("tail_l32", 2, 2, 0, 4);
    eq("tail_l32", 3, 3, 0, 1);
    eq("tail_l32", 4, 1, 0, 2);
    eq("tail_l32", 4, 1, 2, 2);
    eq("tail_l32", 5, 7, 0, 2);
    eq("tail_l32", 6, 6, 0, 4);
    eq("tail_l32", 7, 5, 0, 2);
    eq("tail_l32", 25, 25, 0, 8);
    eq("tail_l32", 25, 25, 8, 1);
    eq("tail_l32", 25, 25, 9, 1);
    eq("tail_l32", 25, 25, 10, 1);
    eq("tail_l32", 25, 25, 11, 4);
    eq("tail_l32", 25, 25, 15, 4);
    eq("tail_l32", 25, 25, 19, 4);
    eq("tail_l32", 25, 25, 23, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S7 r = tail_o32(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o32 steps %lld\n", (long long)steps); }
    eq("tail_o32", 0, 0, 0, 8);
    eq("tail_o32", 1, 1, 0, 2);
    eq("tail_o32", 1, 1, 2, 2);
    eq("tail_o32", 2, 2, 0, 4);
    eq("tail_o32", 3, 3, 0, 1);
    eq("tail_o32", 4, 4, 0, 2);
    eq("tail_o32", 4, 4, 2, 2);
    eq("tail_o32", 5, 5, 0, 2);
    eq("tail_o32", 6, 6, 0, 4);
    eq("tail_o32", 7, 7, 0, 2);
    eq("tail_o32", 25, 25, 0, 8);
    eq("tail_o32", 25, 25, 8, 1);
    eq("tail_o32", 25, 25, 9, 1);
    eq("tail_o32", 25, 25, 10, 1);
    eq("tail_o32", 25, 25, 11, 4);
    eq("tail_o32", 25, 25, 15, 4);
    eq("tail_o32", 25, 25, 19, 4);
    eq("tail_o32", 25, 25, 23, 4);
  }
  { double a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S11 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { _Bool a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S11 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { uint16_t a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { int32_t a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l32(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l32\n"); }
  steps = -1; tail_o32(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o32 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
S15 tail_c33(int64_t n, float a0, S20 a1, float a2, S20 a3, S26 a4) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); S15 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S15 tail_f33(int64_t n, float a0, S20 a1, S20 a2, float a3, S26 a4, int64_t a5, int64_t a6, int64_t a7, int64_t a8, int64_t a9, int64_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28);
S15 tail_l33(int64_t n, float a0, S20 a1, float a2, S20 a3, S26 a4);
S15 tail_o33(int64_t n, float a0, S20 a1, float a2, S20 a3, S26 a4);
static void t33(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 4, 0);
    put(1, 0, 1, 0);
    put(2, 0, 4, 0);
    put(3, 0, 1, 0);
    put(4, 0, 1, 1);
    put(4, 4, 4, 0);
    put(25, 0, 8, 0);
    put(25, 16, 16, 0);
    put(25, 32, 16, 0);
    put(25, 48, 16, 0);
    put(25, 64, 16, 0);
    put(25, 80, 8, 0);
    float a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    S20 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S26 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S15 r = tail_f33(7, a2, a1, a3, a0, a4, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f33 steps %lld\n", (long long)steps); }
    eq("tail_f33", 0, 0, 0, 4);
    eq("tail_f33", 1, 1, 0, 1);
    eq("tail_f33", 2, 2, 0, 4);
    eq("tail_f33", 3, 3, 0, 1);
    eq("tail_f33", 4, 4, 0, 1);
    eq("tail_f33", 4, 4, 4, 4);
    eq("tail_f33", 25, 25, 0, 8);
    eq("tail_f33", 25, 25, 16, 16);
    eq("tail_f33", 25, 25, 32, 16);
    eq("tail_f33", 25, 25, 48, 16);
    eq("tail_f33", 25, 25, 64, 16);
    eq("tail_f33", 25, 25, 80, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S15 r = tail_l33(0, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l33 steps %lld\n", (long long)steps); }
    eq("tail_l33", 0, 0, 0, 4);
    eq("tail_l33", 1, 1, 0, 1);
    eq("tail_l33", 2, 2, 0, 4);
    eq("tail_l33", 3, 3, 0, 1);
    eq("tail_l33", 4, 4, 0, 1);
    eq("tail_l33", 4, 4, 4, 4);
    eq("tail_l33", 25, 25, 0, 8);
    eq("tail_l33", 25, 25, 16, 16);
    eq("tail_l33", 25, 25, 32, 16);
    eq("tail_l33", 25, 25, 48, 16);
    eq("tail_l33", 25, 25, 64, 16);
    eq("tail_l33", 25, 25, 80, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S15 r = tail_l33(1, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l33 steps %lld\n", (long long)steps); }
    eq("tail_l33", 0, 2, 0, 4);
    eq("tail_l33", 1, 3, 0, 1);
    eq("tail_l33", 2, 0, 0, 4);
    eq("tail_l33", 3, 1, 0, 1);
    eq("tail_l33", 4, 4, 0, 1);
    eq("tail_l33", 4, 4, 4, 4);
    eq("tail_l33", 25, 25, 0, 8);
    eq("tail_l33", 25, 25, 16, 16);
    eq("tail_l33", 25, 25, 32, 16);
    eq("tail_l33", 25, 25, 48, 16);
    eq("tail_l33", 25, 25, 64, 16);
    eq("tail_l33", 25, 25, 80, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S15 r = tail_l33(2, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l33 steps %lld\n", (long long)steps); }
    eq("tail_l33", 0, 0, 0, 4);
    eq("tail_l33", 1, 1, 0, 1);
    eq("tail_l33", 2, 2, 0, 4);
    eq("tail_l33", 3, 3, 0, 1);
    eq("tail_l33", 4, 4, 0, 1);
    eq("tail_l33", 4, 4, 4, 4);
    eq("tail_l33", 25, 25, 0, 8);
    eq("tail_l33", 25, 25, 16, 16);
    eq("tail_l33", 25, 25, 32, 16);
    eq("tail_l33", 25, 25, 48, 16);
    eq("tail_l33", 25, 25, 64, 16);
    eq("tail_l33", 25, 25, 80, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S15 r = tail_l33(5, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l33 steps %lld\n", (long long)steps); }
    eq("tail_l33", 0, 2, 0, 4);
    eq("tail_l33", 1, 3, 0, 1);
    eq("tail_l33", 2, 0, 0, 4);
    eq("tail_l33", 3, 1, 0, 1);
    eq("tail_l33", 4, 4, 0, 1);
    eq("tail_l33", 4, 4, 4, 4);
    eq("tail_l33", 25, 25, 0, 8);
    eq("tail_l33", 25, 25, 16, 16);
    eq("tail_l33", 25, 25, 32, 16);
    eq("tail_l33", 25, 25, 48, 16);
    eq("tail_l33", 25, 25, 64, 16);
    eq("tail_l33", 25, 25, 80, 8);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S15 r = tail_o33(5, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o33 steps %lld\n", (long long)steps); }
    eq("tail_o33", 0, 0, 0, 4);
    eq("tail_o33", 1, 1, 0, 1);
    eq("tail_o33", 2, 2, 0, 4);
    eq("tail_o33", 3, 3, 0, 1);
    eq("tail_o33", 4, 4, 0, 1);
    eq("tail_o33", 4, 4, 4, 4);
    eq("tail_o33", 25, 25, 0, 8);
    eq("tail_o33", 25, 25, 16, 16);
    eq("tail_o33", 25, 25, 32, 16);
    eq("tail_o33", 25, 25, 48, 16);
    eq("tail_o33", 25, 25, 64, 16);
    eq("tail_o33", 25, 25, 80, 8);
  }
  { float a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { S20 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S26 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  steps = -1; tail_l33(1000000, a0, a1, a2, a3, a4); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l33\n"); }
  steps = -1; tail_o33(1000001, a0, a1, a2, a3, a4); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o33 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
}
void tail_c34(int64_t n, S26 a0, int8_t a1, float a2, S11 a3, uint16_t a4, S11 a5, S11 a6, S20 a7, S11 a8, int64_t a9, S26 a10) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); }
void tail_f34(int64_t n, int8_t a0, S11 a1, S26 a2, uint16_t a3, int64_t a4, S11 a5, float a6, S11 a7, S26 a8, S11 a9, S20 a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34);
void tail_l34(int64_t n, S26 a0, int8_t a1, float a2, S11 a3, uint16_t a4, S11 a5, S11 a6, S20 a7, S11 a8, int64_t a9, S26 a10);
void tail_o34(int64_t n, S26 a0, int8_t a1, float a2, S11 a3, uint16_t a4, S11 a5, S11 a6, S20 a7, S11 a8, int64_t a9, S26 a10);
static void t34(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 1);
    put(0, 4, 4, 0);
    put(1, 0, 1, 0);
    put(2, 0, 4, 0);
    put(3, 0, 2, 0);
    put(3, 2, 2, 0);
    put(4, 0, 2, 0);
    put(5, 0, 2, 0);
    put(5, 2, 2, 0);
    put(6, 0, 2, 0);
    put(6, 2, 2, 0);
    put(7, 0, 1, 0);
    put(8, 0, 2, 0);
    put(8, 2, 2, 0);
    put(9, 0, 8, 0);
    put(10, 0, 1, 1);
    put(10, 4, 4, 0);
    S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    int8_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    S11 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    S11 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    S20 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    S11 a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    int64_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    S26 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_f34(7, a1, a3, a10, a4, a9, a6, a2, a8, a0, a5, a7, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k);
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f34 steps %lld\n", (long long)steps); }
    eq("tail_f34", 0, 0, 0, 1);
    eq("tail_f34", 0, 0, 4, 4);
    eq("tail_f34", 1, 1, 0, 1);
    eq("tail_f34", 2, 2, 0, 4);
    eq("tail_f34", 3, 3, 0, 2);
    eq("tail_f34", 3, 3, 2, 2);
    eq("tail_f34", 4, 4, 0, 2);
    eq("tail_f34", 5, 5, 0, 2);
    eq("tail_f34", 5, 5, 2, 2);
    eq("tail_f34", 6, 6, 0, 2);
    eq("tail_f34", 6, 6, 2, 2);
    eq("tail_f34", 7, 7, 0, 1);
    eq("tail_f34", 8, 8, 0, 2);
    eq("tail_f34", 8, 8, 2, 2);
    eq("tail_f34", 9, 9, 0, 8);
    eq("tail_f34", 10, 10, 0, 1);
    eq("tail_f34", 10, 10, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l34(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l34 steps %lld\n", (long long)steps); }
    eq("tail_l34", 0, 0, 0, 1);
    eq("tail_l34", 0, 0, 4, 4);
    eq("tail_l34", 1, 1, 0, 1);
    eq("tail_l34", 2, 2, 0, 4);
    eq("tail_l34", 3, 3, 0, 2);
    eq("tail_l34", 3, 3, 2, 2);
    eq("tail_l34", 4, 4, 0, 2);
    eq("tail_l34", 5, 5, 0, 2);
    eq("tail_l34", 5, 5, 2, 2);
    eq("tail_l34", 6, 6, 0, 2);
    eq("tail_l34", 6, 6, 2, 2);
    eq("tail_l34", 7, 7, 0, 1);
    eq("tail_l34", 8, 8, 0, 2);
    eq("tail_l34", 8, 8, 2, 2);
    eq("tail_l34", 9, 9, 0, 8);
    eq("tail_l34", 10, 10, 0, 1);
    eq("tail_l34", 10, 10, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l34(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l34 steps %lld\n", (long long)steps); }
    eq("tail_l34", 0, 10, 0, 1);
    eq("tail_l34", 0, 10, 4, 4);
    eq("tail_l34", 1, 1, 0, 1);
    eq("tail_l34", 2, 2, 0, 4);
    eq("tail_l34", 3, 5, 0, 2);
    eq("tail_l34", 3, 5, 2, 2);
    eq("tail_l34", 4, 4, 0, 2);
    eq("tail_l34", 5, 6, 0, 2);
    eq("tail_l34", 5, 6, 2, 2);
    eq("tail_l34", 6, 8, 0, 2);
    eq("tail_l34", 6, 8, 2, 2);
    eq("tail_l34", 7, 7, 0, 1);
    eq("tail_l34", 8, 3, 0, 2);
    eq("tail_l34", 8, 3, 2, 2);
    eq("tail_l34", 9, 9, 0, 8);
    eq("tail_l34", 10, 0, 0, 1);
    eq("tail_l34", 10, 0, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l34(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l34 steps %lld\n", (long long)steps); }
    eq("tail_l34", 0, 0, 0, 1);
    eq("tail_l34", 0, 0, 4, 4);
    eq("tail_l34", 1, 1, 0, 1);
    eq("tail_l34", 2, 2, 0, 4);
    eq("tail_l34", 3, 6, 0, 2);
    eq("tail_l34", 3, 6, 2, 2);
    eq("tail_l34", 4, 4, 0, 2);
    eq("tail_l34", 5, 8, 0, 2);
    eq("tail_l34", 5, 8, 2, 2);
    eq("tail_l34", 6, 3, 0, 2);
    eq("tail_l34", 6, 3, 2, 2);
    eq("tail_l34", 7, 7, 0, 1);
    eq("tail_l34", 8, 5, 0, 2);
    eq("tail_l34", 8, 5, 2, 2);
    eq("tail_l34", 9, 9, 0, 8);
    eq("tail_l34", 10, 10, 0, 1);
    eq("tail_l34", 10, 10, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l34(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l34 steps %lld\n", (long long)steps); }
    eq("tail_l34", 0, 10, 0, 1);
    eq("tail_l34", 0, 10, 4, 4);
    eq("tail_l34", 1, 1, 0, 1);
    eq("tail_l34", 2, 2, 0, 4);
    eq("tail_l34", 3, 5, 0, 2);
    eq("tail_l34", 3, 5, 2, 2);
    eq("tail_l34", 4, 4, 0, 2);
    eq("tail_l34", 5, 6, 0, 2);
    eq("tail_l34", 5, 6, 2, 2);
    eq("tail_l34", 6, 8, 0, 2);
    eq("tail_l34", 6, 8, 2, 2);
    eq("tail_l34", 7, 7, 0, 1);
    eq("tail_l34", 8, 3, 0, 2);
    eq("tail_l34", 8, 3, 2, 2);
    eq("tail_l34", 9, 9, 0, 8);
    eq("tail_l34", 10, 0, 0, 1);
    eq("tail_l34", 10, 0, 4, 4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_o34(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o34 steps %lld\n", (long long)steps); }
    eq("tail_o34", 0, 0, 0, 1);
    eq("tail_o34", 0, 0, 4, 4);
    eq("tail_o34", 1, 1, 0, 1);
    eq("tail_o34", 2, 2, 0, 4);
    eq("tail_o34", 3, 6, 0, 2);
    eq("tail_o34", 3, 6, 2, 2);
    eq("tail_o34", 4, 4, 0, 2);
    eq("tail_o34", 5, 8, 0, 2);
    eq("tail_o34", 5, 8, 2, 2);
    eq("tail_o34", 6, 3, 0, 2);
    eq("tail_o34", 6, 3, 2, 2);
    eq("tail_o34", 7, 7, 0, 1);
    eq("tail_o34", 8, 5, 0, 2);
    eq("tail_o34", 8, 5, 2, 2);
    eq("tail_o34", 9, 9, 0, 8);
    eq("tail_o34", 10, 10, 0, 1);
    eq("tail_o34", 10, 10, 4, 4);
  }
  { S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { int8_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { float a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { S11 a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { uint16_t a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { S11 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { S11 a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { S20 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { S11 a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { int64_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { S26 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  steps = -1; tail_l34(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l34\n"); }
  steps = -1; tail_o34(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o34 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
void tail_c35(int64_t n, int8_t a0, _Bool a1, double a2, int64_t a3, void * a4, float a5, void * a6, uint16_t a7, int8_t a8, int32_t a9, S20 a10) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); }
void tail_f35(int64_t n, int8_t a0, int64_t a1, void * a2, _Bool a3, uint16_t a4, double a5, S20 a6, int32_t a7, float a8, void * a9, int8_t a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34);
void tail_l35(int64_t n, int8_t a0, _Bool a1, double a2, int64_t a3, void * a4, float a5, void * a6, uint16_t a7, int8_t a8, int32_t a9, S20 a10);
void tail_o35(int64_t n, int8_t a0, _Bool a1, double a2, int64_t a3, void * a4, float a5, void * a6, uint16_t a7, int8_t a8, int32_t a9, S20 a10);
static void t35(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 0);
    put(1, 0, 1, 1);
    put(2, 0, 8, 0);
    put(3, 0, 8, 0);
    put(4, 0, 8, 0);
    put(5, 0, 4, 0);
    put(6, 0, 8, 0);
    put(7, 0, 2, 0);
    put(8, 0, 1, 0);
    put(9, 0, 4, 0);
    put(10, 0, 1, 0);
    int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    _Bool a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    double a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    int64_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    void * a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    float a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    void * a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    int8_t a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    int32_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    S20 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_f35(7, a8, a3, a4, a1, a7, a2, a10, a9, a5, a6, a0, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k);
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f35 steps %lld\n", (long long)steps); }
    eq("tail_f35", 0, 0, 0, 1);
    eq("tail_f35", 1, 1, 0, 1);
    eq("tail_f35", 2, 2, 0, 8);
    eq("tail_f35", 3, 3, 0, 8);
    eq("tail_f35", 4, 4, 0, 8);
    eq("tail_f35", 5, 5, 0, 4);
    eq("tail_f35", 6, 6, 0, 8);
    eq("tail_f35", 7, 7, 0, 2);
    eq("tail_f35", 8, 8, 0, 1);
    eq("tail_f35", 9, 9, 0, 4);
    eq("tail_f35", 10, 10, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l35(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l35 steps %lld\n", (long long)steps); }
    eq("tail_l35", 0, 0, 0, 1);
    eq("tail_l35", 1, 1, 0, 1);
    eq("tail_l35", 2, 2, 0, 8);
    eq("tail_l35", 3, 3, 0, 8);
    eq("tail_l35", 4, 4, 0, 8);
    eq("tail_l35", 5, 5, 0, 4);
    eq("tail_l35", 6, 6, 0, 8);
    eq("tail_l35", 7, 7, 0, 2);
    eq("tail_l35", 8, 8, 0, 1);
    eq("tail_l35", 9, 9, 0, 4);
    eq("tail_l35", 10, 10, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l35(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l35 steps %lld\n", (long long)steps); }
    eq("tail_l35", 0, 8, 0, 1);
    eq("tail_l35", 1, 1, 0, 1);
    eq("tail_l35", 2, 2, 0, 8);
    eq("tail_l35", 3, 3, 0, 8);
    eq("tail_l35", 4, 6, 0, 8);
    eq("tail_l35", 5, 5, 0, 4);
    eq("tail_l35", 6, 4, 0, 8);
    eq("tail_l35", 7, 7, 0, 2);
    eq("tail_l35", 8, 0, 0, 1);
    eq("tail_l35", 9, 9, 0, 4);
    eq("tail_l35", 10, 10, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l35(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l35 steps %lld\n", (long long)steps); }
    eq("tail_l35", 0, 0, 0, 1);
    eq("tail_l35", 1, 1, 0, 1);
    eq("tail_l35", 2, 2, 0, 8);
    eq("tail_l35", 3, 3, 0, 8);
    eq("tail_l35", 4, 4, 0, 8);
    eq("tail_l35", 5, 5, 0, 4);
    eq("tail_l35", 6, 6, 0, 8);
    eq("tail_l35", 7, 7, 0, 2);
    eq("tail_l35", 8, 8, 0, 1);
    eq("tail_l35", 9, 9, 0, 4);
    eq("tail_l35", 10, 10, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_l35(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l35 steps %lld\n", (long long)steps); }
    eq("tail_l35", 0, 8, 0, 1);
    eq("tail_l35", 1, 1, 0, 1);
    eq("tail_l35", 2, 2, 0, 8);
    eq("tail_l35", 3, 3, 0, 8);
    eq("tail_l35", 4, 6, 0, 8);
    eq("tail_l35", 5, 5, 0, 4);
    eq("tail_l35", 6, 4, 0, 8);
    eq("tail_l35", 7, 7, 0, 2);
    eq("tail_l35", 8, 0, 0, 1);
    eq("tail_l35", 9, 9, 0, 4);
    eq("tail_l35", 10, 10, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    tail_o35(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10);
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o35 steps %lld\n", (long long)steps); }
    eq("tail_o35", 0, 0, 0, 1);
    eq("tail_o35", 1, 1, 0, 1);
    eq("tail_o35", 2, 2, 0, 8);
    eq("tail_o35", 3, 3, 0, 8);
    eq("tail_o35", 4, 4, 0, 8);
    eq("tail_o35", 5, 5, 0, 4);
    eq("tail_o35", 6, 6, 0, 8);
    eq("tail_o35", 7, 7, 0, 2);
    eq("tail_o35", 8, 8, 0, 1);
    eq("tail_o35", 9, 9, 0, 4);
    eq("tail_o35", 10, 10, 0, 1);
  }
  { int8_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { _Bool a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { double a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { int64_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { void * a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { float a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { void * a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { uint16_t a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { int8_t a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { int32_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { S20 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  steps = -1; tail_l35(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l35\n"); }
  steps = -1; tail_o35(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o35 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
S25 tail_c36(int64_t n, int32_t a0, S20 a1, int32_t a2, int32_t a3, _Bool a4, S20 a5, void * a6, S11 a7, void * a8, _Bool a9, int64_t a10, float a11, S26 a12, int32_t a13) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); memcpy(tail_out_buf + 11264, &a11, sizeof a11); memcpy(tail_out_buf + 12288, &a12, sizeof a12); memcpy(tail_out_buf + 13312, &a13, sizeof a13); S25 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
S25 tail_f36(int64_t n, int32_t a0, S20 a1, int32_t a2, int32_t a3, _Bool a4, S20 a5, void * a6, S11 a7, void * a8, _Bool a9, int64_t a10, float a11, S26 a12, int32_t a13);
S25 tail_l36(int64_t n, int32_t a0, S20 a1, int32_t a2, int32_t a3, _Bool a4, S20 a5, void * a6, S11 a7, void * a8, _Bool a9, int64_t a10, float a11, S26 a12, int32_t a13);
S25 tail_o36(int64_t n, int32_t a0, S20 a1, int32_t a2, int32_t a3, _Bool a4, S20 a5, void * a6, S11 a7, void * a8, _Bool a9, int64_t a10, float a11, S26 a12, int32_t a13);
static void t36(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 4, 0);
    put(1, 0, 1, 0);
    put(2, 0, 4, 0);
    put(3, 0, 4, 0);
    put(4, 0, 1, 1);
    put(5, 0, 1, 0);
    put(6, 0, 8, 0);
    put(7, 0, 2, 0);
    put(7, 2, 2, 0);
    put(8, 0, 8, 0);
    put(9, 0, 1, 1);
    put(10, 0, 8, 0);
    put(11, 0, 4, 0);
    put(12, 0, 1, 1);
    put(12, 4, 4, 0);
    put(13, 0, 4, 0);
    put(25, 0, 16, 0);
    int32_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    int32_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    _Bool a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    S20 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    void * a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    S11 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    void * a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    _Bool a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    int64_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    float a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
    S26 a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
    int32_t a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_f36(7, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f36 steps %lld\n", (long long)steps); }
    eq("tail_f36", 0, 0, 0, 4);
    eq("tail_f36", 1, 1, 0, 1);
    eq("tail_f36", 2, 2, 0, 4);
    eq("tail_f36", 3, 3, 0, 4);
    eq("tail_f36", 4, 4, 0, 1);
    eq("tail_f36", 5, 5, 0, 1);
    eq("tail_f36", 6, 6, 0, 8);
    eq("tail_f36", 7, 7, 0, 2);
    eq("tail_f36", 7, 7, 2, 2);
    eq("tail_f36", 8, 8, 0, 8);
    eq("tail_f36", 9, 9, 0, 1);
    eq("tail_f36", 10, 10, 0, 8);
    eq("tail_f36", 11, 11, 0, 4);
    eq("tail_f36", 12, 12, 0, 1);
    eq("tail_f36", 12, 12, 4, 4);
    eq("tail_f36", 13, 13, 0, 4);
    eq("tail_f36", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_l36(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l36 steps %lld\n", (long long)steps); }
    eq("tail_l36", 0, 0, 0, 4);
    eq("tail_l36", 1, 1, 0, 1);
    eq("tail_l36", 2, 2, 0, 4);
    eq("tail_l36", 3, 3, 0, 4);
    eq("tail_l36", 4, 4, 0, 1);
    eq("tail_l36", 5, 5, 0, 1);
    eq("tail_l36", 6, 6, 0, 8);
    eq("tail_l36", 7, 7, 0, 2);
    eq("tail_l36", 7, 7, 2, 2);
    eq("tail_l36", 8, 8, 0, 8);
    eq("tail_l36", 9, 9, 0, 1);
    eq("tail_l36", 10, 10, 0, 8);
    eq("tail_l36", 11, 11, 0, 4);
    eq("tail_l36", 12, 12, 0, 1);
    eq("tail_l36", 12, 12, 4, 4);
    eq("tail_l36", 13, 13, 0, 4);
    eq("tail_l36", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_l36(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l36 steps %lld\n", (long long)steps); }
    eq("tail_l36", 0, 2, 0, 4);
    eq("tail_l36", 1, 5, 0, 1);
    eq("tail_l36", 2, 3, 0, 4);
    eq("tail_l36", 3, 13, 0, 4);
    eq("tail_l36", 4, 4, 0, 1);
    eq("tail_l36", 5, 1, 0, 1);
    eq("tail_l36", 6, 8, 0, 8);
    eq("tail_l36", 7, 7, 0, 2);
    eq("tail_l36", 7, 7, 2, 2);
    eq("tail_l36", 8, 6, 0, 8);
    eq("tail_l36", 9, 9, 0, 1);
    eq("tail_l36", 10, 10, 0, 8);
    eq("tail_l36", 11, 11, 0, 4);
    eq("tail_l36", 12, 12, 0, 1);
    eq("tail_l36", 12, 12, 4, 4);
    eq("tail_l36", 13, 0, 0, 4);
    eq("tail_l36", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_l36(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l36 steps %lld\n", (long long)steps); }
    eq("tail_l36", 0, 3, 0, 4);
    eq("tail_l36", 1, 1, 0, 1);
    eq("tail_l36", 2, 13, 0, 4);
    eq("tail_l36", 3, 0, 0, 4);
    eq("tail_l36", 4, 4, 0, 1);
    eq("tail_l36", 5, 5, 0, 1);
    eq("tail_l36", 6, 6, 0, 8);
    eq("tail_l36", 7, 7, 0, 2);
    eq("tail_l36", 7, 7, 2, 2);
    eq("tail_l36", 8, 8, 0, 8);
    eq("tail_l36", 9, 9, 0, 1);
    eq("tail_l36", 10, 10, 0, 8);
    eq("tail_l36", 11, 11, 0, 4);
    eq("tail_l36", 12, 12, 0, 1);
    eq("tail_l36", 12, 12, 4, 4);
    eq("tail_l36", 13, 2, 0, 4);
    eq("tail_l36", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_l36(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l36 steps %lld\n", (long long)steps); }
    eq("tail_l36", 0, 2, 0, 4);
    eq("tail_l36", 1, 5, 0, 1);
    eq("tail_l36", 2, 3, 0, 4);
    eq("tail_l36", 3, 13, 0, 4);
    eq("tail_l36", 4, 4, 0, 1);
    eq("tail_l36", 5, 1, 0, 1);
    eq("tail_l36", 6, 8, 0, 8);
    eq("tail_l36", 7, 7, 0, 2);
    eq("tail_l36", 7, 7, 2, 2);
    eq("tail_l36", 8, 6, 0, 8);
    eq("tail_l36", 9, 9, 0, 1);
    eq("tail_l36", 10, 10, 0, 8);
    eq("tail_l36", 11, 11, 0, 4);
    eq("tail_l36", 12, 12, 0, 1);
    eq("tail_l36", 12, 12, 4, 4);
    eq("tail_l36", 13, 0, 0, 4);
    eq("tail_l36", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { S25 r = tail_o36(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o36 steps %lld\n", (long long)steps); }
    eq("tail_o36", 0, 3, 0, 4);
    eq("tail_o36", 1, 1, 0, 1);
    eq("tail_o36", 2, 13, 0, 4);
    eq("tail_o36", 3, 0, 0, 4);
    eq("tail_o36", 4, 4, 0, 1);
    eq("tail_o36", 5, 5, 0, 1);
    eq("tail_o36", 6, 6, 0, 8);
    eq("tail_o36", 7, 7, 0, 2);
    eq("tail_o36", 7, 7, 2, 2);
    eq("tail_o36", 8, 8, 0, 8);
    eq("tail_o36", 9, 9, 0, 1);
    eq("tail_o36", 10, 10, 0, 8);
    eq("tail_o36", 11, 11, 0, 4);
    eq("tail_o36", 12, 12, 0, 1);
    eq("tail_o36", 12, 12, 4, 4);
    eq("tail_o36", 13, 2, 0, 4);
    eq("tail_o36", 25, 25, 0, 16);
  }
  { int32_t a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { int32_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { int32_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { _Bool a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { S20 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { void * a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { S11 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { void * a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { _Bool a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { int64_t a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  { float a11; memcpy(&a11, tail_in_buf + 11264, sizeof a11);
  { S26 a12; memcpy(&a12, tail_in_buf + 12288, sizeof a12);
  { int32_t a13; memcpy(&a13, tail_in_buf + 13312, sizeof a13);
  steps = -1; tail_l36(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l36\n"); }
  steps = -1; tail_o36(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12, a13); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o36 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
_Bool tail_c37(int64_t n, S26 a0, S20 a1, int8_t a2, int8_t a3, S20 a4) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); _Bool r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
_Bool tail_f37(int64_t n, S26 a0, S20 a1, int8_t a2, int8_t a3, S20 a4);
_Bool tail_l37(int64_t n, S26 a0, S20 a1, int8_t a2, int8_t a3, S20 a4);
_Bool tail_o37(int64_t n, S26 a0, S20 a1, int8_t a2, int8_t a3, S20 a4);
static void t37(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 1);
    put(0, 4, 4, 0);
    put(1, 0, 1, 0);
    put(2, 0, 1, 0);
    put(3, 0, 1, 0);
    put(4, 0, 1, 0);
    put(25, 0, 1, 1);
    S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    int8_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    int8_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_f37(7, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f37 steps %lld\n", (long long)steps); }
    eq("tail_f37", 0, 0, 0, 1);
    eq("tail_f37", 0, 0, 4, 4);
    eq("tail_f37", 1, 1, 0, 1);
    eq("tail_f37", 2, 2, 0, 1);
    eq("tail_f37", 3, 3, 0, 1);
    eq("tail_f37", 4, 4, 0, 1);
    eq("tail_f37", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l37(0, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l37 steps %lld\n", (long long)steps); }
    eq("tail_l37", 0, 0, 0, 1);
    eq("tail_l37", 0, 0, 4, 4);
    eq("tail_l37", 1, 1, 0, 1);
    eq("tail_l37", 2, 2, 0, 1);
    eq("tail_l37", 3, 3, 0, 1);
    eq("tail_l37", 4, 4, 0, 1);
    eq("tail_l37", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l37(1, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l37 steps %lld\n", (long long)steps); }
    eq("tail_l37", 0, 0, 0, 1);
    eq("tail_l37", 0, 0, 4, 4);
    eq("tail_l37", 1, 1, 0, 1);
    eq("tail_l37", 2, 3, 0, 1);
    eq("tail_l37", 3, 2, 0, 1);
    eq("tail_l37", 4, 4, 0, 1);
    eq("tail_l37", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l37(2, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l37 steps %lld\n", (long long)steps); }
    eq("tail_l37", 0, 0, 0, 1);
    eq("tail_l37", 0, 0, 4, 4);
    eq("tail_l37", 1, 1, 0, 1);
    eq("tail_l37", 2, 2, 0, 1);
    eq("tail_l37", 3, 3, 0, 1);
    eq("tail_l37", 4, 4, 0, 1);
    eq("tail_l37", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_l37(5, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l37 steps %lld\n", (long long)steps); }
    eq("tail_l37", 0, 0, 0, 1);
    eq("tail_l37", 0, 0, 4, 4);
    eq("tail_l37", 1, 1, 0, 1);
    eq("tail_l37", 2, 3, 0, 1);
    eq("tail_l37", 3, 2, 0, 1);
    eq("tail_l37", 4, 4, 0, 1);
    eq("tail_l37", 25, 25, 0, 1);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { _Bool r = tail_o37(5, a0, a1, a2, a3, a4); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o37 steps %lld\n", (long long)steps); }
    eq("tail_o37", 0, 0, 0, 1);
    eq("tail_o37", 0, 0, 4, 4);
    eq("tail_o37", 1, 1, 0, 1);
    eq("tail_o37", 2, 2, 0, 1);
    eq("tail_o37", 3, 3, 0, 1);
    eq("tail_o37", 4, 4, 0, 1);
    eq("tail_o37", 25, 25, 0, 1);
  }
  { S26 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { S20 a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { int8_t a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { int8_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  steps = -1; tail_l37(1000000, a0, a1, a2, a3, a4); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l37\n"); }
  steps = -1; tail_o37(1000001, a0, a1, a2, a3, a4); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o37 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
}
__int128 tail_c38(int64_t n, _Bool a0, void * a1, void * a2, int32_t a3, S20 a4, S26 a5, double a6, S20 a7) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); __int128 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
__int128 tail_f38(int64_t n, _Bool a0, void * a1, void * a2, int32_t a3, S20 a4, S26 a5, double a6, S20 a7);
__int128 tail_l38(int64_t n, _Bool a0, void * a1, void * a2, int32_t a3, S20 a4, S26 a5, double a6, S20 a7);
__int128 tail_o38(int64_t n, _Bool a0, void * a1, void * a2, int32_t a3, S20 a4, S26 a5, double a6, S20 a7);
static void t38(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 1, 1);
    put(1, 0, 8, 0);
    put(2, 0, 8, 0);
    put(3, 0, 4, 0);
    put(4, 0, 1, 0);
    put(5, 0, 1, 1);
    put(5, 4, 4, 0);
    put(6, 0, 8, 0);
    put(7, 0, 1, 0);
    put(25, 0, 16, 0);
    _Bool a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    void * a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    int32_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    S26 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    double a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    S20 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { __int128 r = tail_f38(7, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f38 steps %lld\n", (long long)steps); }
    eq("tail_f38", 0, 0, 0, 1);
    eq("tail_f38", 1, 1, 0, 8);
    eq("tail_f38", 2, 2, 0, 8);
    eq("tail_f38", 3, 3, 0, 4);
    eq("tail_f38", 4, 4, 0, 1);
    eq("tail_f38", 5, 5, 0, 1);
    eq("tail_f38", 5, 5, 4, 4);
    eq("tail_f38", 6, 6, 0, 8);
    eq("tail_f38", 7, 7, 0, 1);
    eq("tail_f38", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { __int128 r = tail_l38(0, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l38 steps %lld\n", (long long)steps); }
    eq("tail_l38", 0, 0, 0, 1);
    eq("tail_l38", 1, 1, 0, 8);
    eq("tail_l38", 2, 2, 0, 8);
    eq("tail_l38", 3, 3, 0, 4);
    eq("tail_l38", 4, 4, 0, 1);
    eq("tail_l38", 5, 5, 0, 1);
    eq("tail_l38", 5, 5, 4, 4);
    eq("tail_l38", 6, 6, 0, 8);
    eq("tail_l38", 7, 7, 0, 1);
    eq("tail_l38", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { __int128 r = tail_l38(1, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l38 steps %lld\n", (long long)steps); }
    eq("tail_l38", 0, 0, 0, 1);
    eq("tail_l38", 1, 2, 0, 8);
    eq("tail_l38", 2, 1, 0, 8);
    eq("tail_l38", 3, 3, 0, 4);
    eq("tail_l38", 4, 4, 0, 1);
    eq("tail_l38", 5, 5, 0, 1);
    eq("tail_l38", 5, 5, 4, 4);
    eq("tail_l38", 6, 6, 0, 8);
    eq("tail_l38", 7, 7, 0, 1);
    eq("tail_l38", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { __int128 r = tail_l38(2, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l38 steps %lld\n", (long long)steps); }
    eq("tail_l38", 0, 0, 0, 1);
    eq("tail_l38", 1, 1, 0, 8);
    eq("tail_l38", 2, 2, 0, 8);
    eq("tail_l38", 3, 3, 0, 4);
    eq("tail_l38", 4, 4, 0, 1);
    eq("tail_l38", 5, 5, 0, 1);
    eq("tail_l38", 5, 5, 4, 4);
    eq("tail_l38", 6, 6, 0, 8);
    eq("tail_l38", 7, 7, 0, 1);
    eq("tail_l38", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { __int128 r = tail_l38(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l38 steps %lld\n", (long long)steps); }
    eq("tail_l38", 0, 0, 0, 1);
    eq("tail_l38", 1, 2, 0, 8);
    eq("tail_l38", 2, 1, 0, 8);
    eq("tail_l38", 3, 3, 0, 4);
    eq("tail_l38", 4, 4, 0, 1);
    eq("tail_l38", 5, 5, 0, 1);
    eq("tail_l38", 5, 5, 4, 4);
    eq("tail_l38", 6, 6, 0, 8);
    eq("tail_l38", 7, 7, 0, 1);
    eq("tail_l38", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { __int128 r = tail_o38(5, a0, a1, a2, a3, a4, a5, a6, a7); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o38 steps %lld\n", (long long)steps); }
    eq("tail_o38", 0, 0, 0, 1);
    eq("tail_o38", 1, 1, 0, 8);
    eq("tail_o38", 2, 2, 0, 8);
    eq("tail_o38", 3, 3, 0, 4);
    eq("tail_o38", 4, 4, 0, 1);
    eq("tail_o38", 5, 5, 0, 1);
    eq("tail_o38", 5, 5, 4, 4);
    eq("tail_o38", 6, 6, 0, 8);
    eq("tail_o38", 7, 7, 0, 1);
    eq("tail_o38", 25, 25, 0, 16);
  }
  { _Bool a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { void * a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { void * a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { int32_t a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { S20 a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { S26 a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { double a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { S20 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  steps = -1; tail_l38(1000000, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l38\n"); }
  steps = -1; tail_o38(1000001, a0, a1, a2, a3, a4, a5, a6, a7); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o38 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
}
v4f32 tail_c39(int64_t n, S11 a0, int8_t a1, _Bool a2, void * a3, _Bool a4, uint16_t a5, int32_t a6, S26 a7, int32_t a8, uint16_t a9, S20 a10) { steps = n; memcpy(tail_out_buf + 0, &a0, sizeof a0); memcpy(tail_out_buf + 1024, &a1, sizeof a1); memcpy(tail_out_buf + 2048, &a2, sizeof a2); memcpy(tail_out_buf + 3072, &a3, sizeof a3); memcpy(tail_out_buf + 4096, &a4, sizeof a4); memcpy(tail_out_buf + 5120, &a5, sizeof a5); memcpy(tail_out_buf + 6144, &a6, sizeof a6); memcpy(tail_out_buf + 7168, &a7, sizeof a7); memcpy(tail_out_buf + 8192, &a8, sizeof a8); memcpy(tail_out_buf + 9216, &a9, sizeof a9); memcpy(tail_out_buf + 10240, &a10, sizeof a10); v4f32 r; memcpy(&r, tail_in_buf + 25600, sizeof r); return r; }
v4f32 tail_f39(int64_t n, S11 a0, _Bool a1, uint16_t a2, uint16_t a3, _Bool a4, int8_t a5, void * a6, S26 a7, int32_t a8, int32_t a9, S20 a10, int64_t a11, int64_t a12, int64_t a13, int64_t a14, int64_t a15, int64_t a16, int64_t a17, int64_t a18, int64_t a19, int64_t a20, int64_t a21, int64_t a22, int64_t a23, int64_t a24, int64_t a25, int64_t a26, int64_t a27, int64_t a28, int64_t a29, int64_t a30, int64_t a31, int64_t a32, int64_t a33, int64_t a34);
v4f32 tail_l39(int64_t n, S11 a0, int8_t a1, _Bool a2, void * a3, _Bool a4, uint16_t a5, int32_t a6, S26 a7, int32_t a8, uint16_t a9, S20 a10);
v4f32 tail_o39(int64_t n, S11 a0, int8_t a1, _Bool a2, void * a3, _Bool a4, uint16_t a5, int32_t a6, S26 a7, int32_t a8, uint16_t a9, S20 a10);
static void t39(void) {
  for (int k = 0; k < 3; k++) {
    put(0, 0, 2, 0);
    put(0, 2, 2, 0);
    put(1, 0, 1, 0);
    put(2, 0, 1, 1);
    put(3, 0, 8, 0);
    put(4, 0, 1, 1);
    put(5, 0, 2, 0);
    put(6, 0, 4, 0);
    put(7, 0, 1, 1);
    put(7, 4, 4, 0);
    put(8, 0, 4, 0);
    put(9, 0, 2, 0);
    put(10, 0, 1, 0);
    put(25, 0, 16, 0);
    S11 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
    int8_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
    _Bool a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
    void * a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
    _Bool a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
    uint16_t a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
    int32_t a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
    S26 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
    int32_t a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
    uint16_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
    S20 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_f39(7, a0, a2, a5, a9, a4, a1, a3, a7, a6, a8, a10, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k, k); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 8) { if (bad++ < 10) printf("FAIL tail_f39 steps %lld\n", (long long)steps); }
    eq("tail_f39", 0, 0, 0, 2);
    eq("tail_f39", 0, 0, 2, 2);
    eq("tail_f39", 1, 1, 0, 1);
    eq("tail_f39", 2, 2, 0, 1);
    eq("tail_f39", 3, 3, 0, 8);
    eq("tail_f39", 4, 4, 0, 1);
    eq("tail_f39", 5, 5, 0, 2);
    eq("tail_f39", 6, 6, 0, 4);
    eq("tail_f39", 7, 7, 0, 1);
    eq("tail_f39", 7, 7, 4, 4);
    eq("tail_f39", 8, 8, 0, 4);
    eq("tail_f39", 9, 9, 0, 2);
    eq("tail_f39", 10, 10, 0, 1);
    eq("tail_f39", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l39(0, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l39 steps %lld\n", (long long)steps); }
    eq("tail_l39", 0, 0, 0, 2);
    eq("tail_l39", 0, 0, 2, 2);
    eq("tail_l39", 1, 1, 0, 1);
    eq("tail_l39", 2, 2, 0, 1);
    eq("tail_l39", 3, 3, 0, 8);
    eq("tail_l39", 4, 4, 0, 1);
    eq("tail_l39", 5, 5, 0, 2);
    eq("tail_l39", 6, 6, 0, 4);
    eq("tail_l39", 7, 7, 0, 1);
    eq("tail_l39", 7, 7, 4, 4);
    eq("tail_l39", 8, 8, 0, 4);
    eq("tail_l39", 9, 9, 0, 2);
    eq("tail_l39", 10, 10, 0, 1);
    eq("tail_l39", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l39(1, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l39 steps %lld\n", (long long)steps); }
    eq("tail_l39", 0, 0, 0, 2);
    eq("tail_l39", 0, 0, 2, 2);
    eq("tail_l39", 1, 1, 0, 1);
    eq("tail_l39", 2, 4, 0, 1);
    eq("tail_l39", 3, 3, 0, 8);
    eq("tail_l39", 4, 2, 0, 1);
    eq("tail_l39", 5, 9, 0, 2);
    eq("tail_l39", 6, 8, 0, 4);
    eq("tail_l39", 7, 7, 0, 1);
    eq("tail_l39", 7, 7, 4, 4);
    eq("tail_l39", 8, 6, 0, 4);
    eq("tail_l39", 9, 5, 0, 2);
    eq("tail_l39", 10, 10, 0, 1);
    eq("tail_l39", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l39(2, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l39 steps %lld\n", (long long)steps); }
    eq("tail_l39", 0, 0, 0, 2);
    eq("tail_l39", 0, 0, 2, 2);
    eq("tail_l39", 1, 1, 0, 1);
    eq("tail_l39", 2, 2, 0, 1);
    eq("tail_l39", 3, 3, 0, 8);
    eq("tail_l39", 4, 4, 0, 1);
    eq("tail_l39", 5, 5, 0, 2);
    eq("tail_l39", 6, 6, 0, 4);
    eq("tail_l39", 7, 7, 0, 1);
    eq("tail_l39", 7, 7, 4, 4);
    eq("tail_l39", 8, 8, 0, 4);
    eq("tail_l39", 9, 9, 0, 2);
    eq("tail_l39", 10, 10, 0, 1);
    eq("tail_l39", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_l39(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_l39 steps %lld\n", (long long)steps); }
    eq("tail_l39", 0, 0, 0, 2);
    eq("tail_l39", 0, 0, 2, 2);
    eq("tail_l39", 1, 1, 0, 1);
    eq("tail_l39", 2, 4, 0, 1);
    eq("tail_l39", 3, 3, 0, 8);
    eq("tail_l39", 4, 2, 0, 1);
    eq("tail_l39", 5, 9, 0, 2);
    eq("tail_l39", 6, 8, 0, 4);
    eq("tail_l39", 7, 7, 0, 1);
    eq("tail_l39", 7, 7, 4, 4);
    eq("tail_l39", 8, 6, 0, 4);
    eq("tail_l39", 9, 5, 0, 2);
    eq("tail_l39", 10, 10, 0, 1);
    eq("tail_l39", 25, 25, 0, 16);
    memset(tail_out_buf, 0xa5, sizeof tail_out_buf); steps = -1;
    { v4f32 r = tail_o39(5, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); memcpy(tail_out_buf + 25600, &r, sizeof r); }
    checks++; if (steps != 1) { if (bad++ < 10) printf("FAIL tail_o39 steps %lld\n", (long long)steps); }
    eq("tail_o39", 0, 0, 0, 2);
    eq("tail_o39", 0, 0, 2, 2);
    eq("tail_o39", 1, 1, 0, 1);
    eq("tail_o39", 2, 2, 0, 1);
    eq("tail_o39", 3, 3, 0, 8);
    eq("tail_o39", 4, 4, 0, 1);
    eq("tail_o39", 5, 5, 0, 2);
    eq("tail_o39", 6, 6, 0, 4);
    eq("tail_o39", 7, 7, 0, 1);
    eq("tail_o39", 7, 7, 4, 4);
    eq("tail_o39", 8, 8, 0, 4);
    eq("tail_o39", 9, 9, 0, 2);
    eq("tail_o39", 10, 10, 0, 1);
    eq("tail_o39", 25, 25, 0, 16);
  }
  { S11 a0; memcpy(&a0, tail_in_buf + 0, sizeof a0);
  { int8_t a1; memcpy(&a1, tail_in_buf + 1024, sizeof a1);
  { _Bool a2; memcpy(&a2, tail_in_buf + 2048, sizeof a2);
  { void * a3; memcpy(&a3, tail_in_buf + 3072, sizeof a3);
  { _Bool a4; memcpy(&a4, tail_in_buf + 4096, sizeof a4);
  { uint16_t a5; memcpy(&a5, tail_in_buf + 5120, sizeof a5);
  { int32_t a6; memcpy(&a6, tail_in_buf + 6144, sizeof a6);
  { S26 a7; memcpy(&a7, tail_in_buf + 7168, sizeof a7);
  { int32_t a8; memcpy(&a8, tail_in_buf + 8192, sizeof a8);
  { uint16_t a9; memcpy(&a9, tail_in_buf + 9216, sizeof a9);
  { S20 a10; memcpy(&a10, tail_in_buf + 10240, sizeof a10);
  steps = -1; tail_l39(1000000, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_l39\n"); }
  steps = -1; tail_o39(1000001, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10); checks++; if (steps != 1) { bad++; printf("FAIL deep tail_o39 %lld\n", (long long)steps); }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
  }
}
int main(void) {
  t0();
  t1();
  t2();
  t3();
  t4();
  t5();
  t6();
  t7();
  t8();
  t9();
  t10();
  t11();
  t12();
  t13();
  t14();
  t15();
  t16();
  t17();
  t18();
  t19();
  t20();
  t21();
  t22();
  t23();
  t24();
  t25();
  t26();
  t27();
  t28();
  t29();
  t30();
  t31();
  t32();
  t33();
  t34();
  t35();
  t36();
  t37();
  t38();
  t39();
  printf("%d checks, %d failures\n", checks, bad);
  return bad != 0;
}
