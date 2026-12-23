/* M05P/P6.0b held-out kernel set: C references r_<case>, semantically identical to suite.hir
 * (wrapping unsigned arithmetic, strict IEEE without contraction; compiled -ffp-contract=off). */
#include <stdint.h>
#include <string.h>

/* ---------------------------------------------------------------- hash */
#define ROTL32(x, r) (((x) << (r)) | ((x) >> (32 - (r))))
#define ROTR32(x, r) (((x) >> (r)) | ((x) << (32 - (r))))
#define ROTL64(x, r) (((x) << (r)) | ((x) >> (64 - (r))))

uint64_t r_crc32(const void *a, void *b, intptr_t n) {
    (void)b;
    const uint8_t *p = a;
    uint32_t c = 0xffffffffu;
    for (intptr_t i = 0; i < n; i++) {
        c ^= p[i];
        for (int k = 0; k < 8; k++) c = (c >> 1) ^ (0xedb88320u & (0u - (c & 1u)));
    }
    return (uint32_t)~c;
}

uint64_t r_murmur32(const void *a, void *b, intptr_t n) {
    const uint32_t *w = a;
    uint32_t *o = b;
    uint64_t acc = 0;
    for (intptr_t r = 0; r < n; r++) {
        uint32_t h = (uint32_t)r;
        for (int k = 0; k < 16; k++) {
            uint32_t x = w[r * 16 + k] * 0xcc9e2d51u;
            x = ROTL32(x, 15) * 0x1b873593u;
            h ^= x;
            h = ROTL32(h, 13) * 5u + 0xe6546b64u;
        }
        h ^= 64u;
        h ^= h >> 16; h *= 0x85ebca6bu; h ^= h >> 13; h *= 0xc2b2ae35u; h ^= h >> 16;
        o[r] = h;
        acc = ROTL64(acc, 7) + h;
    }
    return acc;
}

static void arx_qr(uint32_t *x, int a, int b, int c, int d) {
    x[a] += x[b]; x[d] ^= x[a]; x[d] = ROTL32(x[d], 16);
    x[c] += x[d]; x[b] ^= x[c]; x[b] = ROTL32(x[b], 12);
    x[a] += x[b]; x[d] ^= x[a]; x[d] = ROTL32(x[d], 8);
    x[c] += x[d]; x[b] ^= x[c]; x[b] = ROTL32(x[b], 7);
}

uint64_t r_arx_perm(const void *a, void *b, intptr_t n) {
    const uint32_t *in = a;
    uint32_t *o = b;
    uint64_t acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t x[16];
        for (int k = 0; k < 16; k++) x[k] = in[i * 16 + k];
        for (int r = 0; r < 10; r++) {
            arx_qr(x, 0, 4, 8, 12); arx_qr(x, 1, 5, 9, 13); arx_qr(x, 2, 6, 10, 14); arx_qr(x, 3, 7, 11, 15);
            arx_qr(x, 0, 5, 10, 15); arx_qr(x, 1, 6, 11, 12); arx_qr(x, 2, 7, 8, 13); arx_qr(x, 3, 4, 9, 14);
        }
        for (int k = 0; k < 16; k++) {
            uint32_t v = x[k] + in[i * 16 + k];
            o[i * 16 + k] = v;
            acc = ROTL64(acc, 5) ^ v;
        }
    }
    return acc;
}

static const uint32_t SHA_K[64] = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0xfc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x6ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
};

uint64_t r_sha256(const void *a, void *b, intptr_t n) {
    const uint32_t *in = a;
    uint32_t *o = b;
    uint32_t s[8] = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 };
    for (intptr_t i = 0; i < n; i++) {
        uint32_t w[64];
        for (int t = 0; t < 16; t++) w[t] = in[i * 16 + t];
        for (int t = 16; t < 64; t++) {
            uint32_t s0 = ROTR32(w[t - 15], 7) ^ ROTR32(w[t - 15], 18) ^ (w[t - 15] >> 3);
            uint32_t s1 = ROTR32(w[t - 2], 17) ^ ROTR32(w[t - 2], 19) ^ (w[t - 2] >> 10);
            w[t] = w[t - 16] + s0 + w[t - 7] + s1;
        }
        uint32_t va = s[0], vb = s[1], vc = s[2], vd = s[3], ve = s[4], vf = s[5], vg = s[6], vh = s[7];
        for (int t = 0; t < 64; t++) {
            uint32_t S1 = ROTR32(ve, 6) ^ ROTR32(ve, 11) ^ ROTR32(ve, 25);
            uint32_t ch = (ve & vf) ^ (~ve & vg);
            uint32_t t1 = vh + S1 + ch + SHA_K[t] + w[t];
            uint32_t S0 = ROTR32(va, 2) ^ ROTR32(va, 13) ^ ROTR32(va, 22);
            uint32_t mj = (va & vb) ^ (va & vc) ^ (vb & vc);
            uint32_t t2 = S0 + mj;
            vh = vg; vg = vf; vf = ve; ve = vd + t1; vd = vc; vc = vb; vb = va; va = t1 + t2;
        }
        s[0] += va; s[1] += vb; s[2] += vc; s[3] += vd; s[4] += ve; s[5] += vf; s[6] += vg; s[7] += vh;
    }
    uint64_t acc = 0;
    for (int j = 0; j < 8; j++) { o[j] = s[j]; acc = ROTL64(acc, 8) ^ s[j]; }
    return acc;
}

