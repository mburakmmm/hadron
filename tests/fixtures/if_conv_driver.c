/* Oracle for tests/fixtures/if_conv.hir (M05P/P4.4 if-conversion). Generated; do not edit by hand.
 *
 * Expected values follow HIR semantics (HIR.md §4, §5.2) and are computed here independently of
 * Hadron: wrapping integer arithmetic, IEEE single/double arithmetic without contraction, ordered
 * and unordered compares; NaN results of FP arithmetic are the canonical quiet NaN while selected
 * values keep their bits; results compared bit-exactly (positive, negative and payload NaN inputs
 * included). Every kernel runs
 * for every length 0..70 at offsets 0..3; elements outside [0, n) must stay untouched. Exit 0 =
 * pass. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static long checks, fails;
static uint64_t rs = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs; }
static uint16_t seq16(uint16_t x) { uint16_t t = (x & 1) ? (uint16_t)(x + 7) : x; return t > 50 ? (uint16_t)(t - 50) : t; }
static uint64_t bits_f32(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static float f32_of(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
static double f64_of(uint64_t u) { double f; memcpy(&f, &u, 8); return f; }
/* HIR canonical NaN of an arithmetic result. */
static float cf(float v) { return v != v ? f32_of(0x7fc00000u) : v; }
static double cd(double v) { return v != v ? f64_of(0x7ff8000000000000ull) : v; }
static uint64_t bits_f64(double f) { uint64_t u; memcpy(&u, &f, 8); return u; }
static uint8_t gen_i8(void) { uint64_t r = rnd(); if (r % 7 == 0) return (uint8_t)(r % 2000) - (uint8_t)1000; if (r % 11 == 0) return (uint8_t)(1ull << (8 - 1)); if (r % 13 == 0) return (uint8_t)7; return (uint8_t)r; }
static uint64_t b_i8(uint8_t v) { return (uint64_t)(v); }
static uint16_t gen_i16(void) { uint64_t r = rnd(); if (r % 7 == 0) return (uint16_t)(r % 2000) - (uint16_t)1000; if (r % 11 == 0) return (uint16_t)(1ull << (16 - 1)); if (r % 13 == 0) return (uint16_t)7; return (uint16_t)r; }
static uint64_t b_i16(uint16_t v) { return (uint64_t)(v); }
static uint32_t gen_i32(void) { uint64_t r = rnd(); if (r % 7 == 0) return (uint32_t)(r % 2000) - (uint32_t)1000; if (r % 11 == 0) return (uint32_t)(1ull << (32 - 1)); if (r % 13 == 0) return (uint32_t)7; return (uint32_t)r; }
static uint64_t b_i32(uint32_t v) { return (uint64_t)(v); }
static uint64_t gen_i64(void) { uint64_t r = rnd(); if (r % 7 == 0) return (uint64_t)(r % 2000) - (uint64_t)1000; if (r % 11 == 0) return (uint64_t)(1ull << (64 - 1)); if (r % 13 == 0) return (uint64_t)7; return (uint64_t)r; }
static uint64_t b_i64(uint64_t v) { return (uint64_t)(v); }
static float gen_f32(void) { uint64_t r = rnd(); float v = (float)((double)(r & 4095) * 0.0009765625 - 2.0); if (r % 13 == 5) v = f32_of(0x7fc00000u); if (r % 13 == 7) v = f32_of(0xffc00000u); if (r % 29 == 9) v = f32_of(0x7fa00123u); if (r % 17 == 3) v = (float)-0.0; if (r % 19 == 4) v = (float)0.5; if (r % 23 == 6) v = (float)1.0; return v; }
static uint64_t b_f32(float v) { return bits_f32(v); }
static double gen_f64(void) { uint64_t r = rnd(); double v = (double)((double)(r & 4095) * 0.0009765625 - 2.0); if (r % 13 == 5) v = f64_of(0x7ff8000000000000ull); if (r % 13 == 7) v = f64_of(0xfff8000000000000ull); if (r % 29 == 9) v = f64_of(0x7ff4000000000123ull); if (r % 17 == 3) v = (double)-0.0; if (r % 19 == 4) v = (double)0.5; if (r % 23 == 6) v = (double)1.0; return v; }
static uint64_t b_f64(double v) { return bits_f64(v); }
void clamp_i8(const void *, void *, intptr_t);
static uint8_t w_clamp_i8(uint8_t x) { return ((int8_t)x > 100 ? (uint8_t)100 : x); }
void clamp_i16(const void *, void *, intptr_t);
static uint16_t w_clamp_i16(uint16_t x) { return ((int16_t)x > 100 ? (uint16_t)100 : x); }
void clamp_i32(const void *, void *, intptr_t);
static uint32_t w_clamp_i32(uint32_t x) { return ((int32_t)x > 100 ? (uint32_t)100 : x); }
void clamp_i64(const void *, void *, intptr_t);
static uint64_t w_clamp_i64(uint64_t x) { return ((int64_t)x > 100 ? (uint64_t)100 : x); }
void uclamp_i32(const void *, void *, intptr_t);
static uint32_t w_uclamp_i32(uint32_t x) { return (x > 1000u ? 1000u : x); }
void diamond_i32(const void *, void *, intptr_t);
static uint32_t w_diamond_i32(uint32_t x) { return ((int32_t)x < 0 ? (uint32_t)(0u - x) : (uint32_t)(x * 3u)); }
void nested_i32(const void *, void *, intptr_t);
static uint32_t w_nested_i32(uint32_t x) { return ((int32_t)x < 0 ? 0u - x : ((int32_t)x > 1000 ? 1000u : x + 1u)); }
void seq_i16(const void *, void *, intptr_t);
static uint16_t w_seq_i16(uint16_t x) { return seq16(x); }
void eq_i64(const void *, void *, intptr_t);
static uint64_t w_eq_i64(uint64_t x) { return (x == 7 ? 1ull : x); }
void ule_i8(const void *, void *, intptr_t);
static uint8_t w_ule_i8(uint8_t x) { return (uint8_t)(x <= 31 ? x + 64 : x ^ 255); }
void reload_i32(const void *, void *, intptr_t);
static uint32_t w_reload_i32(uint32_t x) { return ((int32_t)x > 0 ? x + x : 0u); }
void shared3_i32(const void *, void *, intptr_t);
static uint32_t w_shared3_i32(uint32_t x) { return ((int32_t)x < 0 ? 0u - x : ((int32_t)x > 1000 ? 1000u : x + 1u)); }
void shared4_i32(const void *, void *, intptr_t);
static uint32_t w_shared4_i32(uint32_t x) { return ((int32_t)x < 0 ? 0u - x : ((int32_t)x > 1000 ? 1000u : x + 1u)); }
void shared5_i32(const void *, void *, intptr_t);
static uint32_t w_shared5_i32(uint32_t x) { return ((int32_t)x < 0 ? 0u - x : ((int32_t)x > 1000 ? 1000u : x + 1u)); }
void argarm_i32(const void *, void *, intptr_t);
static uint32_t w_argarm_i32(uint32_t x) { return ((int32_t)x > 0 ? x + 5u : x); }
void reload2_i32(const void *, void *, intptr_t);
static uint32_t w_reload2_i32(uint32_t x) { return ((int32_t)x > 0 ? x + x : 0u); }
void lateguard_i32(const void *, void *, intptr_t);
static uint32_t w_lateguard_i32(uint32_t x) { return ((int32_t)x > 0 ? x + 0x5a5a5a5au : 0u); }
void fsel_f32(const void *, void *, intptr_t);
static float w_fsel_f32(float x) { return (x > 0.5f ? cf(x * 2.0f) : cf(x - 1.0f)); }
void fsel_f64(const void *, void *, intptr_t);
static double w_fsel_f64(double x) { return (x <= 0.25 ? cd(x + 3.0) : cd(x * 0.5)); }
void fnan_f32(const void *, void *, intptr_t);
static float w_fnan_f32(float x) { return (x != x ? 0.0f : x); }
void fune_f64(const void *, void *, intptr_t);
static double w_fune_f64(double x) { return (!(x == 1.0) ? cd(0.0 - x) : x); }
void fone_f32(const void *, void *, intptr_t);
static float w_fone_f32(float x) { return ((x < 0.0f || x > 0.0f) ? cf(x * x) : x); }
void fueq_f64(const void *, void *, intptr_t);
static double w_fueq_f64(double x) { return ((x != x || x == 2.0) ? -1.0 : x); }
uint32_t csum_i32(const void *, const void *, intptr_t, uint32_t);
static uint32_t w_csum_i32(const uint32_t *a, const uint32_t *q, intptr_t n, uint32_t s) { for (intptr_t i = 0; i < n; i++) { uint32_t x = a[i]; if ((int32_t)x > 0) s += x; } return s; }
uint64_t ccount_i64(const void *, const void *, intptr_t, uint64_t);
static uint64_t w_ccount_i64(const uint64_t *a, const uint64_t *q, intptr_t n, uint64_t s) { for (intptr_t i = 0; i < n; i++) { uint64_t x = a[i]; if (x & 1) s += 1; } return s; }
uint16_t cxor_i16(const void *, const void *, intptr_t, uint16_t);
static uint16_t w_cxor_i16(const uint16_t *a, const uint16_t *q, intptr_t n, uint16_t s) { for (intptr_t i = 0; i < n; i++) { uint16_t x = a[i]; if (!(x < 30000)) s ^= x; } return s; }
uint8_t cor_i8(const void *, const void *, intptr_t, uint8_t);
static uint8_t w_cor_i8(const uint8_t *a, const uint8_t *q, intptr_t n, uint8_t s) { for (intptr_t i = 0; i < n; i++) { uint8_t x = a[i]; if ((int8_t)x >= 0) s |= x; } return s; }
uint32_t cmul_i32(const void *, const void *, intptr_t, uint32_t);
static uint32_t w_cmul_i32(const uint32_t *a, const uint32_t *q, intptr_t n, uint32_t s) { for (intptr_t i = 0; i < n; i++) { uint32_t x = a[i]; if ((x & 3) == 0) s *= x; } return s; }
uint64_t cand_i64(const void *, const void *, intptr_t, uint64_t);
static uint64_t w_cand_i64(const uint64_t *a, const uint64_t *q, intptr_t n, uint64_t s) { for (intptr_t i = 0; i < n; i++) { uint64_t x = a[i]; if ((int64_t)x <= 0) s &= x; } return s; }
uint32_t latemask_i32(const void *, const void *, intptr_t, uint32_t);
static uint32_t w_latemask_i32(const uint32_t *a, const uint32_t *q, intptr_t n, uint32_t s) { for (intptr_t i = 0; i < n; i++) { uint32_t x = a[i]; if ((int32_t)x > 0) s += x; } return s; }
uint64_t mixed_i64(const void *, const void *, intptr_t, uint64_t);
static uint64_t w_mixed_i64(const uint64_t *a, const uint64_t *q, intptr_t n, uint64_t s) { for (intptr_t i = 0; i < n; i++) { uint64_t x = a[i]; if ((int64_t)x < 0) s += x; else s ^= x; } return s; }
uint32_t cdiv_i32(const void *, const void *, intptr_t, uint32_t);
static uint32_t w_cdiv_i32(const uint32_t *a, const uint32_t *q, intptr_t n, uint32_t s) { for (intptr_t i = 0; i < n; i++) { uint32_t x = a[i]; if (x != 0) s += 1000000u / x; } return s; }
uint32_t cload_i32(const void *, const void *, intptr_t, uint32_t);
static uint32_t w_cload_i32(const uint32_t *a, const uint32_t *q, intptr_t n, uint32_t s) { for (intptr_t i = 0; i < n; i++) { uint32_t x = a[i]; if ((int32_t)x > 0) s += q[i]; } return s; }

