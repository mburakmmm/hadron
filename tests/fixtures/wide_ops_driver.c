/* Oracle for tests/fixtures/wide_ops.hir (H04 x86-64 MIR backend: i128 GPR pairs, f16/bf16 bit
 * patterns, 256-bit vectors split into xmm halves on SSE2 and held in ymm on AVX2).
 *
 * Expected values are derived independently in portable C (no __int128, so MSVC builds it too):
 * - i128 is two little-endian u64 words; add/sub/neg carry by hand, signed order compares the
 *   high words as int64 and the low words unsigned (HIR.md §4, two's complement, wrapping);
 * - bf16 -> f32 is a 16-bit shift, f32 -> bf16 rounds to nearest even; NaN results are the
 *   canonical positive quiet NaN of the result format (HIR.md §5.2); fneg/fabs flip/clear bit 15;
 * - 256-bit lanes follow IEEE single/double arithmetic and wrapping integer lanes; reduce.fadd
 *   folds lanes in order 0..n-1, reduce.fmax uses inputs without NaN or zero.
 * Build: cc -std=c11 -O0 -ffp-contract=off wide_ops_driver.c obj -lm. Exit 0 = all checks passed. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int32_t i128_ops(const uint64_t *pa, const uint64_t *pb, uint64_t *po, int32_t c);
void i128_loop(const uint64_t *pa, int32_t n, uint64_t *po);
uint16_t bf16_ops(uint16_t bits, float x, void *po);
uint16_t f16_sign(uint16_t bits, uint16_t *po);
float v8f_ops(const float *p, const float *q, float *o);
int32_t v8i_ops(const int32_t *p, const int32_t *q, int32_t *o, int32_t idx, int32_t val);
double v4d_loop(const double *p, int32_t n, double *o);
void vmisc(const void *p, const void *q, void *o);
void vsat256(const void *, const void *, void *);
void v8_shifts(const void *p, void *o);

static int fails = 0, checks = 0;
static void check64(const char *what, int r, int k, uint64_t got, uint64_t want) {
    checks++;
    if (got != want) {
        if (fails < 20) printf("%s r=%d k=%d got=%016llx want=%016llx\n", what, r, k, (unsigned long long)got, (unsigned long long)want);
        fails++;
    }
}

typedef struct { uint64_t lo, hi; } u128;
static u128 add128(u128 a, u128 b) { u128 r; r.lo = a.lo + b.lo; r.hi = a.hi + b.hi + (r.lo < a.lo); return r; }
static u128 sub128(u128 a, u128 b) { u128 r; r.lo = a.lo - b.lo; r.hi = a.hi - b.hi - (a.lo < b.lo); return r; }
static u128 neg128(u128 a) { u128 z = { 0, 0 }; return sub128(z, a); }
static int ult128(u128 a, u128 b) { return a.hi != b.hi ? a.hi < b.hi : a.lo < b.lo; }
static int slt128(u128 a, u128 b) { return a.hi != b.hi ? (int64_t)a.hi < (int64_t)b.hi : a.lo < b.lo; }
static int eq128(u128 a, u128 b) { return a.hi == b.hi && a.lo == b.lo; }

static uint32_t bits32(float f) { uint32_t b; memcpy(&b, &f, 4); return b; }
static uint64_t bits64(double d) { uint64_t b; memcpy(&b, &d, 8); return b; }
static float f_of(uint32_t b) { float f; memcpy(&f, &b, 4); return f; }
static double d_of(uint64_t b) { double d; memcpy(&d, &b, 8); return d; }
static uint32_t c32(float f) { return isnan(f) ? 0x7fc00000u : bits32(f); }
static uint64_t c64(double d) { return isnan(d) ? 0x7ff8000000000000ull : bits64(d); }

static void test_i128(void) {
    const uint64_t w[] = { 0, 1, 0xffffffffffffffffull, 0x8000000000000000ull, 0x7fffffffffffffffull, 0x123456789abcdef0ull };
    const int32_t cs[] = { 0, -5, 7 };
    int r = 0;
    for (int i = 0; i < 36; i++) {
        for (int j = 0; j < 36; j += 5) {
            u128 a = { w[i % 6], w[i / 6] }, b = { w[j % 6], w[j / 6] };
            int32_t c = cs[(i + j) % 3];
            uint64_t pa[2] = { a.lo, a.hi }, pb[2] = { b.lo, b.hi }, po[22];
            memset(po, 0xa5, sizeof po);
            int32_t got = i128_ops(pa, pb, po, c);
            u128 one = { 1, 0 };
            u128 s1 = add128(add128(a, b), one), d = sub128(a, b), n = neg128(a);
            u128 x = { s1.lo ^ d.lo, s1.hi ^ d.hi }, an = { a.lo & b.lo, a.hi & b.hi };
            u128 o = { a.lo | n.lo, a.hi | n.hi }, nt = { ~b.lo, ~b.hi };
            u128 z = { (uint64_t)(uint32_t)c, 0 }, sx = { (uint64_t)(int64_t)c, c < 0 ? ~0ull : 0 };
            u128 sel = c != 0 ? a : b;
            const u128 want128[] = { s1, d, n, x, an, o, nt };
            for (int k = 0; k < 7; k++) {
                check64("i128 lo", r, k, po[2 * k], want128[k].lo);
                check64("i128 hi", r, k, po[2 * k + 1], want128[k].hi);
            }
            check64("i128 trunc", r, 0, po[14], a.lo);
            check64("i128 zext lo", r, 0, po[16], z.lo);
            check64("i128 zext hi", r, 0, po[17], z.hi);
            check64("i128 sext lo", r, 0, po[18], sx.lo);
            check64("i128 sext hi", r, 0, po[19], sx.hi);
            check64("i128 select lo", r, 0, po[20], sel.lo);
            check64("i128 select hi", r, 0, po[21], sel.hi);
            int e = eq128(a, b), sl = slt128(a, b), ul = ult128(a, b);
            int sg = slt128(b, a), ug = ult128(b, a);
            int32_t want = e | (!e << 1) | (sl << 2) | ((sl || e) << 3) | (sg << 4) | ((sg || e) << 5) |
                (ul << 6) | ((ul || e) << 7) | (ug << 8) | ((ug || e) << 9);
            check64("i128 cmp", r, 0, (uint32_t)got, (uint32_t)want);
            r++;
        }
    }
    for (int n = 0; n < 130; n += 9) {
        uint64_t pa[2] = { 0x8000000000000001ull, 0x3ull }, po[2];
        i128_loop(pa, n, po);
        u128 acc = { pa[0], pa[1] };
        for (int k = 0; k < n; k++) acc = add128(acc, acc);
        check64("i128 loop lo", n, 0, po[0], acc.lo);
        check64("i128 loop hi", n, 0, po[1], acc.hi);
    }
}

static uint32_t bf16_to_f32(uint16_t b) { return (b & 0x7fff) > 0x7f80 ? 0x7fc00000u : (uint32_t)b << 16; }
static uint16_t f32_to_bf16(uint32_t u) {
    if ((u & 0x7fffffffu) > 0x7f800000u) return 0x7fc0;
    return (uint16_t)((u + 0x7fffu + ((u >> 16) & 1u)) >> 16);
}

static void test_half(void) {
    const uint16_t hb[] = { 0x0000, 0x8000, 0x3f80, 0xbfc0, 0x7f80, 0xff80, 0x7fc1, 0xffff, 0x0001, 0x7f7f, 0x7f81 };
    const uint32_t xs[] = { 0x3f800000u, 0x3f808000u, 0x3f818000u, 0x3f80c000u, 0x7f7fffffu, 0x7fa00000u, 0x80000000u, 0x00008000u, 0xff7fffffu, 0xffc01234u, 0x00017fffu };
    for (int i = 0; i < 11; i++) {
        for (int j = 0; j < 11; j++) {
            unsigned char po[24];
            memset(po, 0xa5, sizeof po);
            uint16_t got = bf16_ops(hb[i], f_of(xs[j]), po);
            uint32_t f; uint64_t d; uint16_t ng, ab, k;
            memcpy(&f, po, 4); memcpy(&d, po + 8, 8); memcpy(&ng, po + 16, 2); memcpy(&ab, po + 18, 2); memcpy(&k, po + 20, 2);
            uint32_t wf = bf16_to_f32(hb[i]);
            check64("bf16 fpext.f32", i, j, f, wf);
            check64("bf16 fpext.f64", i, j, d, c64((double)f_of(wf)));
            check64("bf16 fneg", i, j, ng, hb[i] ^ 0x8000u);
            check64("bf16 fabs", i, j, ab, hb[i] & 0x7fffu);
            check64("bf16 const", i, j, k, 0x3fc0u);
            check64("bf16 fptrunc", i, j, got, f32_to_bf16(xs[j]));
        }
        uint16_t po2[2] = { 0xa5a5, 0xa5a5 };
        uint16_t got = f16_sign(hb[i], po2);
        check64("f16 fneg", i, 0, got, hb[i] ^ 0x8000u);
        check64("f16 fabs", i, 0, po2[0], hb[i] & 0x7fffu);
        check64("f16 const", i, 0, po2[1], 0xc100u);
    }
}

/* Not inlined: GCC 15.2 -O2 vectorizes `a < b ? 0 : a - b` in a loop with a wrong (sign) extension. */
__attribute__((noinline)) static uint32_t usub_sat32(uint32_t a, uint32_t b) { return a < b ? 0 : a - b; }

