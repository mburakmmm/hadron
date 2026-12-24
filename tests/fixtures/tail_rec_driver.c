/* P6.R3 oracle for tests/fixtures/tail_rec.hir: tail recursion turned into loops (plain, with an
 * accumulator, mutual) and the calls that have to stay. The C functions below are iterative or keep
 * their own stack, so they do not repeat the transformation under test.
 * Build: cc -std=c11 -O0 tail_rec_driver.c tail_rec.o. Exit 0 = all passed. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef uint64_t u64;
typedef int64_t i64;

i64 tr_gcd(i64, i64);
i64 tr_rot(i64, i64, i64, int32_t);
i64 tr_many(i64, i64, i64, i64, i64, i64, i64, i64, i64, i64);
double tr_mixed_fp(int32_t, double, float, double);
int8_t tr_sum_i8(int8_t, int8_t);
int32_t tr_prod_i32(int32_t, int32_t);
i64 tr_and(i64, i64);
i64 tr_or(i64, i64);
i64 tr_xor(i64, i64);
i64 tr_fib(i64);
i64 tr_two_ops(i64, i64);
void tr_log(i64 *, intptr_t, intptr_t);
void tr_log_after(i64 *, intptr_t, intptr_t);
i64 tr_frames(i64, i64 *);
i64 tr_ping(i64, i64, i64, i64 *);
i64 tr_pong(i64, i64, i64, i64 *);
i64 tr_pressure(i64 *, i64);

static long checks, fails;
static void eq(const char *name, i64 n, u64 got, u64 want) {
    checks++;
    if (got != want && fails++ < 20)
        printf("FAIL %s(%lld): got %llx want %llx\n", name, (long long)n, (unsigned long long)got, (unsigned long long)want);
}

/* Both partners: `who` is 0 in ping, 1 in pong. */
static u64 pingpong(int who, i64 n, u64 a, u64 b, u64 *cell) {
    for (;; who ^= 1) {
        u64 t;
        if (who) {
            *cell += (u64)n;
            if (n <= 0) return a ^ b;
            n -= 2;
            t = a, a = b * 3, b = t;
        } else {
            if (n <= 0) return a - b;
            t = a + (u64)n, a = b, b = t;
            n -= 1;
        }
    }
}

