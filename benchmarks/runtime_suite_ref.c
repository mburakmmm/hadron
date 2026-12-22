/* M05P/P1.3 runtime suite: C references, one per HIR kernel in runtime_suite.hir, with the same
 * observable semantics: unsigned wrapping integer arithmetic, signed operations only where HIR
 * uses them (sdiv/srem/ashr/icmp.s*), IEEE FP with source operation order (compile with
 * -ffp-contract=off, no fast-math). Every function has the signature
 *     uint64_t r_<case>(const void *a, void *b, intptr_t n)                                   */
#include <stdint.h>
#include <string.h>

typedef uint64_t u64;
typedef int64_t i64;
typedef uint32_t u32;
typedef uint8_t u8;

#define K(name) u64 r_##name(const void *a_, void *b_, intptr_t n)

static inline u64 rotl64(u64 x, unsigned k) { return (x << k) | (x >> (64 - k)); }

/* ---------------------------------------------------------------- scalar / bitwise */

K(hash_mix) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i] ^ acc;
        x ^= x >> 33; x *= 0xff51afd7ed558ccdULL;
        x ^= x >> 33; x *= 0xc4ceb9fe1a85ec53ULL;
        x ^= x >> 33;
        acc += x;
    }
    return acc;
}

K(bitcount) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i], o = x | 1;
        acc += (u64)__builtin_popcountll(x) + (u64)__builtin_ctzll(o) * 3 + (u64)__builtin_clzll(o);
    }
    return acc;
}

static inline u64 brev64(u64 x) {
    x = ((x >> 1) & 0x5555555555555555ULL) | ((x & 0x5555555555555555ULL) << 1);
    x = ((x >> 2) & 0x3333333333333333ULL) | ((x & 0x3333333333333333ULL) << 2);
    x = ((x >> 4) & 0x0f0f0f0f0f0f0f0fULL) | ((x & 0x0f0f0f0f0f0f0f0fULL) << 4);
    return __builtin_bswap64(x);
}

K(bitrev) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i];
        acc = rotl64(acc ^ (brev64(x) + __builtin_bswap64(x)), 7);
    }
    return acc;
}

K(xorshift) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 s = a[i] | 1;
        for (u64 k = 0; k < 8; k++) {
            s ^= s >> 12; s ^= s << 25; s ^= s >> 27;
            s *= 0x2545f4914f6cdd1dULL;
        }
        acc += s;
    }
    return acc;
}

K(gcd) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = (a[i] & 0xffffffffULL) | 1, y = (a[i] >> 32) | 1;
        while (y != 0) { u64 t = x % y; x = y; y = t; }
        acc += x;
    }
    return acc;
}

K(divmix) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i];
        i64 v = (i64)x >> 8; /* arithmetic shift (gcc/clang) */
        i64 d = (i64)((x & 0xff) | 1);
        acc += (u64)(v / d) ^ (u64)(v % d);
    }
    return acc;
}

/* ---------------------------------------------------------------- branches */

K(collatz) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = (a[i] & 0xfffff) | 1, st = 0;
        while (x != 1) {
            st++;
            if (x & 1) x = x * 3 + 1; else x >>= 1;
        }
        acc += st;
    }
    return acc;
}

K(bsearch) {
    const u64 *a = a_; const u64 *s = b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 k = a[i] & 0x3fff;
        intptr_t lo = 0, hi = n;
        while (lo < hi) {
            intptr_t mid = (intptr_t)(((uintptr_t)lo + (uintptr_t)hi) >> 1);
            if (s[mid] < k) lo = mid + 1; else hi = mid;
        }
        acc += (u64)(i64)lo;
        if (lo < n) acc += (s[lo] == k) ? 1000 : 0;
    }
    return acc;
}

K(switch) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i];
        switch (x >> 61) {
        case 0: acc += x & 0xff; break;
        case 1: acc ^= x; break;
        case 2: acc *= 3; break;
        case 3: acc -= x >> 3; break;
        case 4: acc += 17; break;
        case 5: acc = rotl64(acc, 1); break;
        default: acc ^= acc >> 5; break;
        }
    }
    return acc;
}

K(parity) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i];
        if (x & 1) acc += x >> 3; else acc ^= x << 1;
        if ((i64)x < 0) acc += 7;
    }
    return acc;
}

K(runs) {
    const u8 *a = a_; (void)b_;
    intptr_t len = n * 8;
    u8 prev = a[0] & 3;
    u64 run = 1, maxr = 0, cnt = 0;
    for (intptr_t i = 1; i < len; i++) {
        u8 cur = a[i] & 3;
        if (cur == prev) {
            run++;
        } else {
            if (run > maxr) maxr = run;
            run = 1;
            cnt++;
        }
        prev = cur;
    }
    return (cnt << 16) + maxr;
}