/* ---------------------------------------------------------------- parse */
uint64_t r_utf8(const void *a, void *b, intptr_t n) {
    (void)b;
    const uint8_t *p = a;
    uint64_t cp = 0, bad = 0;
    intptr_t i = 0;
    while (i < n) {
        uint32_t c = p[i];
        if (c < 0x80) { i++; cp++; continue; }
        intptr_t need; uint32_t lo, hi;
        if (c < 0xc2) goto invalid;
        if (c < 0xe0) { need = 1; lo = 0x80; hi = 0xbf; }
        else if (c < 0xf0) { need = 2; lo = c == 0xe0 ? 0xa0 : 0x80; hi = c == 0xed ? 0x9f : 0xbf; }
        else if (c < 0xf5) { need = 3; lo = c == 0xf0 ? 0x90 : 0x80; hi = c == 0xf4 ? 0x8f : 0xbf; }
        else goto invalid;
        if (!(i + need < n)) goto invalid;
        if (p[i + 1] < lo || p[i + 1] > hi) goto invalid;
        for (intptr_t k = 2; k <= need; k++)
            if ((p[i + k] & 0xc0) != 0x80) goto invalid;
        i += need + 1; cp++;
        continue;
    invalid:
        i++; bad++;
    }
    return cp | (bad << 32);
}

static int tk_alpha(uint32_t c) { uint32_t l = c | 0x20; return (l >= 97 && l <= 122) || c == 95; }
static int tk_digit(uint32_t c) { return c >= 48 && c <= 57; }
static int tk_hex(uint32_t c) { uint32_t l = c | 0x20; return tk_digit(c) || (l >= 97 && l <= 102); }

uint64_t r_tokenize(const void *a, void *b, intptr_t n) {
    const uint8_t *p = a;
    uint64_t *cnt = b;
    uint64_t h = 0xcbf29ce484222325ull;
    intptr_t i = 0;
    while (i < n) {
        uint32_t c = p[i];
        intptr_t j;
        uint64_t kind;
        if (c == 32 || c == 10 || c == 9) { i++; continue; }
        if (tk_alpha(c)) {
            j = i + 1;
            while (j < n && (tk_alpha(p[j]) || tk_digit(p[j]))) j++;
            kind = 1;
        } else if (tk_digit(c)) {
            if (c == 48 && i + 1 < n && p[i + 1] == 120) {
                j = i + 2;
                while (j < n && tk_hex(p[j])) j++;
                kind = 3;
            } else {
                j = i + 1;
                while (j < n && tk_digit(p[j])) j++;
                kind = 2;
            }
        } else if (c == 34) {
            j = i + 1;
            kind = 4;
            for (;;) {
                if (j >= n) { j = n; break; }
                if (p[j] == 34) { j++; break; }
                j = p[j] == 92 ? j + 2 : j + 1;
                if (j > n) j = n;
            }
        } else if (c == 47 && i + 1 < n && p[i + 1] == 47) {
            j = i + 2;
            while (j < n && p[j] != 10) j++;
            kind = 5;
        } else if (i + 1 < n &&
                   ((((c == 61) | (c == 60) | (c == 62) | (c == 33)) && p[i + 1] == 61) ||
                    (((c == 38) | (c == 124)) && p[i + 1] == c))) {
            j = i + 2;
            kind = 6;
        } else {
            j = i + 1;
            kind = 7;
        }
        cnt[kind]++;
        h = (h ^ (kind | ((uint64_t)(int64_t)(j - i) << 3))) * 0x100000001b3ull;
        i = j;
    }
    return h;
}

uint64_t r_leb128(const void *a, void *b, intptr_t n) {
    const uint8_t *p = a;
    uint64_t *o = b;
    intptr_t pos = 0, cnt = 0;
    uint64_t sum = 0;
    while (pos < n) {
        intptr_t q = pos;
        uint64_t v = 0, sh = 0;
        for (;;) {
            if (!(q < n && sh < 64)) goto out;
            uint64_t c = p[q++];
            v |= (c & 0x7f) << sh;
            sh += 7;
            if (!(c & 0x80)) break;
        }
        uint64_t val = (v >> 1) ^ (0 - (v & 1));
        o[cnt++] = val;
        sum += val;
        pos = q;
    }
out:
    return sum ^ ((uint64_t)(int64_t)cnt << 48);
}

