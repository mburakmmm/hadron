/* P6.R3 oracle for tests/fixtures/early_return.hir: functions that return early without a frame.
 * Build: cc -std=c11 -O0 early_return_driver.c early_return.o. Exit 0 = all passed. */
#include <stdint.h>
#include <stdio.h>

typedef int64_t i64;
typedef uint64_t u64;
typedef struct node { struct node *l, *r; i64 v; } node;

i64 er_tree(const node *);
i64 er_chain(i64, i64, i64);
double er_float(double, int32_t);
i64 er_stack(i64, i64, i64, i64, i64, i64, i64, i64, i64, i64);
i64 er_frame(intptr_t, i64);
i64 er_loop(i64, i64);
i64 er_tail(i64, i64);
i64 er_fib(i64);
i64 er_many(const i64 *, i64);

/* Uses many registers itself, so that a value kept in one that a call may change is lost. */
i64 c_visit(i64 a) {
    volatile i64 t[8];
    for (int i = 0; i < 8; i++) t[i] = a * (i + 3);
    return t[0] ^ t[1] ^ t[2] ^ t[3] ^ t[4] ^ t[5] ^ t[6] ^ t[7] ^ 1234567;
}
double c_fvisit(double a) { volatile double x = a, y = a * 3.0, z = a + 1.0; return x * y - z; }

static long checks, fails;
static void eq(const char *name, i64 n, u64 got, u64 want) {
    checks++;
    if (got != want && fails++ < 20)
        printf("FAIL %s(%lld): got %llx want %llx\n", name, (long long)n, (unsigned long long)got, (unsigned long long)want);
}
static i64 tree(const node *t) {
    if (!t) return 0;
    u64 a = (u64)tree(t->l), b = (u64)tree(t->r);
    return (i64)(a + b + (a ^ (u64)t->v));
}
static double fref(double x, int n) {
    if (n <= 0) return x;
    double r = fref(x * 0.5, n - 1);
    return r + c_fvisit(x);
}
static i64 fib(i64 n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); }

int main(void) {
    static node pool[64];
    u64 s = 88172645463325252ull;
    for (int i = 0; i < 64; i++) {
        s ^= s << 13, s ^= s >> 7, s ^= s << 17;
        pool[i].v = (i64)s;
        pool[i].l = 2 * i + 1 < 64 && s % 5 ? &pool[2 * i + 1] : 0;
        pool[i].r = 2 * i + 2 < 64 && s % 7 ? &pool[2 * i + 2] : 0;
    }
    eq("er_tree", -1, (u64)er_tree(0), 0);
    for (int i = 0; i < 64; i++) eq("er_tree", i, (u64)er_tree(&pool[i]), (u64)tree(&pool[i]));
    for (i64 a = -3; a < 40; a++) for (i64 b = -3; b < 300; b += 7) {
        u64 m = (u64)a * (u64)b, r;
        if (a < 0) r = (u64)b; else if (a == b) r = 77; else if (m > 5000) r = m;
        else r = ((u64)c_visit(a) + (u64)c_visit((i64)m) + 9) ^ 77;
        eq("er_chain", a, (u64)er_chain(a, b, 9), r + 1);
        eq("er_frame", a, (u64)er_frame(a, b), b < 0 ? (u64)b : 2 * (u64)c_visit(b));
        eq("er_tail", a, (u64)er_tail(a, b), a < b ? (u64)(b - a) : (u64)c_visit(a) + (u64)b);
        eq("er_stack", b, (u64)er_stack(a, 2, 3, 4, 5, 6, 7, 8, b, a), a == 0 ? (u64)(b + a) : (u64)c_visit(a) * (u64)b + 2 - 8);
    }
    for (int n = -1; n < 12; n++) {
        double g = er_float(3.75, n), w = fref(3.75, n);
        eq("er_float", n, g == w, 1);
        u64 acc = 5;
        for (i64 i = n; i > 0; i--) acc = acc * 3 + (u64)c_visit(i);
        eq("er_loop", n, (u64)er_loop(n, 5), acc);
        eq("er_fib", n, (u64)er_fib(n + 8), (u64)fib(n + 8));
        i64 v[8];
        for (int i = 0; i < 8; i++) v[i] = pool[i].v;
        u64 x = (u64)v[0] * (u64)c_visit(n);
        x = (x + (u64)v[1]) ^ (u64)v[2]; x = (x + (u64)v[3]) ^ (u64)v[4]; x = (x + (u64)v[5]) ^ (u64)v[6];
        eq("er_many", n, (u64)er_many(v, n), n == 0 ? (u64)v[0] + (u64)v[7] : x + (u64)v[7] + (u64)n);
    }
    printf("early_return: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
