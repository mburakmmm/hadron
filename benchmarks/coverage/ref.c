/* M05P/P6.0d coverage suite: C references of suite.hir (wrapping unsigned integers, explicit
 * saturation and overflow tests, no FP contraction or reassociation). */
#include <math.h>
#include <stdint.h>
#include <string.h>

#define K(name) uint64_t r_##name(const void *av, void *bv, intptr_t n)
#define UNUSED (void)av; (void)bv; (void)n

static uint64_t rotl64(uint64_t x, unsigned k) { return (x << k) | (x >> (64 - k)); }
static uint32_t load32(const uint8_t *p) { uint32_t v; memcpy(&v, p, 4); return v; }

K(ovfsum) {
    const int64_t *a = av;
    int64_t acc = 0;
    uint64_t cnt = 0;
    UNUSED;
    for (intptr_t i = 0; i < n; i++) {
        int64_t s;
        if (__builtin_add_overflow(acc, a[i] >> 4, &s)) { s >>= 1; cnt++; }
        acc = s;
    }
    return (uint64_t)acc ^ (cnt << 48);
}

K(trapmath) {
    const uint64_t *a = av;
    int64_t acc = 0;
    UNUSED;
    for (intptr_t i = 0; i < n; i++) {
        int32_t t, u;
        if (__builtin_mul_overflow((int32_t)((uint32_t)a[i] & 1023), 1000, &t)) __builtin_trap();
        if (__builtin_sub_overflow(t, (int32_t)i, &u)) __builtin_trap();
        if (__builtin_add_overflow(acc, (int64_t)u, &acc)) __builtin_trap();
    }
    return (uint64_t)acc;
}

static int32_t sat_add(int32_t x, int32_t y) {
    int32_t r;
    return __builtin_add_overflow(x, y, &r) ? (x < 0 ? INT32_MIN : INT32_MAX) : r;
}
static int32_t sat_sub(int32_t x, int32_t y) {
    int32_t r;
    return __builtin_sub_overflow(x, y, &r) ? (x < 0 ? INT32_MIN : INT32_MAX) : r;
}
K(satmix) {
    const int32_t *a = av;
    int32_t *b = bv;
    for (intptr_t i = 0; i < n; i++) b[i] = sat_sub(sat_add(a[i], a[n + i]), 100000);
    return 0;
}

static int32_t sat_i32(double x) {
    if (x != x) return 0;
    if (x <= -2147483648.0) return INT32_MIN;
    if (x >= 2147483647.0) return INT32_MAX;
    return (int32_t)x;
}
K(quant) {
    const double *a = av;
    int32_t *b = bv;
    double acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        const double y = a[i] * 1000.0;
        b[i] = sat_i32(y);
        const double e = y - (double)b[i];
        acc += e * e;
    }
    uint64_t r;
    memcpy(&r, &acc, 8);
    return r;
}

K(mixedfp) {
    const float *a = av;
    float *b = bv;
    for (intptr_t i = 0; i < n; i++) b[i] = copysignf((float)sqrt((double)a[i] * (double)a[i] + 0.5), a[i]);
    return 0;
}

/* The explicit-SIMD references use the compiler's own vector types. */
typedef uint32_t u32x4 __attribute__((vector_size(16)));
typedef int32_t i32x4 __attribute__((vector_size(16)));
typedef float f32x4 __attribute__((vector_size(16)));
K(vmix) {
    const uint32_t *a = av;
    uint32_t *b = bv;
    u32x4 acc = { 0, 0, 0, 0 };
    for (intptr_t i = 0; i < n; i += 4) {
        u32x4 x, y;
        memcpy(&x, a + i, 16);
        memcpy(&y, a + n + i, 16);
        const u32x4 m = (u32x4)((i32x4)x < (i32x4)y);
        const u32x4 hi = (y & m) | (x & ~m), lo = (x & m) | (y & ~m);
        const u32x4 s = __builtin_shufflevector(hi, lo, 0, 5, 2, 7);
        const u32x4 r = __builtin_shufflevector(s, s, 3, 2, 1, 0) ^ (hi - lo);
        memcpy(b + i, &r, 16);
        acc += r;
    }
    return (uint32_t)(acc[0] + acc[1] + acc[2] + acc[3]);
}