static void test_vectors(void) {
    const uint32_t s32[] = { 0x3f800000u, 0xc0490fdbu, 0x7f800000u, 0xff800000u, 0x3eaaaaabu, 0x00000001u, 0x40400000u, 0xbf000000u, 0x41200000u, 0x3dcccccdu };
    for (int r = 0; r < 40; r++) {
        float x[8], y[8], o[8];
        for (int l = 0; l < 8; l++) {
            x[l] = f_of(s32[(r + l) % 10]);
            y[l] = f_of(s32[(r * 3 + l * 7) % 10]);
        }
        /* reduce.fmax and the returned lane need NaN-free, zero-free inputs: use finite x. */
        for (int l = 0; l < 8; l++) if (isinf(x[l])) x[l] = (float)(l + 1) * 0.75f;
        y[5] = 2.0f;
        float got = v8f_ops(x, y, o);
        for (int l = 0; l < 8; l++) {
            float a = x[l] + y[l];
            float s = a - y[l];
            float m = s * x[l];
            float d = m / y[l];
            float sq = sqrtf(d);
            uint32_t want = isnan(sq) ? 0x7fc00000u : (bits32(sq) & 0x7fffffffu);
            check64("v8f lane", r, l, bits32(o[l]), want);
        }
        float h = x[0];
        for (int l = 1; l < 8; l++) if (x[l] > h) h = x[l];
        check64("v8f ret", r, 0, c32(got), c32((x[5] + y[5]) + h));
    }
    for (int r = 0; r < 64; r++) {
        int32_t x[8], y[8], o[16];
        for (int l = 0; l < 8; l++) {
            x[l] = (int32_t)(0x9E3779B1u * (uint32_t)(r * 8 + l + 1));
            y[l] = (int32_t)(0x7FEB352Du ^ (uint32_t)(r * 131 + l));
        }
        int32_t idx = r % 8, val = (int32_t)(0xdeadbeefu + (uint32_t)r);
        int32_t got = v8i_ops(x, y, o, idx, val);
        uint32_t nt[8], cat[16], sh[8], t[8];
        for (int l = 0; l < 8; l++) {
            uint32_t ux = (uint32_t)x[l], uy = (uint32_t)y[l];
            uint32_t a = ux + uy, m = ux * uy, an = m & a, orr = an | uy, xr = orr ^ ux, sb = xr - uy;
            nt[l] = ~(0u - sb);
        }
        nt[idx] = (uint32_t)val;
        nt[6] = 77;
        for (int l = 0; l < 8; l++) { cat[l] = nt[l]; cat[8 + l] = (uint32_t)x[l]; }
        const int mask[8] = { 15, 0, 9, 3, 12, 7, 2, 10 };
        uint32_t rs = 0;
        int32_t rx = x[0];
        for (int l = 0; l < 8; l++) {
            sh[l] = cat[mask[l]];
            t[l] = sh[l] + (uint32_t)val;
            rs += t[l];
            if (x[l] > rx) rx = x[l];
            check64("v8i shuffle", r, l, (uint32_t)o[l], sh[l]);
            check64("v8i splat-add", r, l, (uint32_t)o[8 + l], t[l]);
        }
        check64("v8i ret", r, 0, (uint32_t)got, t[idx] + rs + (uint32_t)rx);
    }
    for (int n = 0; n < 9; n++) {
        double p[4] = { 1.5, -0.25, 3e300, 1e-310 }, o[4];
        double got = v4d_loop(p, n, o);
        double acc[4];
        memcpy(acc, p, sizeof acc);
        for (int i = 0; i < n; i++) if (i & 1) for (int l = 0; l < 4; l++) acc[l] = acc[l] + acc[l];
        double s = acc[0];
        for (int l = 1; l < 4; l++) s = s + acc[l];
        for (int l = 0; l < 4; l++) check64("v4d loop", n, l, bits64(o[l]), c64(acc[l]));
        check64("v4d reduce", n, 0, c64(got), c64(s));
    }
    for (int r = 0; r < 16; r++) {
        unsigned char p[32], q[32], o[128];
        for (int b = 0; b < 32; b++) {
            p[b] = (unsigned char)(0x9b * (r * 32 + b) + 0x31);
            q[b] = (unsigned char)(0x5d * (r * 7 + b) ^ 0xc3);
        }
        memset(o, 0xa5, sizeof o);
        vmisc(p, q, o);
        for (int l = 0; l < 16; l++) {
            uint16_t a, b, g; memcpy(&a, p + 2 * l, 2); memcpy(&b, q + 2 * l, 2); memcpy(&g, o + 2 * l, 2);
            check64("v16i16 add", r, l, g, (uint16_t)(a + b));
        }
        for (int l = 0; l < 4; l++) {
            uint64_t a, b, g, g2; memcpy(&a, p + 8 * l, 8); memcpy(&b, q + 8 * l, 8); memcpy(&g, o + 32 + 8 * l, 8); memcpy(&g2, o + 96 + 8 * l, 8);
            check64("v4i64 sub", r, l, g, a - b);
            check64("v4i64 bitcast-add", r, l, g2, a + b);
        }
        for (int l = 0; l < 32; l++) check64("v32i8 xor", r, l, o[64 + l], (unsigned char)(p[l] ^ q[l]));
        memset(o, 0xa5, sizeof o);
        vsat256(p, q, o);
        for (int l = 0; l < 8; l++) {
            uint32_t a, b, g, g2; memcpy(&a, p + 4 * l, 4); memcpy(&b, q + 4 * l, 4); memcpy(&g, o + 4 * l, 4); memcpy(&g2, o + 32 + 4 * l, 4);
            int64_t w = (int64_t)(int32_t)a + (int32_t)b;
            check64("v8i32 add.sat.s", r, l, g, (uint32_t)(w > INT32_MAX ? INT32_MAX : w < INT32_MIN ? INT32_MIN : w));
            check64("v8i32 sub.sat.u", r, l, g2, usub_sat32(a, b));
        }
    }
}