static const char B64[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

uint64_t r_base64(const void *a, void *b, intptr_t n) {
    const uint8_t *p = a;
    uint8_t *o = b;
    intptr_t i = 0, k = 0;
    for (; i + 3 <= n; i += 3) {
        uint32_t g = (uint32_t)p[i] << 16 | (uint32_t)p[i + 1] << 8 | p[i + 2];
        o[k++] = B64[(g >> 18) & 63]; o[k++] = B64[(g >> 12) & 63];
        o[k++] = B64[(g >> 6) & 63]; o[k++] = B64[g & 63];
    }
    intptr_t rem = n - i;
    if (rem == 2) {
        uint32_t g = (uint32_t)p[i] << 16 | (uint32_t)p[i + 1] << 8;
        o[k++] = B64[(g >> 18) & 63]; o[k++] = B64[(g >> 12) & 63]; o[k++] = B64[(g >> 6) & 63];
        o[k++] = '=';
    } else if (rem == 1) {
        uint32_t g = (uint32_t)p[i] << 16;
        o[k++] = B64[(g >> 18) & 63]; o[k++] = B64[(g >> 12) & 63];
        o[k++] = '='; o[k++] = '=';
    }
    return (uint64_t)(int64_t)k;
}

/* ---------------------------------------------------------------- dispatch */
uint64_t r_vm(const void *a, void *b, intptr_t n) {
    const uint8_t *code = a;
    uint64_t *o = b;
    uint64_t r[8];
    for (int k = 0; k < 8; k++) r[k] = (uint64_t)(k + 1) * 0x9e3779b97f4a7c15ull;
    r[7] = (uint64_t)(int64_t)n;
    intptr_t pc = 0;
    for (;;) {
        const uint8_t *ins = code + pc * 4;
        unsigned op = ins[0], d = ins[1] & 7, s = ins[2] & 7, t = ins[3] & 7;
        uint64_t imm = ins[3], x = r[s], y = r[t], v;
        intptr_t pc1 = pc + 1;
        switch (op) {
        case 1: v = x + y; break;
        case 2: v = x - y; break;
        case 3: v = x * y; break;
        case 4: v = x ^ y; break;
        case 5: v = x >> (imm & 63); break;
        case 6: { unsigned q = (unsigned)(imm & 63); v = q ? (x << q) | (x >> (64 - q)) : x; } break;
        case 7: v = x + imm; break;
        case 8:
            r[d] -= 1;
            pc = r[d] != 0 ? (intptr_t)ins[3] : pc1;
            continue;
        case 9: v = x < y ? x : y; break;
        default: goto halt;
        }
        r[d] = v;
        pc = pc1;
    }
halt:;
    uint64_t acc = 0;
    for (int j = 0; j < 8; j++) { o[j] = r[j]; acc = ROTL64(acc, 11) ^ r[j]; }
    return acc;
}

uint64_t r_nfa(const void *a, void *b, intptr_t n) {
    (void)b;
    const uint64_t *delta = a;
    uint64_t accm = delta[256], st = delta[257];
    const uint8_t *cls = (const uint8_t *)a + 2064, *txt = (const uint8_t *)a + 2320;
    uint64_t set = st, m = 0;
    for (intptr_t i = 0; i < n; i++) {
        unsigned k = cls[txt[i]];
        uint64_t nx = st;
        for (uint64_t rem = set; rem; rem &= rem - 1) nx |= delta[(unsigned)__builtin_ctzll(rem) * 4 + k];
        m += (nx & accm) != 0;
        set = nx;
    }
    return m ^ set;
}

typedef uint64_t (*fn2)(uint64_t, uint64_t);
static uint64_t fp0(uint64_t x, uint64_t y) { return x + y; }
static uint64_t fp1(uint64_t x, uint64_t y) { return x ^ ROTL64(y, 17); }
static uint64_t fp2(uint64_t x, uint64_t y) { return x * (y | 1); }
static uint64_t fp3(uint64_t x, uint64_t y) { return x - y; }
static uint64_t fp4(uint64_t x, uint64_t y) { return ROTL64(x, 9) + y; }
static uint64_t fp5(uint64_t x, uint64_t y) { return (x >> 3) ^ y; }
static uint64_t fp6(uint64_t x, uint64_t y) { return x ^ (y * 3); }
static uint64_t fp7(uint64_t x, uint64_t y) { return (x < y ? x : y) + 0x1234567; }
static fn2 const FPTAB[8] = { fp0, fp1, fp2, fp3, fp4, fp5, fp6, fp7 };

uint64_t r_fnchain(const void *a, void *b, intptr_t n) {
    const uint64_t *x = a;
    uint64_t *o = b;
    uint64_t acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        acc = FPTAB[(x[i] ^ acc) & 7](acc, x[i]);
        o[i] = acc;
    }
    return acc;
}

/* ---------------------------------------------------------------- sort / search */
static void qs_ins(uint32_t *p, intptr_t lo, intptr_t hi) {
    for (intptr_t i = lo + 1; i < hi; i++) {
        uint32_t v = p[i];
        intptr_t j = i;
        while (j > lo && p[j - 1] > v) { p[j] = p[j - 1]; j--; }
        p[j] = v;
    }
}

static void qs(uint32_t *p, intptr_t lo, intptr_t hi) {
    while (hi - lo > 16) {
        intptr_t len = hi - lo, mid = lo + (intptr_t)((uintptr_t)len >> 1), last = hi - 1;
        uint32_t a0 = p[lo], a1 = p[mid], a2 = p[last];
        intptr_t ia = a1 < a2 ? mid : (a0 < a2 ? last : lo);
        intptr_t ib = a0 < a2 ? lo : (a1 < a2 ? last : mid);
        intptr_t mi = a0 < a1 ? ia : ib;
        uint32_t pv = p[mi];
        p[mi] = a0;
        p[lo] = pv;
        intptr_t i = lo - 1, j = hi;
        for (;;) {
            do i++; while (p[i] < pv);
            do j--; while (p[j] > pv);
            if (i >= j) break;
            uint32_t t = p[i]; p[i] = p[j]; p[j] = t;
        }
        intptr_t m2 = j + 1;
        if (m2 - lo < hi - m2) { qs(p, lo, m2); lo = m2; }
        else { qs(p, m2, hi); hi = m2; }
    }
    qs_ins(p, lo, hi);
}

uint64_t r_qsort(const void *a, void *b, intptr_t n) {
    (void)a;
    uint32_t *p = b;
    qs(p, 0, n);
    return (uint64_t)p[0] | (uint64_t)p[n - 1] << 32;
}

static void sift(uint64_t *p, intptr_t root, intptr_t end) {
    for (;;) {
        intptr_t c = root * 2 + 1;
        if (!(c < end)) return;
        uint64_t vc = p[c];
        if (c + 1 < end && vc < p[c + 1]) { c = c + 1; vc = p[c]; }
        uint64_t vr = p[root];
        if (!(vr < vc)) return;
        p[root] = vc;
        p[c] = vr;
        root = c;
    }
}

