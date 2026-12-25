/* Checks of sibling_calls.hir against C loops. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef int64_t fn2(int64_t, int64_t);
int64_t s_a(int64_t, int64_t, int64_t), s_b(int64_t, int64_t, int64_t), s_c(int64_t, int64_t, int64_t);
int64_t by_ptr(fn2 *, int64_t, int64_t), saved(fn2 *, int64_t, int64_t, int64_t, int64_t), to_c(int64_t, int64_t, double);
void no_result(int64_t);
int8_t narrow(int64_t);
int64_t wide_args(int64_t), own_frame(int64_t), other_value(int64_t);
double f_even(int64_t, double), f_odd(int64_t, int64_t, double);

static int bad, checks;
static int64_t noted;
static void eq(const char *w, int64_t g, int64_t e) {
    checks++;
    if (g != e && bad++ < 10) printf("FAIL %s: %lld, want %lld\n", w, (long long)g, (long long)e);
}
int64_t c_mix(int64_t a, int64_t b, double c) { return a * 31 + b * 7 + (int64_t)(c * 8); }
void c_note(int64_t a) { noted = a; }
int8_t c_low(int64_t a) { return (int8_t)(a * 5); }
int64_t c_read(void *p, int64_t n) {
    int64_t s = 0, v;
    volatile char room[256];
    for (int i = 0; i < 256; i++) room[i] = (char)i;
    for (int64_t i = 0; i < n; i++) { memcpy(&v, (char *)p + 8 * i, 8); s = s * 31 + v; }
    return s + room[3];
}
int64_t c_nine(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f, int64_t g, int64_t h, int64_t i, int64_t j) {
    return a + 2 * b + 3 * c + 4 * d + 5 * e + 6 * f + 7 * g + 8 * h + 9 * i + 10 * j;
}
static int64_t mix(int64_t a, int64_t b) { return (int64_t)((uint64_t)a * 0x9e3779b97f4a7c15u ^ ((uint64_t)b >> 3)); }

static int64_t machine(int st, int64_t n, uint64_t acc, uint64_t k) {
    for (;;) {
        if (n <= 0) return st == 0 ? (int64_t)acc : st == 1 ? (int64_t)(acc ^ 85) : (int64_t)k;
        if (st == 0) { acc = acc * k + (uint64_t)n; st = acc & 1 ? 2 : 1; }
        else if (st == 1) { acc ^= (uint64_t)n; st = 2; }
        else { acc = acc << 7 | acc >> 57; k += 2; st = 0; }
        n--;
    }
}
static double halves(int odd, int64_t n, int64_t w, double x) {
    for (; n; n--, odd = !odd) {
        if (odd) x += (double)(w & 15); else { x *= 0.5; w = n; }
    }
    return x;
}

int main(void) {
    static const int64_t v[] = {0, 1, 2, 3, 5, 100, -1, -77, 1234567, INT64_MAX, INT64_MIN};
    enum { N = sizeof v / sizeof *v };
    static const int64_t depth[] = {-1, 0, 1, 2, 3, 4, 7, 50, 5000};
    for (unsigned d = 0; d < sizeof depth / sizeof *depth; d++)
        for (int i = 0; i < N; i += depth[d] > 1000 ? 4 : 1) {
            int64_t n = depth[d], a = v[i], k = v[(i + 3) % N];
            eq("s_a", s_a(n, a, k), machine(0, n, (uint64_t)a, (uint64_t)k));
            eq("s_b", s_b(n, a, k), machine(1, n, (uint64_t)a, (uint64_t)k));
            eq("s_c", s_c(a, k, n), machine(2, n, (uint64_t)a, (uint64_t)k));
            if (n >= 0) {
                double g = f_even(n, 3.5), e = halves(0, n, 0, 3.5), h = f_odd(n, i, 2.0), f = halves(1, n, i, 2.0);
                eq("f_even", memcmp(&g, &e, 8), 0);
                eq("f_odd", memcmp(&h, &f, 8), 0);
            }
        }
    for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++) {
            int64_t a = v[i], b = v[j], c = v[(i + j) % N], d = v[(i * 3 + 1) % N];
            eq("by_ptr", by_ptr(mix, a, b), mix((int64_t)((uint64_t)a + (uint64_t)b), a));
            int64_t r0 = mix(a, b), r1 = mix(c, r0), r2 = mix(d, r1);
            uint64_t x = (uint64_t)(a ^ r0) * ((uint64_t)b + (uint64_t)r1) + ((uint64_t)c - (uint64_t)d);
            eq("saved", saved(mix, a, b, c, d), mix((int64_t)x, r2));
            if (i < 8 && j < 8) eq("to_c", to_c(a, b, 0.25 * j), c_mix(b, a, 0.5 * j));
        }
    for (int i = 0; i < 9; i++) {
        int64_t a = v[i];
        no_result(a);
        eq("no_result", noted, a * 3);
        eq("narrow", narrow(a), (int8_t)(a * 5));
        eq("wide_args", wide_args(a), c_nine(a, a + 1, a, a + 1, a, a + 1, a, a + 1, a, a + 1));
        eq("own_frame", own_frame(a), ((a * 31 + 5) * 31 + 6) * 31 + a + 3);
        eq("other_value", other_value(a), a);
    }
    printf("sibling_calls: %d checks, %d failures\n", checks, bad);
    return bad != 0;
}
