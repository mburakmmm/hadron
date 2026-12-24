/* Oracle for tests/fixtures/vec_sat.hir (P6.R9 vector saturating add/subtract). Expected lanes are
 * computed in 128-bit integers and clamped (HIR.md section 4), independently of Hadron. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef void (*fn)(const void *, const void *, void *);
#define T(t) void add_s_##t(const void *, const void *, void *); void add_u_##t(const void *, const void *, void *); \
             void sub_s_##t(const void *, const void *, void *); void sub_u_##t(const void *, const void *, void *);
T(i8) T(i16) T(i32) T(i64)

static long checks, fails;
static uint64_t rs = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs; }

/* One lane: the wrapped sum or difference, replaced by the limit when it does not fit. */
static uint64_t lane(int bits, int is_signed, int sub, uint64_t a, uint64_t b) {
    uint64_t mask = bits == 64 ? ~0ull : (1ull << bits) - 1, min = 1ull << (bits - 1);
    a &= mask; b &= mask;
    uint64_t r = (sub ? a - b : a + b) & mask;
    if (!is_signed) return sub ? (a < b ? 0 : r) : (r < a ? mask : r);
    int na = (a & min) != 0, nb = (b & min) != 0, nr = (r & min) != 0;
    int over = sub ? (na != nb && nr != na) : (na == nb && nr != na);
    return over ? (na ? min : min - 1) : r;
}

static uint64_t get(const unsigned char *p, int bytes) { uint64_t v = 0; for (int i = 0; i < bytes; i++) v |= (uint64_t)p[i] << (8 * i); return v; }
static void put(unsigned char *p, int bytes, uint64_t v) { for (int i = 0; i < bytes; i++) p[i] = (unsigned char)(v >> (8 * i)); }

static void run(const char *name, fn f, int bits, int is_signed, int sub) {
    int bytes = bits / 8, n = 16 / bytes;
    uint64_t min = 1ull << (bits - 1), edge[] = { 0, 1, 2, 99, 100, 101, min - 101, min - 100, min - 1, min, min + 1, min + 100, 0 - 101ull, 0 - 100ull, 0 - 2ull, 0 - 1ull };
    for (int r = 0; r < 400; r++) {
        unsigned char x[17], y[17], o[81], *xp = x + (r & 1), *yp = y + (r & 1), *op = o + (r & 1);
        for (int l = 0; l < n; l++) {
            /* Rounds 0..255 cover every pair of edge values in every lane. */
            int k = (r + l * 37) & 255;
            put(xp + l * bytes, bytes, r < 256 ? edge[k >> 4] : rnd());
            put(yp + l * bytes, bytes, r < 256 ? edge[k & 15] : rnd());
        }
        memset(o, 0xa5, sizeof o);
        f(xp, yp, op);
        for (int l = 0; l < n; l++) {
            uint64_t a = get(xp + l * bytes, bytes), b = get(yp + l * bytes, bytes);
            uint64_t want[5] = { lane(bits, is_signed, sub, a, b), lane(bits, is_signed, sub, b, a), lane(bits, is_signed, sub, a, 100), lane(bits, is_signed, sub, a, a), a };
            for (int k = 0; k < 5; k++) {
                uint64_t got = get(op + 16 * k + l * bytes, bytes);
                checks++;
                if (got != want[k] && fails++ < 20) printf("%s form=%d r=%d lane=%d a=%llx b=%llx got=%llx want=%llx\n", name, k, r, l, (unsigned long long)a, (unsigned long long)b, (unsigned long long)got, (unsigned long long)want[k]);
            }
        }
    }
}

int main(void) {
#define R(t, bits) run("add_s_" #t, add_s_##t, bits, 1, 0); run("add_u_" #t, add_u_##t, bits, 0, 0); \
                   run("sub_s_" #t, sub_s_##t, bits, 1, 1); run("sub_u_" #t, sub_u_##t, bits, 0, 1);
    R(i8, 8) R(i16, 16) R(i32, 32) R(i64, 64)
    printf("vec_sat: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