int main(void) {
    static const i64 ks[] = {0, 1, -1, 7, -128, 127, 0x123456789abcdefLL, INT64_MIN, INT64_MAX};
    for (u64 a = 0; a < 60; a++)
        for (u64 b = 0; b < 60; b++) {
            u64 x = a * 0x9e3779b97f4a7c15u >> (a & 31), y = b * 0xd1b54a32d192ed03u >> (b & 31), p = x, q = y;
            while (q) { u64 m = p % q; p = q; q = m; }
            eq("tr_gcd", (i64)a, (u64)tr_gcd((i64)x, (i64)y), p);
        }
    for (int32_t n = -1; n <= 100; n++) {
        u64 v[3] = {11, 22222, (u64)-33};
        int s = n > 0 ? n % 3 : 0;
        eq("tr_rot", n, (u64)tr_rot(11, 22222, -33, n), v[s] + 3 * v[(1 + s) % 3] + 5 * v[(2 + s) % 3]);

        i64 w[9] = {2, -3, 5, -7, 11, -13, 17, -19, 23};
        u64 h = 0;
        for (int k = 0; k < 9; k++) h = h * 3 + (u64)w[((k - (n > 0 ? n : 0)) % 9 + 9) % 9];
        eq("tr_many", n, (u64)tr_many(n, 2, -3, 5, -7, 11, -13, 17, -19, 23), h);

        double x = 3.25, z = -0.5, d = tr_mixed_fp(n, x, 0.75f, z), e;
        float y = 0.75f;
        for (int k = 0; k < n; k++) { double t = x; x = z; z = t; y += 1.5f; }
        e = (x - (double)y) * z;
        u64 db, eb;
        memcpy(&db, &d, 8), memcpy(&eb, &e, 8);
        eq("tr_mixed_fp", n, db, eb);
        for (size_t i = 0; i < sizeof ks / sizeof *ks; i++) {
            u64 k = (u64)ks[i], sum = k, pr = k, an = k, o = k, xo = k, two = k;
            for (i64 j = 1; j <= n; j++) {
                sum += (u64)j * 37, pr *= (u64)j | 1, an &= ~(u64)j, xo ^= (u64)j * 2654435761u;
                if ((j & 3) == 0) two += (u64)j;
                if ((j & 3) == 1) two *= 3;
            }
            for (i64 j = n; j > 0; j -= 3) o |= (u64)j;
            /* The result register must also hold the C extension of the narrow result. */
            eq("tr_sum_i8", n, (u64)(i64)(int)tr_sum_i8((int8_t)n, (int8_t)k), (u64)(i64)(int8_t)sum);
            eq("tr_prod_i32", n, (uint32_t)tr_prod_i32(n, (int32_t)k), (uint32_t)pr);
            eq("tr_and", n, (u64)tr_and(n, (i64)k), an);
            eq("tr_or", n, (u64)tr_or(n, (i64)k), o);
            eq("tr_xor", n, (u64)tr_xor(n, (i64)k), xo);
            eq("tr_two_ops", n, (u64)tr_two_ops(n, (i64)k), two);
        }
        for (int who = 0; who < 2; who++) {
            u64 cell = 5, want_cell = 5, want = pingpong(who, n, 1000, 77, &want_cell);
            i64 got = who ? tr_pong(n, 1000, 77, (i64 *)&cell) : tr_ping(n, 1000, 77, (i64 *)&cell);
            eq(who ? "tr_pong" : "tr_ping", n, (u64)got, want);
            eq("tr_ping cell", n, cell, want_cell);
        }
        u64 fr = 0;
        for (i64 k = 0; k <= n; k++) fr = fr * 3 + (u64)k;
        eq("tr_frames", n, (u64)tr_frames(n, NULL), n < 0 ? (u64)n : fr);

        i64 a[102] = {0}, b[102] = {0};
        tr_log(a, 0, n), tr_log_after(b, 0, n);
        for (int k = 0; k < 102; k++) {
            i64 c = n > 0 ? n : 0;
            eq("tr_log", n, (u64)a[k], (u64)(k == 0 ? c : k <= c ? k : 0));
            eq("tr_log_after", n, (u64)b[k], (u64)(k == 0 ? c : k <= c ? c - k + 1 : 0));
        }
    }
    u64 f0 = 0, f1 = 1;
    for (i64 n = 0; n <= 22; n++) {
        eq("tr_fib", n, (u64)tr_fib(n), f0);
        u64 t = f0 + f1; f0 = f1, f1 = t;
    }
    for (u64 r = 0; r < 64; r++) {
        i64 got[24], want[24];
        u64 v[6], w[6], h;
        for (int k = 0; k < 24; k++) got[k] = want[k] = (i64)((r * 24 + (u64)k + 1) * 0x9e3779b97f4a7c15u >> 7);
        for (int k = 0; k < 6; k++) v[k] = (u64)want[k * 4], w[k] = v[k] ^ 55;
        for (int k = 0; k < 6; k++) want[k * 4 + (int)(v[k] & 3)] = (i64)v[(k + 1) % 6];
        h = w[0] + w[1];
        for (int k = 2; k < 6; k++) h = h * 31 + w[k];
        eq("tr_pressure", (i64)r, (u64)tr_pressure(got, 10), h);
        for (int k = 0; k < 24; k++) eq("tr_pressure cell", k, (u64)got[k], (u64)want[k]);
    }
    eq("tr_fib", -5, (u64)tr_fib(-5), (u64)-5);
    printf("tail_rec: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
