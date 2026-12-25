/* P6.R4 oracle for tests/fixtures/loop_rot.hir: loops whose test moves to the latches, and loops that
 * keep it. Build: cc -std=c11 -O0 -ffp-contract=off loop_rot_driver.c loop_rot.o. Exit 0 = all passed. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef int64_t i64;
typedef uint64_t u64;

i64 lr_sum(i64, i64);
i64 lr_swap(i64, i64, i64);
i64 lr_latches(i64);
i64 lr_latches_store(i64, i64 *);
i64 lr_header_effects(i64);
i64 lr_header_div(i64, i64 *);
i64 lr_break(i64, i64);
i64 lr_break2(i64, i64);
i64 lr_nest(i64);
i64 lr_nest2(i64);
i64 lr_break3(i64, i64);
i64 lr_known2(i64);
i64 lr_chain(i64);
i64 lr_cycle(i64, i64);
i64 lr_known(i64);
double lr_fp(int32_t, double);
i64 step(i64);
i64 lr_call(i64);

static long checks, fails;
static void eq(const char *name, i64 n, u64 got, u64 want) {
    checks++;
    if (got != want && fails++ < 20)
        printf("FAIL %s(%lld): got %llx want %llx\n", name, (long long)n, (unsigned long long)got, (unsigned long long)want);
}
static u64 cstep(u64 y) { while (y > 1000) y >>= 3; return y; }

int main(void) {
    for (i64 n = -2; n <= 40; n++) {
        i64 trips = n > 0 ? n : 0;
        u64 s = 11;
        for (i64 i = 0; i < n; i++) s = (s ^ (u64)(i * i)) + 3;
        eq("lr_sum", n, (u64)lr_sum(n, 11), (u64)trips * 1000 + s);
        if (n >= 0) {
            u64 a = 5, b = 9;
            for (i64 i = 0; i != n; i++) { u64 c = a + b; a = b, b = c; }
            eq("lr_swap", n, (u64)lr_swap(n, 5, 9), a * 7 - b);
        }
        i64 c = 0;
        for (u64 x = (u64)n; (i64)x > 1; c++) x = x & 1 ? x * 3 + 1 : x >> 1;
        eq("lr_latches", n, (u64)lr_latches(n), (u64)c);
        i64 seen = -9, odd = -9;
        for (u64 x = (u64)n; (i64)x > 1; x = x & 1 ? x * 3 + 1 : x >> 1) if (x & 1) odd = (i64)x;
        eq("lr_latches_store", n, (u64)lr_latches_store(n, &seen), (u64)c);
        eq("lr_latches_store seen", n, (u64)seen, (u64)odd);
        u64 w = 1;
        for (i64 i = 0; i < n; i++) w = w * 3 + (u64)i;
        eq("lr_header_effects", n, (u64)lr_header_effects(n), (u64)(trips + 1) * 1000003 + w);
        for (i64 m = -1; m < 120; m += 11) {
            i64 i = 0, t = 0, hit = 0;
            for (; i < n; i++) { t += i; if (t > m) { hit = 1; break; } }
            eq("lr_break", n, (u64)lr_break(n, m), (u64)(i * 100000 + t));
            eq("lr_break2", n, (u64)lr_break2(n, m), (u64)t);
            eq("lr_break3", n, (u64)lr_break3(n, m), (u64)(i * 100000 + t + (hit ? 0 : 7)));
        }
        u64 t = 1;
        for (i64 i = 0; i < n; i++) for (i64 j = i; j < 9; j++) t = t * 5 + (u64)((i * 3) ^ j);
        eq("lr_nest", n, (u64)lr_nest(n), t);
        t = 1;
        for (i64 i = 0; i < n; i++) for (i64 j = 0; j < i; j++) t = t * 5 + (u64)(i ^ j);
        eq("lr_nest2", n, (u64)lr_nest2(n), t + (u64)trips);
        u64 k = (u64)n;
        for (int i = 0; i < 17; i++) k = k * 3 + 1;
        eq("lr_known", n, (u64)lr_known(n), k);
        eq("lr_known2", n, (u64)lr_known2(n), (u64)n * 81);
        u64 h = (u64)n * 729 + 15;
        while (h > 100) h >>= 2;
        eq("lr_chain", n, (u64)lr_chain(n), h);
        h = 0;
        for (i64 j = 0; j < 28; j++) { u64 m = (u64)((j + trips) % 28); h = h * 31 + 7 * (m * m + 3); }
        eq("lr_cycle", n, (u64)lr_cycle(n, 7), h);
        double fs = 0.0, fy = 1.75, r;
        for (i64 i = 0; i < n; i++) { double s1 = fs + fy, y1 = fy * -0.5; fs = y1, fy = s1; }
        fs = fs - fy;
        r = lr_fp((int32_t)n, 1.75);
        u64 rb, wb;
        memcpy(&rb, &r, 8), memcpy(&wb, &fs, 8);
        eq("lr_fp", n, rb, wb);
        u64 q = 7;
        for (i64 i = 0; i < n; i++) q = cstep(q * 1103515245u + (u64)i);
        eq("lr_call", n, (u64)lr_call(n), q);
        eq("step", n, (u64)step(n * 123456789), cstep((u64)(n * 123456789)));
    }
    for (i64 d = 1; d <= 60; d++) {
        i64 cell = -1, s = 0, i = d;
        for (; 1000 / i < 500; i--) s += 1000 / i;
        eq("lr_header_div", d, (u64)lr_header_div(d, &cell), (u64)s);
        eq("lr_header_div cell", d, (u64)cell, (u64)(d > 2 ? s : -1));
    }
    printf("loop_rot: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