K(vdot) {
    const float *a = av;
    float acc = 0;
    UNUSED;
    for (intptr_t i = 0; i < n; i += 4) {
        f32x4 x, y;
        memcpy(&x, a + i, 16);
        memcpy(&y, a + n + i, 16);
        const f32x4 m = x * y;
        acc += ((m[0] + m[1]) + m[2]) + m[3];
    }
    uint32_t r;
    memcpy(&r, &acc, 4);
    return r;
}

K(vhash) {
    const uint32_t *a = av;
    u32x4 h = { 0, 0, 0, 0 };
    UNUSED;
    for (intptr_t i = 0; i < 2 * n; i += 4) {
        u32x4 x;
        memcpy(&x, a + i, 16);
        x *= 0xcc9e2d51u;
        x = (x << 15) | (x >> 17);
        h = (h ^ (x * 0x1b873593u)) * 5u;
    }
    return (h[0] | (uint64_t)h[1] << 32) + (h[2] | (uint64_t)h[3] << 32);
}

K(acount) {
    const uint64_t *a = av;
    uint64_t *b = bv, acc = 0;
    for (intptr_t i = 0; i < n; i++) acc += __atomic_fetch_add(&b[a[i] & 255], 1, __ATOMIC_RELAXED);
    return acc;
}

K(casupd) {
    const uint64_t *a = av;
    uint64_t *b = bv, acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t *q = &b[a[i] & 7], cur = __atomic_load_n(q, __ATOMIC_RELAXED), next;
        do next = cur * 5 + a[i];
        while (!__atomic_compare_exchange_n(q, &cur, next, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE));
        __atomic_store_n(&b[64], next, __ATOMIC_RELEASE);
        acc ^= __atomic_load_n(&b[64], __ATOMIC_ACQUIRE);
    }
    return acc;
}

K(copyrec) {
    const uint64_t *a = av;
    uint8_t *b = bv;
    size_t off = 0;
    for (intptr_t i = 0; i < n; i++) {
        const size_t len = (a[i] & 63) + 1;
        memcpy(b + off, (const uint8_t *)av + (a[i] >> 8 & 16383), len);
        off += len;
    }
    return off;
}

K(slide) {
    const uint64_t *a = av;
    uint8_t *b = bv;
    (void)n;
    memset(b, 42, 2048);
    for (int i = 0; i < 512; i++) {
        memmove(b + 8, b, (a[i] & 1023) + 1);
        memcpy(b, &a[i], 8);
    }
    return 0;
}

K(press) {
    const uint64_t *a = av;
    uint64_t s[18] = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }, sum = 0;
    UNUSED;
    for (intptr_t i = 0; i < n; i++) {
        const uint64_t x = a[i];
        const uint64_t v0 = rotl64((s[0] + s[7]) ^ x, 1);
        const uint64_t v1 = rotl64((s[1] + s[8]) ^ x, 6);
        const uint64_t v2 = rotl64((s[2] + s[9]) ^ x, 11);
        const uint64_t v3 = rotl64((s[3] + s[10]) ^ x, 16);
        const uint64_t v4 = rotl64((s[4] + s[11]) ^ x, 21);
        const uint64_t v5 = rotl64((s[5] + s[12]) ^ x, 26);
        const uint64_t v6 = rotl64((s[6] + s[13]) ^ x, 31);
        const uint64_t v7 = rotl64((s[7] + s[14]) ^ x, 36);
        const uint64_t v8 = rotl64((s[8] + s[15]) ^ x, 41);
        const uint64_t v9 = rotl64((s[9] + s[16]) ^ x, 46);
        const uint64_t v10 = rotl64((s[10] + s[17]) ^ x, 51);
        const uint64_t v11 = rotl64((s[11] + s[0]) ^ x, 56);
        const uint64_t v12 = rotl64((s[12] + s[1]) ^ x, 61);
        const uint64_t v13 = rotl64((s[13] + s[2]) ^ x, 3);
        const uint64_t v14 = rotl64((s[14] + s[3]) ^ x, 8);
        const uint64_t v15 = rotl64((s[15] + s[4]) ^ x, 13);
        const uint64_t v16 = rotl64((s[16] + s[5]) ^ x, 18);
        const uint64_t v17 = rotl64((s[17] + s[6]) ^ x, 23);
        s[0] = v0;
        s[1] = v1;
        s[2] = v2;
        s[3] = v3;
        s[4] = v4;
        s[5] = v5;
        s[6] = v6;
        s[7] = v7;
        s[8] = v8;
        s[9] = v9;
        s[10] = v10;
        s[11] = v11;
        s[12] = v12;
        s[13] = v13;
        s[14] = v14;
        s[15] = v15;
        s[16] = v16;
        s[17] = v17;
    }
    for (int k = 0; k < 18; k++) sum += s[k];
    return sum;
}