uint64_t r_heapsort(const void *a, void *b, intptr_t n) {
    (void)a;
    uint64_t *p = b;
    for (intptr_t s = (n - 2) >> 1; s >= 0; s--) sift(p, s, n);
    for (intptr_t e = n - 1; e > 0; e--) {
        uint64_t t = p[0]; p[0] = p[e]; p[e] = t;
        sift(p, 0, e);
    }
    return p[0] ^ p[n - 1];
}

uint64_t r_msort(const void *a, void *b, intptr_t n) {
    (void)a;
    uint64_t *src = b, *dst = (uint64_t *)b + n;
    for (intptr_t w = 1; w < n; w *= 2) {
        for (intptr_t lo = 0; lo < n; lo += 2 * w) {
            intptr_t mid = lo + w > n ? n : lo + w, hi = lo + 2 * w > n ? n : lo + 2 * w;
            intptr_t i = lo, j = mid;
            for (intptr_t k = lo; k < hi; k++) {
                if (i < mid && (j >= hi || !((int32_t)(uint32_t)(src[j] >> 32) < (int32_t)(uint32_t)(src[i] >> 32))))
                    dst[k] = src[i++];
                else
                    dst[k] = src[j++];
            }
        }
        uint64_t *t = src; src = dst; dst = t;
    }
    uint64_t *p = b;
    if (src != p)
        for (intptr_t c = 0; c < n; c++) p[c] = src[c];
    return p[0] ^ p[n - 1];
}

static uint64_t hs_count(const uint8_t *t, intptr_t n, const uint8_t *pat, intptr_t m) {
    uint64_t skip[256];
    for (int c = 0; c < 256; c++) skip[c] = (uint64_t)(int64_t)m;
    for (intptr_t k = 0; k < m - 1; k++) skip[pat[k]] = (uint64_t)(int64_t)(m - 1 - k);
    uint64_t acc = 0;
    for (intptr_t pos = 0; pos <= n - m;) {
        intptr_t j = m - 1;
        while (j >= 0 && t[pos + j] == pat[j]) j--;
        if (j < 0) acc = acc * 31 + (uint64_t)(int64_t)pos;
        pos += (intptr_t)skip[t[pos + m - 1]];
    }
    return acc;
}

uint64_t r_hsearch(const void *a, void *b, intptr_t n) {
    (void)b;
    const uint8_t *t = a;
    uint64_t r0 = hs_count(t, n, t + 100, 5), r1 = hs_count(t, n, t + 4000, 8);
    uint64_t r2 = hs_count(t, n, t + 9000, 13), r3 = hs_count(t, n, t + 20000, 21);
    uint64_t x = ROTL64(r0, 13) ^ r1;
    x = ROTL64(x, 13) ^ r2;
    return ROTL64(x, 13) ^ r3;
}

/* ---------------------------------------------------------------- data structures */
uint64_t r_htab(const void *a, void *b, intptr_t n) {
    const uint64_t *x = a;
    uint64_t *t = b;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t key = ((x[i] >> 20) % 6000 + 1) * 0x9e37;
        intptr_t s = (intptr_t)((key * 0x9e3779b97f4a7c15ull) >> 50);
        for (;;) {
            if (t[2 * s] == 0) { t[2 * s] = key; t[2 * s + 1] = (uint64_t)(int64_t)i; break; }
            if (t[2 * s] == key) { t[2 * s + 1] += (uint64_t)(int64_t)i; break; }
            s = (s + 1) & 16383;
        }
    }
    uint64_t sum = 0, miss = 0;
    for (intptr_t j = 0; j < n; j++) {
        uint64_t key = ((x[j] >> 7) % 12000 + 1) * 0x9e37;
        intptr_t s = (intptr_t)((key * 0x9e3779b97f4a7c15ull) >> 50);
        for (;;) {
            if (t[2 * s] == 0) { miss++; break; }
            if (t[2 * s] == key) { sum += t[2 * s + 1]; break; }
            s = (s + 1) & 16383;
        }
    }
    return sum ^ (miss << 40);
}

static intptr_t hp_up(uint64_t *h, intptr_t size, uint64_t key) {
    intptr_t i = size;
    while (i > 0) {
        intptr_t par = (i - 1) >> 1;
        if (!(key < h[par])) break;
        h[i] = h[par];
        i = par;
    }
    h[i] = key;
    return size + 1;
}

static void hp_down(uint64_t *h, intptr_t size) {
    uint64_t key = h[0];
    intptr_t i = 0;
    for (;;) {
        intptr_t c = 2 * i + 1;
        if (!(c < size)) break;
        uint64_t vc = h[c];
        if (c + 1 < size && h[c + 1] < vc) { c = c + 1; vc = h[c]; }
        if (!(vc < key)) break;
        h[i] = vc;
        i = c;
    }
    h[i] = key;
}

static intptr_t dj_relax(uint64_t *dist, uint64_t *h, const uint8_t *w, intptr_t size, intptr_t v, uint64_t d) {
    uint64_t nd = d + (w[v] & 15) + 1;
    if (nd < dist[v]) {
        dist[v] = nd;
        return hp_up(h, size, nd << 16 | (uint64_t)(int64_t)v);
    }
    return size;
}

uint64_t r_dijkstra(const void *a, void *b, intptr_t n) {
    const uint8_t *w = a;
    uint64_t *dist = b;
    intptr_t nn = n * n;
    uint64_t *h = dist + nn;
    for (intptr_t k = 0; k < nn; k++) dist[k] = 0x7fffffffffffffffull;
    dist[0] = 0;
    h[0] = 0;
    intptr_t size = 1;
    while (size != 0) {
        uint64_t top = h[0];
        size--;
        h[0] = h[size];
        hp_down(h, size);
        uint64_t d = top >> 16;
        intptr_t u = (intptr_t)(top & 0xffff);
        if (d > dist[u]) continue;
        intptr_t row = u / n, col = u - row * n;
        if (row > 0) size = dj_relax(dist, h, w, size, u - n, d);
        if (row < n - 1) size = dj_relax(dist, h, w, size, u + n, d);
        if (col > 0) size = dj_relax(dist, h, w, size, u - 1, d);
        if (col < n - 1) size = dj_relax(dist, h, w, size, u + 1, d);
    }
    return dist[nn - 1];
}