/* ---------------------------------------------------------------- calls */

static i64 fib(i64 n) { return n < 2 ? n : (i64)((u64)fib(n - 1) + (u64)fib(n - 2)); }

K(fib) {
    const u64 *a = a_; (void)b_; (void)n;
    return (u64)fib((i64)((a[0] & 1) + 24));
}

static i64 tak(i64 x, i64 y, i64 z) {
    if (y < x) return tak(tak(x - 1, y, z), tak(y - 1, z, x), tak(z - 1, x, y));
    return z;
}

K(tak) {
    const u64 *a = a_; (void)b_; (void)n;
    return (u64)tak((i64)((a[0] & 1) + 18), 12, 6);
}

static u64 mix8(u64 p0, u64 p1, u64 p2, u64 p3, u64 p4, u64 p5, u64 p6, u64 p7) {
    u64 t9 = ((p0 * 3 + p1) ^ (p2 << 1)) + p3 * p4 - (p5 ^ p6) + p7 * 7;
    u64 u1 = t9 ^ (t9 >> 17);
    u64 u2 = u1 * 0x9e3779b97f4a7c15ULL;
    u64 u4 = u2 ^ (u2 >> 29);
    return (rotl64(u4, 11) + p0) ^ p7;
}

K(args8) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i];
        acc += mix8(x, x + 1, acc, (u64)(i64)i, x >> 3, x >> 5, acc >> 7, 9);
    }
    return acc;
}

static u64 f_k0(u64 x) { return x + 0x9e3779b9ULL; }
static u64 f_k1(u64 x) { return x * 5; }
static u64 f_k2(u64 x) { return x ^ (x >> 7); }
static u64 f_k3(u64 x) { return rotl64(x, 13); }
static u64 (*const ktable[4])(u64) = { f_k0, f_k1, f_k2, f_k3 };

K(indirect) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i];
        acc += ktable[x & 3](x ^ acc);
    }
    return acc;
}

static u64 is_odd(u64 x);
static u64 is_even(u64 x) { return x == 0 ? 1 : is_odd(x - 1); }
static u64 is_odd(u64 x) { return x == 0 ? 0 : is_even(x - 1); }

K(evenodd) {
    const u64 *a = a_; (void)b_;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) acc += is_even(a[i] & 255);
    return acc;
}

/* ---------------------------------------------------------------- memory */

K(gather) {
    const u64 *a = a_; (void)b_;
    intptr_t mask = n - 1;
    u64 acc = 0;
    for (intptr_t i = 0; i < n; i++) acc += a[(intptr_t)(a[i] >> 7) & mask];
    return acc;
}

K(chase) {
    const u64 *perm = b_; (void)a_;
    u64 cur = 0, acc = 0;
    for (intptr_t i = 0; i < n; i++) { cur = perm[cur]; acc += cur; }
    return acc;
}

K(histogram) {
    const u64 *a = a_; u32 *h = b_;
    for (int j = 0; j < 256; j++) h[j] = 0;
    for (intptr_t i = 0; i < n; i++) h[a[i] & 255]++;
    u64 acc = 0;
    for (intptr_t k = 0; k < 256; k++) acc += (u64)h[k] * (u64)(k + 1);
    return acc;
}

typedef struct { i64 x, v; int32_t id, flag; } P;

K(aos) {
    const u64 *a = a_; P *p = b_;
    for (intptr_t i = 0; i < n; i++) {
        u64 x = a[i];
        p[i].x = (i64)x;
        p[i].v = (i64)x >> 3;
        p[i].id = (int32_t)(u32)i;
        p[i].flag = (int32_t)(x & 1);
    }
    u64 acc = 0;
    for (intptr_t k = 0; k < n; k++) {
        u64 xv = (u64)p[k].x, vv = (u64)p[k].v;
        u64 xn = p[k].flag != 0 ? xv + vv : xv - vv;
        p[k].x = (i64)xn;
        acc += xn ^ (u64)(u32)p[k].id;
    }
    return acc;
}

K(stackbuf) {
    const u64 *a = a_; (void)b_;
    u64 buf[256];
    u64 acc = 0;
    for (intptr_t base = 0; base < n; base += 256) {
        for (intptr_t j = 0; j < 256; j++) buf[j] = a[base + j] ^ (u64)(i64)j;
        for (intptr_t k = 0; k < 256; k++) acc += buf[255 - k] * (u64)(i64)k;
    }
    return acc;
}

