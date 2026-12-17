/* Oracle for tests/fixtures/avx2_vec.hir (x86-64-v3 / AVX2 256-bit HIR vectors).
 * IEEE lane-wise results, canonical positive quiet NaN for NaN-producing lanes (HIR §5.2),
 * wrapping i32 arithmetic, single-rounding fused multiply-add (fmaf). Build: cc -std=c11 -O0 -ffp-contract=off avx2_vec_driver.c obj -lm */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

void v8f_madd(const float *, const float *, float *);
void v4d_sub(const double *, const double *, double *);
void v8i_muladd(const int32_t *, const int32_t *, int32_t *);
void v8f_fma(const float *, const float *, float *);

static uint32_t c32(float f) { uint32_t b; if (isnan(f)) return 0x7fc00000u; memcpy(&b, &f, 4); return b; }
static uint64_t c64(double d) { uint64_t b; if (isnan(d)) return 0x7ff8000000000000ull; memcpy(&b, &d, 8); return b; }
static float f_of(uint32_t b) { float f; memcpy(&f, &b, 4); return f; }
static double d_of(uint64_t b) { double d; memcpy(&d, &b, 8); return d; }

int main(void) {
    const uint32_t s32[] = { 0x00000000u, 0x80000000u, 0x3f800000u, 0xc0490fdbu, 0x7f800000u, 0xff800000u, 0xffc01234u, 0x7f800001u, 0x3eaaaaabu, 0x00000001u };
    const uint64_t s64[] = { 0x0ull, 0x8000000000000000ull, 0x3ff0000000000000ull, 0x4010000000000000ull, 0x7ff0000000000000ull, 0xfff8000000001234ull, 0x7ff0000000000001ull, 0xbff0000000000000ull };
    int fails = 0, checks = 0;
    for (int r = 0; r < 64; r++) {
        float a[8], b[8], o[8];
        double da[4], db[4], dout[4];
        int32_t ia[8], ib[8], io[8];
        for (int l = 0; l < 8; l++) {
            a[l] = f_of(s32[(r + l) % 10]);
            b[l] = f_of(s32[(r * 3 + l * 7) % 10]);
            ia[l] = (int32_t)(0x9E3779B1u * (uint32_t)(r * 8 + l + 1));
            ib[l] = (int32_t)(0x7FEB352Du ^ (uint32_t)(r * 131 + l));
        }
        for (int l = 0; l < 4; l++) {
            da[l] = d_of(s64[(r + l) % 8]);
            db[l] = d_of(s64[(r * 5 + l * 3) % 8]);
        }
        v8f_madd(a, b, o);
        for (int l = 0; l < 8; l++) {
            uint32_t got; memcpy(&got, &o[l], 4);
            uint32_t want = c32((a[l] * b[l]) / b[l] + a[l]);
            checks++; if (got != want) { if (fails < 10) printf("v8f r=%d l=%d got=%08x want=%08x\n", r, l, got, want); fails++; }
        }
        v4d_sub(da, db, dout);
        for (int l = 0; l < 4; l++) {
            uint64_t got; memcpy(&got, &dout[l], 8);
            uint64_t want = c64(sqrt(da[l] - db[l]));
            checks++; if (got != want) { if (fails < 10) printf("v4d r=%d l=%d got=%016llx want=%016llx\n", r, l, (unsigned long long)got, (unsigned long long)want); fails++; }
        }
        v8f_fma(a, b, o);
        for (int l = 0; l < 8; l++) {
            uint32_t got; memcpy(&got, &o[l], 4);
            float f = fmaf(a[l], b[l], a[l]);
            if (isnan(f)) f = f_of(0x7fc00000u); /* canonical before it feeds the second fma */
            uint32_t want = c32(fmaf(f, f, b[l]));
            checks++; if (got != want) { if (fails < 10) printf("v8f_fma r=%d l=%d got=%08x want=%08x\n", r, l, got, want); fails++; }
        }
        v8i_muladd(ia, ib, io);
        for (int l = 0; l < 8; l++) {
            int32_t want = (int32_t)((uint32_t)ia[l] * (uint32_t)ib[l] + (uint32_t)ia[l]);
            checks++; if (io[l] != want) { if (fails < 10) printf("v8i r=%d l=%d got=%d want=%d\n", r, l, io[l], want); fails++; }
        }
    }
    printf("avx2_vec: %d checks, %d failures\n", checks, fails);
    return fails == 0 ? 0 : 1;
}