/* M05P/P4.4: 256-bit shifts by splat constants (HIR: lane-wise, amount below the lane width). */
static void test_shifts(void) {
    uint64_t st = 0x2545F4914F6CDD1Dull;
    for (int r = 0; r < 64; r++) {
        uint32_t p[8];
        uint32_t o[40];
        for (int l = 0; l < 8; l++) { st ^= st << 13; st ^= st >> 7; st ^= st << 17; p[l] = (uint32_t)st; }
        if (r == 0) for (int l = 0; l < 8; l++) p[l] = 0x80000000u | (uint32_t)l;
        v8_shifts(p, o);
        for (int l = 0; l < 8; l++) {
            check64("v8i32 lshr 3", r, l, o[l], p[l] >> 3);
            check64("v8i32 shl 31", r, l, o[8 + l], (uint32_t)(p[l] << 31));
            uint32_t sar = (p[l] >> 29) | ((p[l] >> 31) ? 0xfffffff8u : 0u);
            check64("v8i32 ashr 29", r, l, o[16 + l], sar);
        }
        uint16_t h[16];
        memcpy(h, p, sizeof h);
        uint16_t oh[16];
        memcpy(oh, &o[24], sizeof oh);
        for (int l = 0; l < 16; l++) check64("v16i16 lshr 9", r, l, oh[l], (uint16_t)(h[l] >> 9));
        uint64_t q[4], oq[4];
        memcpy(q, p, sizeof q);
        memcpy(oq, &o[32], sizeof oq);
        for (int l = 0; l < 4; l++) check64("v4i64 shl 63", r, l, oq[l], q[l] << 63);
    }
}

int main(void) {
    test_shifts();
    test_i128();
    test_half();
    test_vectors();
    printf("wide_ops: %d checks, %d failures\n", checks, fails);
    return fails == 0 ? 0 : 1;
}