K(strided) {
    const u64 *a = a_; u64 *b = b_;
    intptr_t mask = n - 1;
    for (intptr_t i = 0; i < n; i++) b[i] = a[(i * 17) & mask];
    return b[n - 1];
}

/* ---------------------------------------------------------------- loops */

K(prefix) {
    const u64 *a = a_; u64 *b = b_;
    u64 s = 0;
    for (intptr_t i = 0; i < n; i++) { s += a[i]; b[i] = s; }
    return s;
}

K(matmul_i32) {
    const u32 *a = a_; const u32 *bm = a + 1024; u32 *c = b_; (void)n;
    for (intptr_t i = 0; i < 32; i++)
        for (intptr_t j = 0; j < 32; j++) {
            u32 acc = 0;
            for (intptr_t k = 0; k < 32; k++) acc += a[i * 32 + k] * bm[k * 32 + j];
            c[i * 32 + j] = acc;
        }
    return (u64)c[1023];
}

K(stencil) {
    const u32 *a = a_; u32 *b = b_;
    intptr_t m = n * 2;
    for (intptr_t i = 1; i < m - 1; i++) b[i] = a[i - 1] + a[i] * 2 + a[i + 1];
    return (u64)b[1];
}

K(triangle) {
    const u64 *a = a_; (void)b_; (void)n;
    u64 acc = 0;
    for (intptr_t i = 0; i < 256; i++)
        for (intptr_t j = i + 1; j < 256; j++) acc += (a[i] ^ a[j]) >> ((u64)(i64)j & 7);
    return acc;
}

K(zsplit) {
    const u8 *a = a_; (void)b_;
    intptr_t len = n * 8;
    u64 cur = 0, acc = 0;
    for (intptr_t i = 0; i < len; i++) {
        if (a[i] == 0) { acc += cur * cur; cur = 0; } else cur++;
    }
    return acc;
}

/* ---------------------------------------------------------------- floating point / SIMD */

static u64 f64bits(double d) { u64 r; memcpy(&r, &d, 8); return r; }
static u64 f32bits(float f) { u32 r; memcpy(&r, &f, 4); return (u64)r; }

K(dot_f64) {
    const double *x = a_, *y = x + n; (void)b_;
    double acc = 0.0;
    for (intptr_t i = 0; i < n; i++) acc = acc + x[i] * y[i];
    return f64bits(acc);
}

K(saxpy) {
    const float *x = a_, *y = x + n; float *b = b_;
    for (intptr_t i = 0; i < n; i++) b[i] = 2.5f * x[i] + y[i];
    return 0;
}

K(horner) {
    const double *x = a_; (void)b_;
    double acc = 0.0;
    for (intptr_t i = 0; i < n; i++) {
        double v = x[i];
        acc = acc + ((((0.5 * v + -1.25) * v + 2.0) * v + -0.75) * v + 1.0);
    }
    return f64bits(acc);
}

K(dist) {
    const float *x = a_, *y = x + n; (void)b_;
    float acc = 0.0f;
    for (intptr_t i = 0; i < n; i++) acc = acc + __builtin_sqrtf(x[i] * x[i] + y[i] * y[i]);
    return f32bits(acc);
}

K(vec4) {
    const float *x = a_, *y = x + n; float *b = b_;
    for (intptr_t i = 0; i < n; i++) b[i] = (x[i] + y[i]) * 0.5f - y[i];
    return 0;
}

K(mandel) {
    (void)a_; (void)b_; (void)n;
    double step = 2.5 / 48.0;
    u64 acc = 0;
    for (i64 py = 0; py < 48; py++)
        for (i64 px = 0; px < 48; px++) {
            double cr = (double)px * step - 2.0, ci = (double)py * step - 1.25;
            double zr = 0.0, zi = 0.0;
            i64 k = 0;
            for (; k < 64; k++) {
                double zr2 = zr * zr, zi2 = zi * zi;
                if (zr2 + zi2 > 4.0) break;
                zi = 2.0 * zr * zi + ci;
                zr = (zr2 - zi2) + cr;
            }
            acc += (u64)k;
        }
    return acc;
}

/* ---------------------------------------------------------------- application-like */

K(matmul_f32) {
    const float *a = a_, *bm = a + 1024; float *c = b_; (void)n;
    for (intptr_t i = 0; i < 32; i++)
        for (intptr_t j = 0; j < 32; j++) {
            float acc = 0.0f;
            for (intptr_t k = 0; k < 32; k++) acc = acc + a[i * 32 + k] * bm[k * 32 + j];
            c[i * 32 + j] = acc;
        }
    return 0;
}

