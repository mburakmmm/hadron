#include <stdint.h>
#include <stdio.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <pthread.h>
#endif
typedef struct { double v0[5]; uint16_t v1[1]; uint64_t v2[1]; uint16_t v3[1]; uint16_t v4[40]; uint32_t v5[1]; uint32_t v6[40]; uint64_t v7[1]; uint8_t v8[5]; uint64_t v9[5]; double v10[1]; uint32_t v11[5]; } S;
extern uint64_t tls_plain; uint64_t tls_out(uint64_t a) { return a * 3 + 1; }
static uint64_t bits(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
void *tls_at0(void);
extern _Thread_local uint16_t tv1[1];
void *tls_at1(void);
_Alignas(16) _Thread_local uint64_t tv2[1] = {74};
void *tls_at2(void);
void *tls_at3(void);
extern _Thread_local uint16_t tv4[40];
void *tls_at4(void);
_Alignas(16) _Thread_local uint32_t tv5[1] = {0};
void *tls_at5(void);
void *tls_at6(void);
extern _Thread_local uint64_t tv7[1];
void *tls_at7(void);
_Alignas(16) _Thread_local uint8_t tv8[5] = {0};
void *tls_at8(void);
void *tls_at9(void);
extern _Thread_local double tv10[1];
void *tls_at10(void);
_Alignas(16) _Thread_local uint32_t tv11[5] = {14, 76, 96, 48, 38};
void *tls_at11(void);
uint64_t tls_f0(uint64_t n, uint64_t a0, double x0, double x1, double x2, double x3, double x4, double x5);
static uint64_t cf0(S *s, uint64_t n, uint64_t a0, double x0, double x1, double x2, double x3, double x4, double x5) { uint64_t h = 17, i = 0; do {
  h = h * 31 + s->v3[0];
  h ^= a0;
  s->v3[0] = (uint16_t)h;
  h = h * 31 + s->v5[0];
  h ^= a0;
  s->v5[0] = (uint32_t)h;
  i++; } while (i < n); return h; }
uint64_t tls_f1(uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, double x0, double x1, double x2, double x3);
static uint64_t cf1(S *s, uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, double x0, double x1, double x2, double x3) { uint64_t h = 17, i = 0; do {
  h = h * 31 + s->v1[0];
  h ^= a5;
  s->v1[0] = (uint16_t)h;
  h = h * 31 + s->v7[0];
  h ^= a5;
  s->v7[0] = (uint64_t)h;
  h = tls_out(h);
  h = h * 31 + s->v9[i & 3];
  h ^= a3;
  s->v9[i & 3] = (uint64_t)h;
  h = tls_out(h);
  i++; } while (i < n); return h; }
uint64_t tls_f2(uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, uint64_t a8, uint64_t a9, uint64_t a10, uint64_t a11, double x0, double x1, double x2, double x3, double x4, double x5, double x6, double x7, double x8);
static uint64_t cf2(S *s, uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, uint64_t a8, uint64_t a9, uint64_t a10, uint64_t a11, double x0, double x1, double x2, double x3, double x4, double x5, double x6, double x7, double x8) { uint64_t h = 17, i = 0; do {
  h = h * 31 + s->v4[i & 31];
  h ^= a6;
  s->v4[i & 31] = (uint16_t)h;
  h = tls_out(h);
  s->v10[0] += x5;
  h = h * 31 + bits(s->v10[0]);
  h ^= a7;
  h = h * 31 + s->v2[0];
  h ^= a10;
  s->v2[0] = (uint64_t)h;
  h = h * 31 + s->v6[i & 31];
  h ^= a6;
  s->v6[i & 31] = (uint32_t)h;
  i++; } while (i < n); return h; }
uint64_t tls_f3(uint64_t n, uint64_t a0, double x0, double x1, double x2, double x3, double x4, double x5);
static uint64_t cf3(S *s, uint64_t n, uint64_t a0, double x0, double x1, double x2, double x3, double x4, double x5) { uint64_t h = 17, i = 0; do {
  h = h * 31 + s->v2[0];
  h ^= a0;
  s->v2[0] = (uint64_t)h;
  h = h * 31 + s->v7[0];
  h ^= a0;
  s->v7[0] = (uint64_t)h;
  h = h * 31 + s->v4[i & 31];
  h ^= a0;
  s->v4[i & 31] = (uint16_t)h;
  h = tls_out(h);
  h = h * 31 + s->v8[3];
  h ^= a0;
  s->v8[3] = (uint8_t)h;
  h = tls_out(h);
  i++; } while (i < n); return h; }
uint64_t tls_f4(uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, double x0, double x1, double x2, double x3);
static uint64_t cf4(S *s, uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, double x0, double x1, double x2, double x3) { uint64_t h = 17, i = 0; do {
  h = h * 31 + s->v8[2];
  h ^= a1;
  s->v8[2] = (uint8_t)h;
  h = h * 31 + s->v5[0];
  h ^= a4;
  s->v5[0] = (uint32_t)h;
  h = h * 31 + s->v11[3];
  h ^= a4;
  s->v11[3] = (uint32_t)h;
  h = h * 31 + s->v11[2];
  h ^= a2;
  s->v11[2] = (uint32_t)h;
  s->v0[i & 3] += x2;
  h = h * 31 + bits(s->v0[i & 3]);
  h ^= a4;
  h = h * 31 + s->v7[0];
  h ^= a5;
  s->v7[0] = (uint64_t)h;
  i++; } while (i < n); return h; }
uint64_t tls_f5(uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, uint64_t a8, uint64_t a9, uint64_t a10, double x0, double x1, double x2, double x3, double x4);
static uint64_t cf5(S *s, uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, uint64_t a8, uint64_t a9, uint64_t a10, double x0, double x1, double x2, double x3, double x4) { uint64_t h = 17, i = 0; do {
  h = h * 31 + s->v6[i & 31];
  h ^= a2;
  s->v6[i & 31] = (uint32_t)h;
  h = h * 31 + s->v11[i & 3];
  h ^= a5;
  s->v11[i & 3] = (uint32_t)h;
  h = h * 31 + s->v8[i & 3];
  h ^= a2;
  s->v8[i & 3] = (uint8_t)h;
  h = tls_out(h);
  h = h * 31 + s->v5[0];
  h ^= a4;
  s->v5[0] = (uint32_t)h;
  h = h * 31 + s->v11[3];
  h ^= a2;
  s->v11[3] = (uint32_t)h;
  h = h * 31 + s->v9[i & 3];
  h ^= a6;
  s->v9[i & 3] = (uint64_t)h;
  h = h * 31 + s->v8[2];
  h ^= a0;
  s->v8[2] = (uint8_t)h;
  h = tls_out(h);
  i++; } while (i < n); return h; }
uint64_t tls_f6(uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, uint64_t a8, uint64_t a9, double x0, double x1, double x2, double x3, double x4, double x5, double x6);
static uint64_t cf6(S *s, uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5, uint64_t a6, uint64_t a7, uint64_t a8, uint64_t a9, double x0, double x1, double x2, double x3, double x4, double x5, double x6) { uint64_t h = 17, i = 0; do {
  s->v10[0] += x6;
  h = h * 31 + bits(s->v10[0]);
  h ^= a3;
  s->v10[0] += x1;
  h = h * 31 + bits(s->v10[0]);
  h ^= a7;
  h = tls_out(h);
  h = h * 31 + s->v2[0];
  h ^= a5;
  s->v2[0] = (uint64_t)h;
  h = h * 31 + s->v7[0];
  h ^= a8;
  s->v7[0] = (uint64_t)h;
  h = tls_out(h);
  h = h * 31 + s->v7[0];
  h ^= a6;
  s->v7[0] = (uint64_t)h;
  h = h * 31 + s->v1[0];
  h ^= a3;
  s->v1[0] = (uint16_t)h;
  i++; } while (i < n); return h; }
uint64_t tls_f7(uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5);
static uint64_t cf7(S *s, uint64_t n, uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5) { uint64_t h = 17, i = 0; do {
  h = h * 31 + s->v6[26];
  h ^= a0;
  s->v6[26] = (uint32_t)h;
  h = h * 31 + s->v8[i & 3];
  h ^= a0;
  s->v8[i & 3] = (uint8_t)h;
  h = h * 31 + s->v4[i & 31];
  h ^= a4;
  s->v4[i & 31] = (uint16_t)h;
  h = h * 31 + s->v9[i & 3];
  h ^= a2;
  s->v9[i & 3] = (uint64_t)h;
  i++; } while (i < n); return h; }
typedef struct { uint64_t seed; int bad, checks; void *at[12]; } W;
static uint64_t rnd(uint64_t *s) { *s ^= *s << 13; *s ^= *s >> 7; *s ^= *s << 17; return *s * 2685821657736338717ull; }
#define CHECK(c, ...) do { w->checks++; if (!(c) && w->bad++ < 5) { printf("FAIL " __VA_ARGS__); printf("\n"); } } while (0)
static void same(W *w, S *s, int f) {
  CHECK(!memcmp(tls_at0(), s->v0, sizeof s->v0), "f%d v0", f);
  CHECK(!memcmp(tls_at1(), s->v1, sizeof s->v1), "f%d v1", f);
  CHECK(!memcmp(tls_at2(), s->v2, sizeof s->v2), "f%d v2", f);
  CHECK(!memcmp(tls_at3(), s->v3, sizeof s->v3), "f%d v3", f);
  CHECK(!memcmp(tls_at4(), s->v4, sizeof s->v4), "f%d v4", f);
  CHECK(!memcmp(tls_at5(), s->v5, sizeof s->v5), "f%d v5", f);
  CHECK(!memcmp(tls_at6(), s->v6, sizeof s->v6), "f%d v6", f);
  CHECK(!memcmp(tls_at7(), s->v7, sizeof s->v7), "f%d v7", f);
  CHECK(!memcmp(tls_at8(), s->v8, sizeof s->v8), "f%d v8", f);
  CHECK(!memcmp(tls_at9(), s->v9, sizeof s->v9), "f%d v9", f);
  CHECK(!memcmp(tls_at10(), s->v10, sizeof s->v10), "f%d v10", f);
  CHECK(!memcmp(tls_at11(), s->v11, sizeof s->v11), "f%d v11", f);
}
static void work(W *w) { static const S start = {{47.5, 42.0, 34.0, 2.0, 30.0}, {0}, {74}, {0}, {10, 18, 80, 80, 57, 17, 17, 1, 1, 27, 28, 22, 22, 38, 41, 26, 70, 87, 81, 27, 24, 89, 26, 50, 39, 3, 47, 54, 22, 19, 34, 9, 43, 39, 78, 76, 1, 77, 87, 91}, {0}, {0}, {0}, {0}, {2, 58, 6, 91, 24}, {30.0}, {14, 76, 96, 48, 38}}; S s = start; uint64_t r = w->seed; same(w, &s, -1);
  CHECK((uintptr_t)tls_at0() % 16 == 0, "alignment of v0");
  w->at[0] = tls_at0();
  CHECK(tls_at1() == (void *)tv1, "address of v1");
  w->at[1] = tls_at1();
  CHECK(tls_at2() == (void *)tv2, "address of v2");
  CHECK((uintptr_t)tls_at2() % 16 == 0, "alignment of v2");
  w->at[2] = tls_at2();
  w->at[3] = tls_at3();
  CHECK(tls_at4() == (void *)tv4, "address of v4");
  w->at[4] = tls_at4();
  CHECK(tls_at5() == (void *)tv5, "address of v5");
  CHECK((uintptr_t)tls_at5() % 16 == 0, "alignment of v5");
  w->at[5] = tls_at5();
  CHECK((uintptr_t)tls_at6() % 16 == 0, "alignment of v6");
  w->at[6] = tls_at6();
  CHECK(tls_at7() == (void *)tv7, "address of v7");
  w->at[7] = tls_at7();
  CHECK(tls_at8() == (void *)tv8, "address of v8");
  CHECK((uintptr_t)tls_at8() % 16 == 0, "alignment of v8");
  w->at[8] = tls_at8();
  CHECK((uintptr_t)tls_at9() % 16 == 0, "alignment of v9");
  w->at[9] = tls_at9();
  CHECK(tls_at10() == (void *)tv10, "address of v10");
  w->at[10] = tls_at10();
  CHECK(tls_at11() == (void *)tv11, "address of v11");
  CHECK((uintptr_t)tls_at11() % 16 == 0, "alignment of v11");
  w->at[11] = tls_at11();
  for (int round = 0; round < 40; round++) {
    { uint64_t a0 = rnd(&r); double x0 = (double)(rnd(&r) % 1000) / 4; double x1 = (double)(rnd(&r) % 1000) / 4; double x2 = (double)(rnd(&r) % 1000) / 4; double x3 = (double)(rnd(&r) % 1000) / 4; double x4 = (double)(rnd(&r) % 1000) / 4; double x5 = (double)(rnd(&r) % 1000) / 4; uint64_t n = 1 + round % 9; uint64_t e = cf0(&s, n, a0, x0, x1, x2, x3, x4, x5), g = tls_f0(n, a0, x0, x1, x2, x3, x4, x5); CHECK(e == g, "f0 value"); same(w, &s, 0); }
    { uint64_t a0 = rnd(&r); uint64_t a1 = rnd(&r); uint64_t a2 = rnd(&r); uint64_t a3 = rnd(&r); uint64_t a4 = rnd(&r); uint64_t a5 = rnd(&r); double x0 = (double)(rnd(&r) % 1000) / 4; double x1 = (double)(rnd(&r) % 1000) / 4; double x2 = (double)(rnd(&r) % 1000) / 4; double x3 = (double)(rnd(&r) % 1000) / 4; uint64_t n = 1 + round % 9; uint64_t e = cf1(&s, n, a0, a1, a2, a3, a4, a5, x0, x1, x2, x3), g = tls_f1(n, a0, a1, a2, a3, a4, a5, x0, x1, x2, x3); CHECK(e == g, "f1 value"); same(w, &s, 1); }
    { uint64_t a0 = rnd(&r); uint64_t a1 = rnd(&r); uint64_t a2 = rnd(&r); uint64_t a3 = rnd(&r); uint64_t a4 = rnd(&r); uint64_t a5 = rnd(&r); uint64_t a6 = rnd(&r); uint64_t a7 = rnd(&r); uint64_t a8 = rnd(&r); uint64_t a9 = rnd(&r); uint64_t a10 = rnd(&r); uint64_t a11 = rnd(&r); double x0 = (double)(rnd(&r) % 1000) / 4; double x1 = (double)(rnd(&r) % 1000) / 4; double x2 = (double)(rnd(&r) % 1000) / 4; double x3 = (double)(rnd(&r) % 1000) / 4; double x4 = (double)(rnd(&r) % 1000) / 4; double x5 = (double)(rnd(&r) % 1000) / 4; double x6 = (double)(rnd(&r) % 1000) / 4; double x7 = (double)(rnd(&r) % 1000) / 4; double x8 = (double)(rnd(&r) % 1000) / 4; uint64_t n = 1 + round % 9; uint64_t e = cf2(&s, n, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, x0, x1, x2, x3, x4, x5, x6, x7, x8), g = tls_f2(n, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, x0, x1, x2, x3, x4, x5, x6, x7, x8); CHECK(e == g, "f2 value"); same(w, &s, 2); }
    { uint64_t a0 = rnd(&r); double x0 = (double)(rnd(&r) % 1000) / 4; double x1 = (double)(rnd(&r) % 1000) / 4; double x2 = (double)(rnd(&r) % 1000) / 4; double x3 = (double)(rnd(&r) % 1000) / 4; double x4 = (double)(rnd(&r) % 1000) / 4; double x5 = (double)(rnd(&r) % 1000) / 4; uint64_t n = 1 + round % 9; uint64_t e = cf3(&s, n, a0, x0, x1, x2, x3, x4, x5), g = tls_f3(n, a0, x0, x1, x2, x3, x4, x5); CHECK(e == g, "f3 value"); same(w, &s, 3); }
    { uint64_t a0 = rnd(&r); uint64_t a1 = rnd(&r); uint64_t a2 = rnd(&r); uint64_t a3 = rnd(&r); uint64_t a4 = rnd(&r); uint64_t a5 = rnd(&r); uint64_t a6 = rnd(&r); uint64_t a7 = rnd(&r); double x0 = (double)(rnd(&r) % 1000) / 4; double x1 = (double)(rnd(&r) % 1000) / 4; double x2 = (double)(rnd(&r) % 1000) / 4; double x3 = (double)(rnd(&r) % 1000) / 4; uint64_t n = 1 + round % 9; uint64_t e = cf4(&s, n, a0, a1, a2, a3, a4, a5, a6, a7, x0, x1, x2, x3), g = tls_f4(n, a0, a1, a2, a3, a4, a5, a6, a7, x0, x1, x2, x3); CHECK(e == g, "f4 value"); same(w, &s, 4); }
    { uint64_t a0 = rnd(&r); uint64_t a1 = rnd(&r); uint64_t a2 = rnd(&r); uint64_t a3 = rnd(&r); uint64_t a4 = rnd(&r); uint64_t a5 = rnd(&r); uint64_t a6 = rnd(&r); uint64_t a7 = rnd(&r); uint64_t a8 = rnd(&r); uint64_t a9 = rnd(&r); uint64_t a10 = rnd(&r); double x0 = (double)(rnd(&r) % 1000) / 4; double x1 = (double)(rnd(&r) % 1000) / 4; double x2 = (double)(rnd(&r) % 1000) / 4; double x3 = (double)(rnd(&r) % 1000) / 4; double x4 = (double)(rnd(&r) % 1000) / 4; uint64_t n = 1 + round % 9; uint64_t e = cf5(&s, n, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, x0, x1, x2, x3, x4), g = tls_f5(n, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, x0, x1, x2, x3, x4); CHECK(e == g, "f5 value"); same(w, &s, 5); }
    { uint64_t a0 = rnd(&r); uint64_t a1 = rnd(&r); uint64_t a2 = rnd(&r); uint64_t a3 = rnd(&r); uint64_t a4 = rnd(&r); uint64_t a5 = rnd(&r); uint64_t a6 = rnd(&r); uint64_t a7 = rnd(&r); uint64_t a8 = rnd(&r); uint64_t a9 = rnd(&r); double x0 = (double)(rnd(&r) % 1000) / 4; double x1 = (double)(rnd(&r) % 1000) / 4; double x2 = (double)(rnd(&r) % 1000) / 4; double x3 = (double)(rnd(&r) % 1000) / 4; double x4 = (double)(rnd(&r) % 1000) / 4; double x5 = (double)(rnd(&r) % 1000) / 4; double x6 = (double)(rnd(&r) % 1000) / 4; uint64_t n = 1 + round % 9; uint64_t e = cf6(&s, n, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, x0, x1, x2, x3, x4, x5, x6), g = tls_f6(n, a0, a1, a2, a3, a4, a5, a6, a7, a8, a9, x0, x1, x2, x3, x4, x5, x6); CHECK(e == g, "f6 value"); same(w, &s, 6); }
    { uint64_t a0 = rnd(&r); uint64_t a1 = rnd(&r); uint64_t a2 = rnd(&r); uint64_t a3 = rnd(&r); uint64_t a4 = rnd(&r); uint64_t a5 = rnd(&r); uint64_t n = 1 + round % 9; uint64_t e = cf7(&s, n, a0, a1, a2, a3, a4, a5), g = tls_f7(n, a0, a1, a2, a3, a4, a5); CHECK(e == g, "f7 value"); same(w, &s, 7); }
  }
}
#ifdef _WIN32
static DWORD WINAPI run(void *p) { work(p); return 0; }
#else
static void *run(void *p) { work(p); return 0; }
#endif
int main(void) { static W w[9]; int bad = 0, checks = 0; for (int i = 0; i < 9; i++) w[i].seed = 88172645463325252ull * (2 * i + 1);
  for (int again = 0; again < 1; again++) {
#ifdef _WIN32
    HANDLE h[8]; for (int i = 0; i < 8; i++) h[i] = CreateThread(0, 0, run, &w[i], 0, 0); work(&w[8]); for (int i = 0; i < 8; i++) WaitForSingleObject(h[i], INFINITE);
#else
    pthread_t h[8]; for (int i = 0; i < 8; i++) pthread_create(&h[i], 0, run, &w[i]); work(&w[8]); for (int i = 0; i < 8; i++) pthread_join(h[i], 0);
#endif
  }
  for (int i = 0; i < 9; i++) { bad += w[i].bad; checks += w[i].checks; }
  bad += tls_plain != 7;
  printf("%d checks, %d failures\n", checks, bad); return bad != 0; }
