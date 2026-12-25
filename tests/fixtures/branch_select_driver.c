/* P6.R7 oracle for tests/fixtures/branch_select.hir: branches on data inside loops.
 * Build: cc -std=c11 -O0 branch_select_driver.c branch_select.o. Exit 0 = all passed. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef int64_t i64;
typedef uint64_t u64;

i64 bs_runs(const uint8_t *, i64);
i64 bs_collatz(i64);
i64 bs_types(const i64 *, const i64 *, i64);
i64 bs_chain(const i64 *, i64);
i64 bs_guarded(const i64 *, i64 *, i64);
i64 bs_search(const i64 *, i64, i64);
i64 bs_counter(i64);
i64 bs_overflow(const i64 *, i64);
i64 bs_float(const i64 *, i64);

static long checks, fails;
static void eq(const char *name, i64 n, u64 got, u64 want) {
    checks++;
    if (got != want && fails++ < 20)
        printf("FAIL %s(%lld): got %llx want %llx\n", name, (long long)n, (unsigned long long)got, (unsigned long long)want);
}
static u64 state = 88172645463325252ull;
static u64 rnd(void) { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state; }

int main(void) {
    for (int round = 0; round < 40; round++) {
        uint8_t b[64];
        i64 a[64], t[8], t2[8], sorted[64];
        for (int i = 0; i < 64; i++) {
            u64 r = rnd();
            b[i] = (uint8_t)(r % (round % 4 + 1));
            a[i] = round % 3 == 0 ? (i64)(r % 12) : round % 3 == 1 ? (i64)(r % 300) - 20 : (i64)r;
            sorted[i] = i * 3 - 20;
        }
        for (int i = 0; i < 8; i++) t[i] = t2[i] = (i64)rnd();
        for (i64 n = 0; n <= 64; n++) {
            i64 run = 0, best = 0, cnt = 0;
            int prev = 256;
            for (i64 i = 0; i < n; i++) {
                if (b[i] == prev) run++; else run = 1, cnt++;
                if (run > best) best = run;
                prev = b[i];
            }
            eq("bs_runs", n, (u64)bs_runs(b, n), (u64)(cnt * 1000 + best));

            u64 acc = 0;
            uint8_t w = 7;
            uint16_t h = 3;
            double f = 1.5;
            for (i64 i = 0; i < n; i++) {
                int c = a[i] < 40;
                if (c) w = (uint8_t)(w + (uint8_t)a[i]), h = 5, f = 2.5;
                else h = (uint16_t)((uint16_t)a[i] ^ h), w = 9;
                acc = (((acc * 31 + w) * 31 + h) ^ (u64)c) + (u64)(i64)f + ((u64)!c << 20);
            }
            eq("bs_types", n, (u64)bs_types(a, t, n), acc);

            acc = 1;
            for (i64 i = 0; i < n; i++) acc = a[i] < 10 ? acc + (u64)a[i] : (u64)a[i] > 200 ? acc ^ (u64)a[i] : acc << 1;
            eq("bs_chain", n, (u64)bs_chain(a, n), acc);

            acc = 0;
            for (i64 i = 0; i < n; i++) {
                u64 v = (u64)a[i];
                if (v) acc += 100000 / v;
                if (v < 8) acc += (u64)t2[v];
                if (v == 3) t2[1] = i;
            }
            eq("bs_guarded", n, (u64)bs_guarded(a, t, n), acc);
            eq("bs_guarded cell", n, (u64)t[1], (u64)t2[1]);

            u64 over = 0;
            acc = 0;
            for (i64 i = 0; i < n; i++) {
                u64 v = (u64)a[i], s = acc + v;
                if ((~(acc ^ v) & (acc ^ s)) >> 63) over++, s = (u64)((i64)s >> 1);
                acc = s;
            }
            eq("bs_overflow", n, (u64)bs_overflow(a, n), acc ^ over << 48);

            acc = 0;
            for (i64 i = 0; i < n; i++) acc = i < 20 ? acc + 3 : acc ^ (u64)i;
            eq("bs_counter", n, (u64)bs_counter(n), acc);

            double fs = 0.0;
            for (i64 i = 0; i < n; i++) { double d = (double)a[i]; fs += d < 16.0 ? 16.0 : d; }
            memcpy(&acc, &fs, 8);
            eq("bs_float", n, (u64)bs_float(a, n), acc);

            i64 key = (i64)(rnd() % 220) - 30, lo = 0;
            while (lo < n && sorted[lo] < key) lo++;
            eq("bs_search", n, (u64)bs_search(sorted, n, key), (u64)lo);
        }
        i64 x = (i64)(rnd() & 0xffff), st = 0;
        for (u64 y = (u64)x; (i64)y > 1; st++) y = y & 1 ? y * 3 + 1 : y >> 1;
        eq("bs_collatz", x, (u64)bs_collatz(x), (u64)st);
    }
    printf("branch_select: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