K(aliasp) {
    const uint64_t *a = av;
    uint64_t *b = bv, *ps = b + (a[0] & 7), *po = ps + 1;
    *ps = 3;
    *po = 7;
    for (intptr_t i = 0; i < n; i++) b[16 + i] = a[i] * *ps + *po;
    return 0;
}

K(json) {
    const uint8_t *a = av;
    uint8_t *b = bv;
    uint64_t h = 0;
    intptr_t i = 0, sp = 0;
    while (i < n) {
        const uint8_t c = a[i];
        if ((uint8_t)(c - '0') < 10) {
            uint64_t v = 0;
            while (i < n && (uint8_t)(a[i] - '0') < 10) v = v * 10 + (uint8_t)(a[i++] - '0');
            h += v;
            continue;
        }
        i++;
        switch (c) {
        case '"':
            for (;;) {
                if (i >= n) return 0;
                if (a[i] == '"') break;
                h = (h ^ a[i]) * 0x100000001b3u;
                i += a[i] == '\\' ? 2 : 1;
            }
            i++;
            break;
        case '{': case '[': b[sp++] = c; break;
        case '}': case ']':
            if (sp == 0 || (uint8_t)(b[sp - 1] + 2) != c) return 0;
            h += (uint64_t)sp--;
            break;
        case 't': case 'n': i += 3; break;
        case 'f': i += 4; break;
        default: break;
        }
    }
    return sp == 0 ? h : 0;
}

K(vm) {
    const uint64_t *a = av;
    uint64_t *r = bv, *mem = r + 16;
    memset(r, 0, (size_t)n * 8 + 128);
    for (intptr_t pc = 0;;) {
        const uint64_t w = a[pc++];
        uint64_t *d = &r[w >> 8 & 15];
        const uint64_t s = r[w >> 16 & 15], t = r[w >> 24 & 15];
        const int64_t imm = (int64_t)w >> 32;
        switch (w & 255) {
        case 1: *d = (uint64_t)imm; break;
        case 2: *d = s + t; break;
        case 3: *d = s - t; break;
        case 4: *d = s * t; break;
        case 5: *d = s ^ t; break;
        case 6: *d = mem[s]; break;
        case 7: mem[s] = t; break;
        case 8: if (s != t) pc = imm; break;
        case 9: if ((int64_t)s < (int64_t)t) pc = imm; break;
        case 10: pc = imm; break;
        default: return *d;
        }
    }
}

K(lz) {
    const uint8_t *a = av;
    uint32_t *tab = bv;
    uint8_t *out = (uint8_t *)bv + 16384;
    intptr_t i = 0, o = 0;
    memset(tab, 0, 16384);
    while (i <= n - 4) {
        const uint32_t w = load32(a + i), h = (w * 0x9e3779b1u) >> 20, c = tab[h];
        tab[h] = (uint32_t)(i + 1);
        if (c != 0 && load32(a + c - 1) == w) {
            const intptr_t cp = (intptr_t)c - 1;
            intptr_t l = 4;
            while (i + l < n && l < 255 && a[i + l] == a[cp + l]) l++;
            const uint16_t dist = (uint16_t)(i - cp);
            out[o] = 128;
            out[o + 1] = (uint8_t)(l - 4);
            memcpy(out + o + 2, &dist, 2);
            o += 4;
            i += l;
        } else {
            out[o++] = (uint8_t)w;
            i++;
        }
    }
    while (i < n) out[o++] = a[i++];
    return (uint64_t)o;
}

K(nn) {
    const int8_t *x = av, *w1 = x + 256, *w2 = x + 16640;
    int32_t *res = bv;
    int8_t *hid = (int8_t *)bv + 64;
    (void)n;
    for (int i = 0; i < 64; i++) {
        int32_t acc = 0;
        for (int j = 0; j < 256; j++) acc += w1[i * 256 + j] * x[j];
        acc >>= 9;
        if (acc < 0) acc = 0;
        if (acc > 127) acc = 127;
        hid[i] = (int8_t)acc;
    }
    for (int k = 0; k < 10; k++) {
        int32_t acc = 0;
        for (int q = 0; q < 64; q++) acc += w2[k * 64 + q] * hid[q];
        res[k] = acc;
    }
    return 0;
}
