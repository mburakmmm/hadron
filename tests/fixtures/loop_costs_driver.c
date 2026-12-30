/* Oracle for tests/fixtures/loop_costs.hir. Exit status 0 = passed. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#ifndef _WIN32
#include <sys/wait.h>
#include <unistd.h>
#endif

typedef void Convert(const void *, int64_t *, intptr_t);
Convert cvt_s32_f64, sat_s32_f64, cvt_s32_f32, sat_s32_f32, cvt_u32_f64, sat_u32_f64, cvt_u32_f32, sat_u32_f32, cvt_s64_f64, sat_s64_f64, cvt_s64_f32, sat_s64_f32, cvt_u64_f64, sat_u64_f64, cvt_u64_f32, sat_u64_f32;
double sign_f64(const double *, double *, intptr_t);
float sign_f32(const float *, float *, intptr_t);
int64_t chase(int32_t *, int32_t, int32_t);
int64_t *far(int64_t *, intptr_t);

static unsigned checks, failures;
static void same(const char *what, double x, uint64_t got, uint64_t want) {
    checks++;
    if (got != want && failures++ < 8) printf("loop_costs mismatch: %s(%a) got 0x%llx expected 0x%llx\n", what, x, (unsigned long long)got, (unsigned long long)want);
}

/* HIR 4: truncate; a NaN, and what does not fit, traps, or saturates with NaN = 0. */
static const struct Kind { const char *name; Convert *cvt[2], *sat[2]; int is_signed; double low, high; } kinds[] = {
    {"s32", {cvt_s32_f64, cvt_s32_f32}, {sat_s32_f64, sat_s32_f32}, 1, -0x1p31, 0x1p31},
    {"u32", {cvt_u32_f64, cvt_u32_f32}, {sat_u32_f64, sat_u32_f32}, 0, 0, 0x1p32},
    {"s64", {cvt_s64_f64, cvt_s64_f32}, {sat_s64_f64, sat_s64_f32}, 1, -0x1p63, 0x1p63},
    {"u64", {cvt_u64_f64, cvt_u64_f32}, {sat_u64_f64, sat_u64_f32}, 0, 0, 0x1p64},
};

static int fits(const struct Kind *k, double x) { double t = trunc(x); return t >= k->low && t < k->high; }
static uint64_t whole(const struct Kind *k, double x) {
    if (x != x) return 0;
    if (!fits(k, x)) {
        if (x < 0) return k->is_signed ? (uint64_t)(int64_t)k->low : 0;
        return k->high == 0x1p64 ? UINT64_MAX : k->high == 0x1p63 ? INT64_MAX : (uint64_t)k->high - 1;
    }
    return k->is_signed ? (uint64_t)(int64_t)x : (uint64_t)trunc(x);
}