uint64_t r_bst(const void *a, void *b, intptr_t n) {
    const uint32_t *in = a;
    int64_t *key = b, *lf = key + n, *rt = key + 2 * n, *st = key + 3 * n;
    for (intptr_t i = 0; i < n; i++) {
        int64_t k = (int64_t)in[i];
        key[i] = k; lf[i] = -1; rt[i] = -1;
        if (i == 0) continue;
        intptr_t c = 0;
        for (;;) {
            if ((uint64_t)k < (uint64_t)key[c]) {
                if (lf[c] < 0) { lf[c] = i; break; }
                c = (intptr_t)lf[c];
            } else {
                if (rt[c] < 0) { rt[c] = i; break; }
                c = (intptr_t)rt[c];
            }
        }
    }
    uint64_t acc = 0;
    int64_t cur = 0;
    intptr_t sp = 0;
    for (;;) {
        if (cur >= 0) { st[sp++] = cur; cur = lf[cur]; continue; }
        if (sp == 0) break;
        int64_t node = st[--sp];
        acc = acc * 31 + (uint64_t)key[node];
        cur = rt[node];
    }
    uint64_t ds = 0;
    for (intptr_t j = 0; j < n; j++) {
        uint64_t q = (uint64_t)in[(intptr_t)((uintptr_t)(j * 7) % (uintptr_t)n)] ^ ((uint64_t)(int64_t)j & 1);
        int64_t c = 0;
        while (c >= 0) {
            uint64_t k = (uint64_t)key[c];
            ds++;
            if (k == q) break;
            c = q < k ? lf[c] : rt[c];
        }
    }
    return acc ^ (ds << 32);
}

static uint32_t uf_find(uint32_t *par, uint32_t x) {
    while (par[x] != x) {
        uint32_t gp = par[par[x]];
        par[x] = gp;
        x = gp;
    }
    return x;
}

uint64_t r_ufind(const void *a, void *b, intptr_t n) {
    const uint64_t *w = a;
    uint32_t *par = b, *sz = par + n, n32 = (uint32_t)n;
    for (intptr_t i = 0; i < n; i++) { par[i] = (uint32_t)i; sz[i] = 1; }
    uint64_t merges = 0;
    for (intptr_t e = 0; e < n; e++) {
        uint32_t rx = uf_find(par, (uint32_t)w[e] % n32), ry = uf_find(par, (uint32_t)(w[e] >> 32) % n32);
        if (rx == ry) continue;
        uint32_t big = sz[rx] < sz[ry] ? ry : rx, lit = sz[rx] < sz[ry] ? rx : ry;
        uint32_t s = sz[rx] + sz[ry];
        par[lit] = big;
        sz[big] = s;
        merges++;
    }
    uint64_t acc = 0, roots = 0;
    for (intptr_t k = 0; k < n; k++) {
        uint32_t r = uf_find(par, (uint32_t)k);
        roots += r == (uint32_t)k;
        acc = (acc * 0x100000001b3ull) ^ r;
    }
    return acc ^ (merges << 32) ^ roots;
}

/* ---------------------------------------------------------------- FP numerics */
#include <math.h>

/* 128-bit references for the native-i128 kernels (clang and GCC; the P0 hosts build with clang). */
typedef unsigned __int128 u128;

static uint64_t f64bits(double d) { uint64_t u; memcpy(&u, &d, 8); return u; }
static uint32_t f32bits(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }

uint64_t r_nbody(const void *a, void *b, intptr_t n) {
    (void)a;
    double *p = b;
    const double dt = 0.01, eps = 0.01;
    for (intptr_t s = 0; s < n; s++) {
        for (int i = 0; i < 32; i++)
            for (int j = i + 1; j < 32; j++) {
                double *bi = p + i * 7, *bj = p + j * 7;
                double dx = bi[0] - bj[0], dy = bi[1] - bj[1], dz = bi[2] - bj[2];
                double d2 = dx * dx + dy * dy + dz * dz + eps;
                double mag = dt / (d2 * sqrt(d2));
                double fmj = bj[6] * mag, fmi = bi[6] * mag;
                bi[3] -= dx * fmj; bi[4] -= dy * fmj; bi[5] -= dz * fmj;
                bj[3] += dx * fmi; bj[4] += dy * fmi; bj[5] += dz * fmi;
            }
        for (int k = 0; k < 32; k++)
            for (int c = 0; c < 3; c++) p[k * 7 + c] += dt * p[k * 7 + c + 3];
    }
    double acc = 0.0;
    for (int k = 0; k < 32; k++)
        for (int c = 0; c < 3; c++) acc += p[k * 7 + c];
    return f64bits(acc);
}

static double sp_a(intptr_t i, intptr_t j) {
    intptr_t ij = i + j;
    return 1.0 / (double)((intptr_t)((uintptr_t)(ij * (ij + 1)) >> 1) + i + 1);
}

static void sp_mul(const double *v, double *out, intptr_t n, int trans) {
    for (intptr_t i = 0; i < n; i++) {
        double s = 0.0;
        for (intptr_t j = 0; j < n; j++) s += (trans ? sp_a(j, i) : sp_a(i, j)) * v[j];
        out[i] = s;
    }
}

