/* P6.R7 oracle for tests/fixtures/stencil.hir. Outputs overlap the inputs at many distances: the run-time
 * check has to send those to the scalar loop. Build: cc -std=c11 -O0 stencil_driver.c stencil.o. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

void st_life(const uint8_t *, uint8_t *, intptr_t, intptr_t);
void st_edge(const int32_t *, int32_t *, intptr_t, intptr_t);
void st_beyond(const int32_t *, int32_t *, intptr_t);
void st_rows(const int32_t *, int32_t *, intptr_t, intptr_t);
void st_inplace(int32_t *, intptr_t, intptr_t);
void st_empty(const int32_t *, int32_t *, intptr_t);
void st_blur(const uint16_t *, uint16_t *, intptr_t, intptr_t);

static void r_life(volatile const uint8_t *r, volatile uint8_t *o, intptr_t n, intptr_t w) {
    for (intptr_t x = 1; x < n; x++) {
        uint8_t s = (uint8_t)(r[x - 1 - w] + r[x - w] + r[x - 1] + r[x + 1] + r[x + 1 + w]);
        o[x] = s == 3 || (s == 2 && r[x] != 0);
    }
}
static void r_edge(volatile const int32_t *r, volatile int32_t *o, intptr_t n, intptr_t w) {
    for (intptr_t x = 1; x < n; x++) {
        int32_t a = r[x - 1], b = r[x + 1], up = r[x - w];
        o[x] = b - a > 100 || r[x] - up < -50;
    }
}
static void r_beyond(volatile const int32_t *r, volatile int32_t *o, intptr_t n) {
    for (intptr_t x = 0; x < n; x++) { int32_t a = r[x], b = r[x + 1]; o[x] = a < b ? r[x + 2] : a; }
}
static void r_rows(volatile const int32_t *r, volatile int32_t *o, intptr_t n, intptr_t w) {
    for (intptr_t x = 1; x < n; x++) { int32_t a = r[x - 1], b = r[x + 1]; o[x] = a < b ? r[x + w] : a; }
}
static void r_blur(volatile const uint16_t *r, volatile uint16_t *o, intptr_t n, intptr_t w) {
    for (intptr_t x = 1; x < n; x++) o[x] = (uint16_t)((uint16_t)(r[x - 1] + r[x + 1] + r[x - w] + r[x + w] + r[x]) >> 2);
}

static void r_inplace(volatile int32_t *r, intptr_t n, intptr_t w) {
    for (intptr_t x = 1; x < n; x++) { int32_t a = r[x + 1], b = r[x + 1 - w]; r[x] = (int32_t)((uint32_t)a + (uint32_t)b); }
}

static void r_empty(volatile const int32_t *r, volatile int32_t *o, intptr_t n) {
    for (intptr_t x = 1; x < n; x++) o[x] = r[x] == 2;
}

static uint64_t state = 88172645463325252ull;
static uint64_t rnd(void) { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state; }
static long checks, fails;

enum { ROW = 80, CELLS = ROW * 6 };
static union { uint8_t b[CELLS * 4]; uint16_t h[CELLS * 2]; int32_t w[CELLS]; } in, a, b;

static void same(const char *name, intptr_t n, intptr_t d) {
    checks++;
    if (memcmp(&a, &b, sizeof a) && fails++ < 20) printf("FAIL %s n=%ld d=%ld\n", name, (long)n, (long)d);
}

int main(void) {
    /* Distance of the output from the middle row of the input, in cells. */
    static const intptr_t dist[] = { 0, 1, -1, 2, -3, 7, 15, 16, -16, 17, 33, ROW, -ROW, ROW + 1, 2 * ROW, -2 * ROW };
    for (int round = 0; round < 3; round++)
        for (unsigned k = 0; k < sizeof dist / sizeof *dist; k++)
            for (intptr_t n = 0; n <= 70; n++) {
                intptr_t d = dist[k], at = 2 * ROW + 1;
                for (int i = 0; i < CELLS; i++) in.w[i] = (int32_t)(rnd() % 301) - 150;
                a = b = in;
                st_edge(a.w + at, a.w + at + d, n, ROW), r_edge(b.w + at, b.w + at + d, n, ROW), same("st_edge", n, d);
                a = b = in;
                st_beyond(a.w + at, a.w + at + d, n), r_beyond(b.w + at, b.w + at + d, n), same("st_beyond", n, d);
                a = b = in; /* `d` is the row length here, also 0 and negative */
                st_inplace(a.w + at, n, d), r_inplace(b.w + at, n, d), same("st_inplace", n, d);
                a = b = in;
                for (int i = 0; i < CELLS; i += 3) a.w[i] = b.w[i] = 2;
                st_empty(a.w + at, a.w + at + d, n), r_empty(b.w + at, b.w + at + d, n), same("st_empty", n, d);
                a = b = in;
                st_rows(a.w + at, a.w + at + d, n, ROW), r_rows(b.w + at, b.w + at + d, n, ROW), same("st_rows", n, d);
                a = b = in;
                st_blur(a.h + at, a.h + at + d, n, ROW), r_blur(b.h + at, b.h + at + d, n, ROW), same("st_blur", n, d);
                for (int i = 0; i < CELLS * 4; i++) in.b[i] = rnd() % 5 < 2;
                a = b = in;
                st_life(a.b + at, a.b + at + d, n, ROW), r_life(b.b + at, b.b + at + d, n, ROW), same("st_life", n, d);
            }
    printf("stencil: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