K(springs) {
    const double *a = a_; double *x = b_, *v = x + 64; (void)n;
    for (int i = 0; i < 64; i++) { x[i] = a[i]; v[i] = a[64 + i]; }
    for (int s = 0; s < 64; s++)
        for (int p = 0; p < 64; p++) {
            double f = -(0.75 * x[p]) - 0.0625 * v[p];
            double v1 = v[p] + f * 0.015625;
            v[p] = v1;
            x[p] = x[p] + v1 * 0.015625;
        }
    double acc = 0.0;
    for (int q = 0; q < 64; q++) acc = acc + x[q];
    return f64bits(acc);
}

K(tokens) {
    const u8 *a = a_; (void)b_;
    intptr_t len = n * 8;
    u64 st = 0, ids = 0, nums = 0, pun = 0;
    for (intptr_t i = 0; i < len; i++) {
        u8 c = a[i];
        int isl = (u8)((c | 32) - 97) < 26 || c == 95;
        int isd = (u8)(c - 48) < 10;
        if (isl) {
            if (st == 1 || st == 2) continue;
            ids++; st = 1;
        } else if (isd) {
            if (st != 0) continue;
            nums++; st = 2;
        } else if (c == 32) {
            st = 0;
        } else {
            pun++; st = 0;
        }
    }
    return ids + (nums << 20) + (pun << 40);
}

K(isort) {
    const u32 *a = a_; u32 *b = b_; (void)n;
    for (int i = 0; i < 256; i++) b[i] = a[i];
    for (intptr_t k = 1; k < 256; k++) {
        u32 key = b[k];
        intptr_t j = k;
        while (j > 0 && b[j - 1] > key) { b[j] = b[j - 1]; j--; }
        b[j] = key;
    }
    return (u64)b[128];
}

K(minmax_i32) {
    const int32_t *a = a_; (void)b_;
    int32_t mn = 2147483647; u32 mx = 0, s = 0;
    for (intptr_t i = 0; i < n * 4; i++) {
        int32_t x = a[i];
        if (x < mn) mn = x;
        if ((u32)x > mx) mx = (u32)x;
        s += (u32)x;
    }
    return (((u64)(u32)mn) ^ ((u64)mx << 32)) + (u64)s;
}

/* HIR fmin/fmax (HIR.md §5.2): canonical quiet NaN if either operand is NaN, -0 below +0. */
static float hfmin32(float a, float b) {
    if (a != a || b != b) { u32 q = 0x7fc00000u; float f; memcpy(&f, &q, 4); return f; }
    if (a == b) return (f32bits(a) >> 31) ? a : b;
    return a < b ? a : b;
}
static float hfmax32(float a, float b) {
    if (a != a || b != b) { u32 q = 0x7fc00000u; float f; memcpy(&f, &q, 4); return f; }
    if (a == b) return (f32bits(a) >> 31) ? b : a;
    return a > b ? a : b;
}

K(range_f32) {
    const float *a = a_; (void)b_;
    float mn = __builtin_inff(), mx = -__builtin_inff();
    for (intptr_t i = 0; i < n * 2; i++) {
        mn = hfmin32(mn, a[i]);
        mx = hfmax32(mx, a[i]);
    }
    return f32bits(mn) | (f32bits(mx) << 32);
}

K(shiftmix) {
    const u32 *a = a_; u32 *b = b_;
    intptr_t m = n * 4;
    for (intptr_t i = 0; i < m; i++) {
        u32 x = a[i];
        b[i] = ((x >> 3) ^ (x << 5)) + (u32)((int32_t)x >> 7);
    }
    return (u64)b[1] | ((u64)b[m - 1] << 32);
}

K(clampsel) {
    const u32 *a = a_; u32 *b = b_;
    intptr_t m = n * 4;
    for (intptr_t i = 0; i < m; i++) {
        int32_t x = (int32_t)a[i];
        b[i] = x < 0 ? 0u - (u32)x : (x > 1000000 ? 1000000u : (u32)x * 3u);
    }
    return (u64)b[1] | ((u64)b[m - 1] << 32);
}

K(condsum) {
    const u32 *a = a_; (void)b_;
    intptr_t m = n * 4;
    u32 s = 0;
    for (intptr_t i = 0; i < m; i++) {
        if ((int32_t)a[i] > 1000) s += a[i];
    }
    return (u64)s;
}