uint64_t r_spectral(const void *a, void *b, intptr_t n) {
    (void)a;
    double *u = b, *v = u + n, *tmp = u + 2 * n;
    for (intptr_t k = 0; k < n; k++) u[k] = 1.0;
    for (int r = 0; r < 10; r++) {
        sp_mul(u, tmp, n, 0); sp_mul(tmp, v, n, 1);
        sp_mul(v, tmp, n, 0); sp_mul(tmp, u, n, 1);
    }
    double vbv = 0.0, vv = 0.0;
    for (intptr_t d = 0; d < n; d++) { vbv += u[d] * v[d]; vv += v[d] * v[d]; }
    return f64bits(sqrt(vbv / vv));
}

uint64_t r_fft(const void *a, void *b, intptr_t n) {
    const double *tw = (const double *)a + 2 * n;
    double *x = b;
    intptr_t half = n >> 1, j = 0;
    for (intptr_t i = 1; i < n; i++) {
        intptr_t bit = half;
        while (j & bit) { j ^= bit; bit >>= 1; }
        j ^= bit;
        if (i < j) {
            double tr = x[2 * i], ti = x[2 * i + 1];
            x[2 * i] = x[2 * j]; x[2 * i + 1] = x[2 * j + 1];
            x[2 * j] = tr; x[2 * j + 1] = ti;
        }
    }
    for (intptr_t len = 2, stp = half; len <= n; len *= 2, stp >>= 1) {
        intptr_t hl = len >> 1;
        for (intptr_t bs = 0; bs < n; bs += len)
            for (intptr_t k = 0; k < hl; k++) {
                double wr = tw[2 * (k * stp)], wi = tw[2 * (k * stp) + 1];
                intptr_t ia = bs + k, ib = ia + hl;
                double ur = x[2 * ia], ui = x[2 * ia + 1], xr = x[2 * ib], xi = x[2 * ib + 1];
                double vr = xr * wr - xi * wi, vi = xr * wi + xi * wr;
                x[2 * ia] = ur + vr; x[2 * ia + 1] = ui + vi;
                x[2 * ib] = ur - vr; x[2 * ib + 1] = ui - vi;
            }
    }
    return f64bits(x[2]);
}

uint64_t r_gemm_f32(const void *a, void *b, intptr_t n) {
    const float *A = a, *B = (const float *)a + n * n;
    float *C = b;
    for (intptr_t ii = 0; ii < n; ii += 16)
        for (intptr_t kk = 0; kk < n; kk += 16)
            for (intptr_t jj = 0; jj < n; jj += 16)
                for (intptr_t i = ii; i < ii + 16; i++)
                    for (intptr_t k = kk; k < kk + 16; k++) {
                        float aik = A[i * n + k];
                        for (intptr_t j = jj; j < jj + 16; j++) C[i * n + j] = C[i * n + j] + aik * B[k * n + j];
                    }
    return f32bits(C[n * n - 1]);
}

uint64_t r_gemm_f64(const void *a, void *b, intptr_t n) {
    const double *A = a, *B = (const double *)a + n * n;
    double *C = b;
    for (intptr_t kk = 0; kk < n; kk += 16)
        for (intptr_t i = 0; i < n; i++)
            for (intptr_t j = 0; j < n; j++) {
                double s = C[i * n + j];
                for (intptr_t k = kk; k < kk + 16; k++) s = s + A[i * n + k] * B[k * n + j];
                C[i * n + j] = s;
            }
    return f64bits(C[n * n - 1]);
}

uint64_t r_conv2d(const void *a, void *b, intptr_t n) {
    const float *img = a, *w = (const float *)a + n * n;
    float *o = b;
    intptr_t on = n - 4;
    for (intptr_t y = 0; y < on; y++)
        for (intptr_t x = 0; x < on; x++) {
            float s = 0.0f;
            for (int r = 0; r < 5; r++)
                for (int c = 0; c < 5; c++) s = s + img[(y + r) * n + x + c] * w[r * 5 + c];
            o[y * on + x] = s;
        }
    return f32bits(o[0]);
}

/* ---------------------------------------------------------------- integer SIMD-shaped */
static uint8_t addsat_u8(uint8_t x, uint8_t y) { unsigned s = (unsigned)x + y; return s > 255 ? 255 : (uint8_t)s; }
static uint8_t subsat_u8(uint8_t x, uint8_t y) { return x > y ? (uint8_t)(x - y) : 0; }
static uint8_t addsat_s8(uint8_t x, uint8_t y) {
    int s = (int)(int8_t)x + (int)(int8_t)y;
    return (uint8_t)(int8_t)(s > 127 ? 127 : s < -128 ? -128 : s);
}

uint64_t r_satblend(const void *a, void *b, intptr_t n) {
    const uint8_t *x = a, *y = (const uint8_t *)a + n;
    uint8_t *o = b;
    uint64_t acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t v = addsat_u8(x[i], y[i]) ^ subsat_u8(x[i], y[i]) ^ addsat_s8(x[i], y[i]);
        o[i] = v;
        acc += v;
    }
    return acc;
}

uint64_t r_prefix16(const void *a, void *b, intptr_t n) {
    const uint16_t *x = a;
    uint16_t *o = b;
    uint16_t s = 0;
    int16_t mx = -32768;
    for (intptr_t i = 0; i < n; i++) {
        s = (uint16_t)(s + x[i]);
        o[i] = s;
        if ((int16_t)s > mx) mx = (int16_t)s;
    }
    return (uint64_t)s | (uint64_t)(uint16_t)mx << 16;
}

