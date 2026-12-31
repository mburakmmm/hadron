/* Oracle for tests/fixtures/convert_loop.hir. Exit status 0 = passed. Where there is fork(), values out of
 * range must trap in their own trip: every store before it is there, none behind it. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#if !defined(_WIN32)
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <unistd.h>
#ifndef MAP_ANONYMOUS
#define MAP_ANONYMOUS MAP_ANON
#endif
#endif

int64_t cl_f64_i64(const double *, int64_t *, intptr_t);
int64_t cl_f32_i32(const float *, int32_t *, intptr_t);
int64_t cl_i64_f64(const int64_t *, double *, intptr_t);
int64_t cl_u64_f64(const int64_t *, double *, intptr_t);
int64_t cl_i32_f32(const int32_t *, float *, intptr_t);
int64_t cl_u32_f32(const int32_t *, float *, intptr_t);
int64_t cl_sat64(const double *, int64_t *, intptr_t);
int64_t cl_sat32(const float *, int32_t *, intptr_t);
int64_t cl_sum(const double *, double *, intptr_t);
int64_t cl_inplace(double *, intptr_t, double);
int64_t cl_carried(double *, intptr_t);

static unsigned checks, failures;
static uint64_t b64(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
static uint32_t b32(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static void same(const char *what, int n, int k, uint64_t got, uint64_t want) {
    checks++;
    if (got != want && failures++ < 8) printf("convert_loop mismatch: %s n=%d k=%d got 0x%llx expected 0x%llx\n", what, n, k, (unsigned long long)got, (unsigned long long)want);
}
static int64_t sat64(double x) { return x != x ? 0 : x >= 0x1p63 ? INT64_MAX : x < -0x1p63 ? INT64_MIN : (int64_t)x; }
static uint32_t satu32(float x) { return x != x || x <= 0 ? 0 : x >= 0x1p32f ? UINT32_MAX : (uint32_t)x; }

enum { N = 70 };
static double a[N + 4], d[N + 4], w[N + 4];
static float p[N], q[N];
static int64_t ia[N], ib[N];
static int32_t ja[N], jb[N];

static void values(void) {
    uint64_t r = 88172645463325252u;
    static const double edge[] = {-0x1p63, 0x1.fffffffffffffp62, -0.0, 0.99, -0.99, 0x1p52, 1e18, -1e18, 0x1p51, -0x1p51, 0x1.fffffffffffffp50, -0x1.fffffffffffffp50};
    static const float edge32[] = {-0x1p30f, 0x1.fffffep29f, -0.0f, 0.99f, -0.99f, 1e9f, -1e9f, 3.5f};
    for (int round = 0; round < 40; round++) {
        for (int i = 0; i < N; i++) {
            r ^= r << 13; r ^= r >> 7; r ^= r << 17;
            a[i] = round > 5 && r % 9 == 0 ? edge[(r >> 8) % 12] : (double)(int64_t)r * 0x1p-40;
            p[i] = round > 5 && r % 9 == 0 ? edge32[(r >> 8) % 8] : (float)(int32_t)r * 0x1p-12f;
            ia[i] = (int64_t)(round % 2 ? r : r >> 50);
            ja[i] = (int32_t)(r >> (round % 3 * 8 + 20));
        }
        for (int n = 0; n <= N; n += 1 + n / 9) {
#define RUN(f, in, out) memset(out, 0x55, sizeof out); f(in, out, n)
#define EACH(name, bits, out, want) for (int k = 0; k < N; k++) { if (k < n) same(name, n, k, bits(out[k]), want); else { unsigned char c; memcpy(&c, &out[k], 1); same(name, n, k, c, 0x55); } }
            RUN(cl_f64_i64, a, ib); EACH("f64_i64", (uint64_t), ib, (uint64_t)(int64_t)a[k])
            RUN(cl_f32_i32, p, jb); EACH("f32_i32", (uint32_t), jb, (uint32_t)(int32_t)(p[k] * 2.0f))
            RUN(cl_i64_f64, ia, w); EACH("i64_f64", b64, w, b64((double)ia[k]))
            RUN(cl_u64_f64, ia, w); EACH("u64_f64", b64, w, b64((double)(uint64_t)ia[k]))
            RUN(cl_i32_f32, ja, q); EACH("i32_f32", b32, q, b32((float)ja[k]))
            RUN(cl_u32_f32, ja, q); EACH("u32_f32", b32, q, b32((float)(uint32_t)ja[k]))
            memset(w, 0x55, sizeof w);
            int64_t s = cl_sum(a, w, n);
            uint64_t t = 5;
            for (int k = 0; k < n; k++) {
                int64_t h = (int64_t)(a[k] * 0.5);
                t += (uint64_t)h;
                same("sum", n, k, b64(w[k]), b64((double)(int64_t)((uint64_t)(int64_t)a[k] - (uint64_t)h)));
            }
            same("sum", n, -1, (uint64_t)s, t);
            memcpy(d, a, sizeof d);
            cl_inplace(d, n, 0.75);
            for (int k = 0; k < N; k++) { volatile double y = a[k] * 0.75; same("inplace", n, k, b64(d[k]), b64(k < n ? y - (double)(int64_t)y : a[k])); }
            memcpy(d, a, sizeof d); memcpy(w, a, sizeof w);
            cl_carried(d, n);
            for (int k = 0; k < n; k++) w[k + 3] = (double)(int64_t)w[k];
            for (int k = 0; k < N + 3; k++) same("carried", n, k, b64(d[k]), b64(w[k]));
            if (n > 8) { a[n / 2] = round % 3 ? NAN : -INFINITY; a[n / 3] = 0x1p63; p[n / 2] = NAN; p[n / 4] = 0x1p32f; }
            RUN(cl_sat64, a, ib); EACH("sat64", (uint64_t), ib, (uint64_t)sat64(a[k]))
            RUN(cl_sat32, p, jb); EACH("sat32", (uint32_t), jb, satu32(p[k]))
            if (n > 8) { a[n / 2] = a[n / 3] = 1; p[n / 2] = p[n / 4] = 1; }
        }
    }
}

static void traps(void) {
#if !defined(_WIN32)
    static const double bad[] = {NAN, INFINITY, -INFINITY, 0x1p63, -0x1.0000000000001p63, 1e300};
    static const float bad32[] = {NAN, INFINITY, -INFINITY, 0x1p30f, -0x1.000002p30f, 1e30f};
    double *m = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    if (m == MAP_FAILED) { failures++; return; }
    for (int at = 0; at < 24; at++) for (int f = 0; f < 4; f++) {
        for (int k = 0; k < 24; k++) { a[k] = k * 3 + 0.5; p[k] = (float)(k * 3) + 0.5f; }
        a[at] = bad[(at + f) % 6]; p[at] = bad32[(at + f) % 6];
        /* A later trip would trap as well; the first one counts. */
        if (at + 5 < 24) a[at + 5] = NAN;
        memset(m, 0x55, 4096);
        if (f == 3) memcpy(m, a, 24 * sizeof *m);
        fflush(stdout);
        pid_t c = fork();
        if (c < 0) { failures++; return; }
        if (c == 0) {
            struct rlimit none = {0, 0};
            setrlimit(RLIMIT_CORE, &none);
            if (f == 0) cl_f64_i64(a, (int64_t *)m, 24);
            if (f == 1) cl_f32_i32(p, (int32_t *)m, 24);
            if (f == 2) cl_sum(a, m, 24);
            if (f == 3) cl_inplace(m, 24, 1.0);
            _exit(0);
        }
        int st = 0;
        waitpid(c, &st, 0);
        same("trap signal", f, at, WIFSIGNALED(st) != 0, 1);
        for (int k = 0; k < 24; k++) {
            uint64_t got = f == 1 ? (uint32_t)((int32_t *)m)[k] : b64(m[k]), want;
            if (f == 1) want = k < at ? (uint32_t)(int32_t)(p[k] * 2.0f) : 0x55555555u;
            else if (f == 3) want = b64(k < at ? 0.5 : a[k]);
            else if (k >= at) want = 0x5555555555555555u;
            else want = f == 0 ? (uint64_t)(int64_t)a[k] : b64((double)((int64_t)a[k] - (int64_t)(a[k] * 0.5)));
            same("trap stores", f * 100 + at, k, got, want);
        }
    }
#endif
}

int main(void) {
    values();
    traps();
    printf("convert_loop: %u checks, %u failures\n", checks, failures);
    return failures != 0;
}