int main(void) {
    double v[512];
    int n = 0;
    static const double edge[] = {0, 1, 0x1p7, 0x1p15, 0x1p31, 0x1p32, 0x1p52, 0x1p53, 0x1p62, 0x1p63, 0x1p64, 0x1p65, 0x1p127, 1e300, INFINITY, 0x1p-1074, 0.5, 1.5};
    for (unsigned i = 0; i < sizeof edge / sizeof *edge; i++) {
        double e = edge[i], near[] = {e, nextafter(e, 0), nextafter(e, INFINITY), e + 1, e - 1, e + 0.5, e - 0.5, (float)nextafterf((float)e, 0), (float)nextafterf((float)e, INFINITY)};
        for (int k = 0; k < 9; k++) { v[n++] = near[k]; v[n++] = -near[k]; }
    }
    v[n++] = NAN; v[n++] = -NAN;
    uint64_t r = 88172645463325252u;
    while (n < 512) { r ^= r << 13; r ^= r >> 7; r ^= r << 17; v[n++] = ldexp((double)(int64_t)r, (int)(r % 80) - 70); }

    for (unsigned t = 0; t < sizeof kinds / sizeof *kinds; t++) for (int narrow = 0; narrow < 2; narrow++) {
        const struct Kind *k = &kinds[t];
        double d[512], ok[512]; float f[512], okf[512]; int64_t out[512]; int m = 0;
        for (int i = 0; i < 512; i++) {
            f[i] = (float)v[i];
            d[i] = narrow ? f[i] : v[i];
            if (d[i] == d[i] && fits(k, d[i])) { okf[m] = f[i]; ok[m++] = d[i]; }
        }
        k->sat[narrow](narrow ? (void *)f : (void *)d, out, 512);
        for (int i = 0; i < 512; i++) same(k->name, d[i], (uint64_t)out[i], whole(k, d[i]));
        k->cvt[narrow](narrow ? (void *)okf : (void *)ok, out, m);
        for (int i = 0; i < m; i++) same(k->name, ok[i], (uint64_t)out[i], whole(k, ok[i]));
#ifndef _WIN32
        for (int i = 0; i < 326; i += 5) {
            if (d[i] == d[i] && fits(k, d[i])) continue;
            pid_t pid = fork();
            if (pid == 0) { k->cvt[narrow](narrow ? (void *)&f[i] : (void *)&d[i], out, 1); _exit(0); }
            int status = 0;
            same("trap", d[i], pid > 0 && waitpid(pid, &status, 0) == pid && WIFSIGNALED(status), 1);
        }
#endif
    }

    {
        double b[1024], m = 0; float f[512], g[1024], mf = 0;
        v[n - 1] = -NAN;
        uint64_t odd = 0xfff0000000beef01u; memcpy(&v[n - 2], &odd, 8);
        for (int i = 0; i < 512; i++) { f[i] = (float)v[i]; if (fabs(v[i]) > m) m = fabs(v[i]); if (fabsf(f[i]) > mf) mf = fabsf(f[i]); }
        uint32_t oddf = 0xff80beefu; memcpy(&f[7], &oddf, 4);
        same("max", 0, sign_f64(v, b, 512) == m, 1);
        same("maxf", 0, sign_f32(f, g, 512) == mf, 1);
        for (int i = 0; i < 512; i++) {
            uint64_t x, y[2]; memcpy(&x, &v[i], 8); memcpy(y, &b[2 * i], 16);
            same("abs", v[i], y[0], x & ~(1ull << 63)); same("neg", v[i], y[1], x ^ 1ull << 63);
            uint32_t u, w[2]; memcpy(&u, &f[i], 4); memcpy(w, &g[2 * i], 8);
            same("absf", f[i], w[0], u & 0x7fffffffu); same("negf", f[i], w[1], u ^ 0x80000000u);
        }
    }

    static int32_t mem[2048], copy[2048];
    for (int round = 0; round < 20; round++) {
        int32_t *h = mem + 1024, *c = copy + 1024; /* negative indexes too */
        for (int i = 0; i < 2048; i++) { r ^= r << 13; r ^= r >> 7; r ^= r << 17; mem[i] = (int32_t)r; }
        int32_t at[100];
        for (int i = 0; i < 100; i++) at[i] = ((i * 37 + round) % 100 - 50) * 16 + 8;
        for (int i = 0; i < 100; i++) h[at[i]] = i < 99 ? at[i + 1] : 0;
        memcpy(copy, mem, sizeof mem);
        uint64_t s = 0;
        for (int32_t k = at[0]; k; k = c[k]) {
            c[k + 2] = (int32_t)((uint32_t)c[k + 2] + 9u);
            c[k + 3] = c[k + 1];
            s = s * 3 + ((uint32_t)c[k + 1] + (uint32_t)c[k - 1]);
        }
        same("chase", round, (uint64_t)chase(h, at[0], 9), s);
        same("chase memory", round, memcmp(mem, copy, sizeof mem) == 0, 1);
    }
    static int64_t big[20100];
    big[4] = 50; big[20050] = 1234567;
    same("far", 0, far(big, 3) == big + 3, 1);
    same("far store", 0, (uint64_t)big[52], 1234567);

    printf("loop_costs: %u checks, %u failures\n", checks, failures);
    return failures != 0;
}