uint64_t r_hist4(const void *a, void *b, intptr_t n) {
    const uint8_t *x = a;
    uint32_t *h = b, *ho = h + 1024;
    for (intptr_t i = 0; i < n; i += 4) {
        h[x[i]]++; h[256 + x[i + 1]]++; h[512 + x[i + 2]]++; h[768 + x[i + 3]]++;
    }
    for (int k = 0; k < 256; k++) ho[k] = h[k] + h[256 + k] + h[512 + k] + h[768 + k];
    return (uint64_t)ho[0] | (uint64_t)ho[255] << 32;
}

uint64_t r_bytexl(const void *a, void *b, intptr_t n) {
    const uint8_t *x = a;
    uint8_t *o = b;
    uint64_t acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t c = x[i], l = c | 0x20, v = c;
        if (l >= 97 && l <= 122) v = l + 13 >= 123 ? l + 13 - 26 : l + 13;
        o[i] = (uint8_t)v;
        acc = acc * 131 + v;
    }
    return acc;
}

/* ---------------------------------------------------------------- multi-word arithmetic */
uint64_t r_bigmul32(const void *a, void *b, intptr_t n) {
    const uint32_t *A = a, *B = A + n;
    uint32_t *R = b;
    for (intptr_t i = 0; i < n; i++) {
        uint32_t carry = 0;
        for (intptr_t j = 0; j < n; j++) {
            uint64_t t = (uint64_t)A[i] * B[j] + R[i + j] + carry;
            R[i + j] = (uint32_t)t;
            carry = (uint32_t)(t >> 32);
        }
        R[i + n] = carry;
    }
    return (uint64_t)R[n - 1] | (uint64_t)R[2 * n - 1] << 32;
}

uint64_t r_bigfib(const void *a, void *b, intptr_t n) {
    (void)a;
    uint64_t *p = b, *q = (uint64_t *)b + 32;
    q[0] = 1;
    for (intptr_t s = 0; s < n; s++) {
        uint64_t cin = 0;
        for (int k = 0; k < 32; k++) {
            uint64_t s1 = p[k] + q[k], s2 = s1 + cin;
            cin = (uint64_t)((s1 < p[k]) | (s2 < s1));
            p[k] = s2;
        }
        uint64_t *t = p; p = q; q = t;
    }
    uint64_t acc = 0;
    for (int f = 0; f < 32; f++) acc = ROTL64(acc, 3) ^ q[f];
    return acc;
}

/* ---------------------------------------------------------------- sparse */
uint64_t r_spmv(const void *a, void *b, intptr_t n) {
    (void)n;
    const int64_t *hd = a;
    intptr_t rows = (intptr_t)hd[0];
    const int32_t *rp = (const int32_t *)((const uint8_t *)a + hd[1]);
    const uint32_t *col = (const uint32_t *)((const uint8_t *)a + hd[2]);
    const double *val = (const double *)((const uint8_t *)a + hd[3]), *x = (const double *)((const uint8_t *)a + hd[4]);
    double *y = b;
    for (intptr_t r = 0; r < rows; r++) {
        double s = 0.0;
        for (intptr_t k = rp[r]; k < rp[r + 1]; k++) s = s + val[k] * x[col[k]];
        y[r] = s;
    }
    return f64bits(y[rows - 1]);
}

uint64_t r_gather(const void *a, void *b, intptr_t n) {
    const uint32_t *w = a;
    uint32_t *o = b;
    for (intptr_t i = 0; i < n; i++) o[(w[i] >> 13) & 4095] += w[w[i] & 8191] ^ w[i];
    return (uint64_t)o[0] | (uint64_t)o[4095] << 32;
}

uint64_t r_sdot(const void *a, void *b, intptr_t n) {
    (void)n;
    const int64_t *hd = a;
    intptr_t l1 = (intptr_t)hd[0], l2 = (intptr_t)hd[1];
    const uint32_t *i1 = (const uint32_t *)((const uint8_t *)a + 16), *i2 = i1 + l1;
    const double *v1 = (const double *)(i2 + l2), *v2 = v1 + l1;
    double s = 0.0;
    intptr_t i = 0, j = 0;
    while (i < l1 && j < l2) {
        if (i1[i] == i2[j]) { s = s + v1[i] * v2[j]; i++; j++; }
        else if (i1[i] < i2[j]) i++;
        else j++;
    }
    memcpy(b, &s, 8);
    return f64bits(s);
}

/* ---------------------------------------------------------------- call-heavy */
static uint64_t c_sq(uint64_t x) { return x * x; }
static uint64_t c_mix(uint64_t x, int32_t y) { return ROTL64(x ^ (uint64_t)(int64_t)y, 7); }
static double c_fp(double x, uint64_t k) { return x * 0.5 + (double)(int64_t)k; }
static uint64_t c_sel(uint64_t x, uint64_t y, int c) { return c ? x : y; }
static uint64_t c_chain(uint64_t x, int32_t i) { return c_mix(c_sq(x), i) ^ x; }

uint64_t r_smallcalls(const void *a, void *b, intptr_t n) {
    (void)b;
    const uint64_t *x = a;
    uint64_t acc = 0;
    double facc = 1.0;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t r = c_chain(x[i] ^ acc, (int32_t)i);
        facc = c_fp(facc, r & 1023);
        acc = c_sel(r, acc + r, (r & 1) != 0);
    }
    return acc ^ f64bits(facc);
}

static uint64_t rt(uint32_t d, uint64_t s) {
    if (d == 0) return s & 0xff;
    uint64_t s1 = s * 0x9e3779b97f4a7c15ull;
    uint64_t l = rt(d - 1, s1 + 1), r = rt(d - 1, s1 ^ 0x5555);
    return l + ROTL64(r, 1);
}