int main(void) {
    {
        static uint8_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i8(); memset(&out[i], 0x5a, sizeof out[i]); }
                clamp_i8(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint8_t e; if (i >= off && i < off + n) e = w_clamp_i8(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i8(out[i]) != b_i8(e)) { if (fails < 20) printf("clamp_i8 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i8(out[i]), (unsigned long long)b_i8(e)); fails++; }
                }
            }
    }
    {
        static uint16_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i16(); memset(&out[i], 0x5a, sizeof out[i]); }
                clamp_i16(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint16_t e; if (i >= off && i < off + n) e = w_clamp_i16(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i16(out[i]) != b_i16(e)) { if (fails < 20) printf("clamp_i16 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i16(out[i]), (unsigned long long)b_i16(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                clamp_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_clamp_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("clamp_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint64_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i64(); memset(&out[i], 0x5a, sizeof out[i]); }
                clamp_i64(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint64_t e; if (i >= off && i < off + n) e = w_clamp_i64(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i64(out[i]) != b_i64(e)) { if (fails < 20) printf("clamp_i64 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i64(out[i]), (unsigned long long)b_i64(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                uclamp_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_uclamp_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("uclamp_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                diamond_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_diamond_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("diamond_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                nested_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_nested_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("nested_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint16_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i16(); memset(&out[i], 0x5a, sizeof out[i]); }
                seq_i16(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint16_t e; if (i >= off && i < off + n) e = w_seq_i16(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i16(out[i]) != b_i16(e)) { if (fails < 20) printf("seq_i16 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i16(out[i]), (unsigned long long)b_i16(e)); fails++; }
                }
            }
    }
    {
        static uint64_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i64(); memset(&out[i], 0x5a, sizeof out[i]); }
                eq_i64(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint64_t e; if (i >= off && i < off + n) e = w_eq_i64(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i64(out[i]) != b_i64(e)) { if (fails < 20) printf("eq_i64 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i64(out[i]), (unsigned long long)b_i64(e)); fails++; }
                }
            }
    }
    {
        static uint8_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i8(); memset(&out[i], 0x5a, sizeof out[i]); }
                ule_i8(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint8_t e; if (i >= off && i < off + n) e = w_ule_i8(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i8(out[i]) != b_i8(e)) { if (fails < 20) printf("ule_i8 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i8(out[i]), (unsigned long long)b_i8(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                reload_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_reload_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("reload_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                shared3_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_shared3_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("shared3_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                shared4_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_shared4_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("shared4_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                shared5_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_shared5_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("shared5_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                argarm_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_argarm_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("argarm_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                reload2_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_reload2_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("reload2_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); memset(&out[i], 0x5a, sizeof out[i]); }
                lateguard_i32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e; if (i >= off && i < off + n) e = w_lateguard_i32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_i32(out[i]) != b_i32(e)) { if (fails < 20) printf("lateguard_i32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_i32(out[i]), (unsigned long long)b_i32(e)); fails++; }
                }
            }
    }
    {
        static float in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_f32(); memset(&out[i], 0x5a, sizeof out[i]); }
                fsel_f32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    float e; if (i >= off && i < off + n) e = w_fsel_f32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_f32(out[i]) != b_f32(e)) { if (fails < 20) printf("fsel_f32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_f32(out[i]), (unsigned long long)b_f32(e)); fails++; }
                }
            }
    }
    {
        static double in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_f64(); memset(&out[i], 0x5a, sizeof out[i]); }
                fsel_f64(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    double e; if (i >= off && i < off + n) e = w_fsel_f64(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_f64(out[i]) != b_f64(e)) { if (fails < 20) printf("fsel_f64 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_f64(out[i]), (unsigned long long)b_f64(e)); fails++; }
                }
            }
    }
    {
        static float in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_f32(); memset(&out[i], 0x5a, sizeof out[i]); }
                fnan_f32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    float e; if (i >= off && i < off + n) e = w_fnan_f32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_f32(out[i]) != b_f32(e)) { if (fails < 20) printf("fnan_f32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_f32(out[i]), (unsigned long long)b_f32(e)); fails++; }
                }
            }
    }
    {
        static double in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_f64(); memset(&out[i], 0x5a, sizeof out[i]); }
                fune_f64(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    double e; if (i >= off && i < off + n) e = w_fune_f64(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_f64(out[i]) != b_f64(e)) { if (fails < 20) printf("fune_f64 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_f64(out[i]), (unsigned long long)b_f64(e)); fails++; }
                }
            }
    }
    {
        static float in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_f32(); memset(&out[i], 0x5a, sizeof out[i]); }
                fone_f32(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    float e; if (i >= off && i < off + n) e = w_fone_f32(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_f32(out[i]) != b_f32(e)) { if (fails < 20) printf("fone_f32 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_f32(out[i]), (unsigned long long)b_f32(e)); fails++; }
                }
            }
    }
    {
        static double in[80], out[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_f64(); memset(&out[i], 0x5a, sizeof out[i]); }
                fueq_f64(in + off, out + off, n);
                for (int i = 0; i < 80; i++) {
                    double e; if (i >= off && i < off + n) e = w_fueq_f64(in[i]); else memset(&e, 0x5a, sizeof e);
                    checks++;
                    if (b_f64(out[i]) != b_f64(e)) { if (fails < 20) printf("fueq_f64 off=%d n=%ld i=%d got=%llx want=%llx\n", off, (long)n, i, (unsigned long long)b_f64(out[i]), (unsigned long long)b_f64(e)); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); q[i] = gen_i32(); }
                for (int k = 0; k < 3; k++) { uint32_t init = k == 0 ? (uint32_t)5 : k == 1 ? (uint32_t)~0ull : (uint32_t)0;
                    uint32_t got = csum_i32(in + off, q + off, n, init), want = w_csum_i32(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("csum_i32 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint64_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i64(); q[i] = gen_i64(); }
                for (int k = 0; k < 3; k++) { uint64_t init = k == 0 ? (uint64_t)5 : k == 1 ? (uint64_t)~0ull : (uint64_t)0;
                    uint64_t got = ccount_i64(in + off, q + off, n, init), want = w_ccount_i64(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("ccount_i64 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint16_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i16(); q[i] = gen_i16(); }
                for (int k = 0; k < 3; k++) { uint16_t init = k == 0 ? (uint16_t)5 : k == 1 ? (uint16_t)~0ull : (uint16_t)0;
                    uint16_t got = cxor_i16(in + off, q + off, n, init), want = w_cxor_i16(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("cxor_i16 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint8_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i8(); q[i] = gen_i8(); }
                for (int k = 0; k < 3; k++) { uint8_t init = k == 0 ? (uint8_t)5 : k == 1 ? (uint8_t)~0ull : (uint8_t)0;
                    uint8_t got = cor_i8(in + off, q + off, n, init), want = w_cor_i8(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("cor_i8 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); q[i] = gen_i32(); }
                for (int k = 0; k < 3; k++) { uint32_t init = k == 0 ? (uint32_t)5 : k == 1 ? (uint32_t)~0ull : (uint32_t)0;
                    uint32_t got = cmul_i32(in + off, q + off, n, init), want = w_cmul_i32(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("cmul_i32 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint64_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i64(); q[i] = gen_i64(); }
                for (int k = 0; k < 3; k++) { uint64_t init = k == 0 ? (uint64_t)5 : k == 1 ? (uint64_t)~0ull : (uint64_t)0;
                    uint64_t got = cand_i64(in + off, q + off, n, init), want = w_cand_i64(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("cand_i64 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); q[i] = gen_i32(); }
                for (int k = 0; k < 3; k++) { uint32_t init = k == 0 ? (uint32_t)5 : k == 1 ? (uint32_t)~0ull : (uint32_t)0;
                    uint32_t got = latemask_i32(in + off, q + off, n, init), want = w_latemask_i32(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("latemask_i32 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint64_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i64(); q[i] = gen_i64(); }
                for (int k = 0; k < 3; k++) { uint64_t init = k == 0 ? (uint64_t)5 : k == 1 ? (uint64_t)~0ull : (uint64_t)0;
                    uint64_t got = mixed_i64(in + off, q + off, n, init), want = w_mixed_i64(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("mixed_i64 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); q[i] = gen_i32(); }
                for (int k = 0; k < 3; k++) { uint32_t init = k == 0 ? (uint32_t)5 : k == 1 ? (uint32_t)~0ull : (uint32_t)0;
                    uint32_t got = cdiv_i32(in + off, q + off, n, init), want = w_cdiv_i32(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("cdiv_i32 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    {
        static uint32_t in[80], q[80];
        for (int off = 0; off < 4; off++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = gen_i32(); q[i] = gen_i32(); }
                for (int k = 0; k < 3; k++) { uint32_t init = k == 0 ? (uint32_t)5 : k == 1 ? (uint32_t)~0ull : (uint32_t)0;
                    uint32_t got = cload_i32(in + off, q + off, n, init), want = w_cload_i32(in + off, q + off, n, init);
                    checks++;
                    if (got != want) { if (fails < 20) printf("cload_i32 off=%d n=%ld got=%llx want=%llx\n", off, (long)n, (unsigned long long)got, (unsigned long long)want); fails++; }
                }
            }
    }
    printf("if_conv: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