uint64_t r_rectree(const void *a, void *b, intptr_t n) {
    (void)a; (void)b;
    return rt((uint32_t)n, 12345);
}

static uint64_t rd_expr(const uint8_t *t, intptr_t *pos);
static uint64_t rd_factor(const uint8_t *t, intptr_t *pos) {
    uint32_t c = t[(*pos)++];
    if (c == 40) { uint64_t v = rd_expr(t, pos); (*pos)++; return v; }
    return (uint64_t)(c - 48);
}
static uint64_t rd_term(const uint8_t *t, intptr_t *pos) {
    uint64_t v = rd_factor(t, pos);
    while (t[*pos] == 42) { (*pos)++; v = v * rd_factor(t, pos); }
    return v;
}
static uint64_t rd_expr(const uint8_t *t, intptr_t *pos) {
    uint64_t v = rd_term(t, pos);
    for (;;) {
        uint32_t c = t[*pos];
        if (c != 43 && c != 45) return v;
        (*pos)++;
        uint64_t w = rd_term(t, pos);
        v = c == 43 ? v + w : v - w;
    }
}

uint64_t r_rdescent(const void *a, void *b, intptr_t n) {
    (void)b;
    intptr_t pos = 0;
    uint64_t acc = 0;
    while (pos < n) {
        uint64_t v = rd_expr(a, &pos);
        pos++;
        acc = acc * 1000003 + v;
    }
    return acc;
}

/* ---------------------------------------------------------------- narrow types */
uint64_t r_dot16(const void *a, void *b, intptr_t n) {
    const int16_t *x = a, *y = x + n;
    int16_t *o = b;
    uint32_t acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        acc += (uint32_t)((int32_t)x[i] * (int32_t)y[i]);
        int32_t s = (int32_t)x[i] + y[i];
        o[i] = (int16_t)(s > 32767 ? 32767 : s < -32768 ? -32768 : s);
    }
    return acc;
}

static const int16_t Q15_TAPS[16] = { -1200, 2300, -3400, 5600, -7800, 9100, 12000, 16384,
                                      16384, 12000, 9100, -7800, 5600, -3400, 2300, -1200 };

uint64_t r_q15(const void *a, void *b, intptr_t n) {
    const int16_t *x = a;
    int16_t *o = b;
    uint64_t acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        int64_t s = 0;
        for (int k = 0; k < 16; k++) s += (int64_t)x[i + k] * Q15_TAPS[k];
        int64_t sh = s >> 15;
        if (sh < -32768) sh = -32768;
        if (sh > 32767) sh = 32767;
        o[i] = (int16_t)sh;
        acc = acc * 31 + (uint64_t)sh;
    }
    return acc;
}

uint64_t r_i8ops(const void *a, void *b, intptr_t n) {
    const int8_t *x = a, *y = (const int8_t *)a + n;
    int8_t *o = b;
    uint64_t acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        uint8_t m = (uint8_t)((uint8_t)x[i] * (uint8_t)y[i]);
        int32_t d = 3 * (int32_t)x[i] - (int32_t)y[i];
        if (d < -128) d = -128;
        if (d > 127) d = 127;
        uint8_t v = m ^ (uint8_t)(int8_t)d;
        int8_t q = (int8_t)(x[i] >> 2);
        int8_t r = (int8_t)(uint8_t)(v + (uint8_t)q);
        o[i] = r;
        acc += (uint64_t)(int64_t)r;
    }
    return acc;
}

typedef int16_t (*nwfn)(int8_t, uint16_t);
static int16_t nw_a(int8_t x, uint16_t y) { return (int16_t)(uint16_t)((uint16_t)(int16_t)x + y); }
static int16_t nw_b(int8_t x, uint16_t y) { return (int16_t)(uint16_t)((((uint32_t)(uint16_t)(int16_t)x * y) & 0xffff) ^ 0x5a5a); }
static nwfn const NWTAB[2] = { nw_a, nw_b };

uint64_t r_narrowabi(const void *a, void *b, intptr_t n) {
    const uint8_t *x = a, *yb = (const uint8_t *)a + n;
    int16_t *o = b;
    uint64_t acc = 0;
    for (intptr_t i = 0; i < n; i++) {
        uint16_t y;
        memcpy(&y, yb + 2 * i, 2);
        int16_t r = NWTAB[x[i] & 1]((int8_t)x[i], y);
        o[i] = r;
        acc = ROTL64(acc, 5) + (uint64_t)(int64_t)r;
    }
    return acc;
}

uint64_t r_mul128(const void *a, void *b, intptr_t n) {
    const uint64_t *x = a, *y = x + n;
    uint64_t *o = b;
    u128 acc = 0;
    uint64_t hx = 0;
    for (intptr_t i = 0; i < n; i++) {
        u128 p = (u128)x[i] * y[i];
        acc += p;
        hx ^= (uint64_t)(p >> 64);
    }
    o[0] = (uint64_t)acc;
    o[1] = (uint64_t)(acc >> 64);
    return o[0] ^ o[1] ^ hx;
}


uint64_t r_bigmul(const void *a, void *b, intptr_t n) {
    const uint64_t *A = a, *B = A + n;
    uint64_t *R = b;
    for (intptr_t i = 0; i < n; i++) {
        uint64_t carry = 0;
        for (intptr_t j = 0; j < n; j++) {
            u128 t = (u128)A[i] * B[j] + R[i + j] + carry;
            R[i + j] = (uint64_t)t;
            carry = (uint64_t)(t >> 64);
        }
        R[i + n] = carry;
    }
    return R[n - 1] ^ R[2 * n - 1];
}
