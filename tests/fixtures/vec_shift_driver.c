/* Oracle for tests/fixtures/vec_shift.hir (M05P/P4.4 vector shifts). Generated; do not edit by hand.
 *
 * Expected values follow HIR semantics (HIR.md §4) and are computed here independently of Hadron:
 * shl/lshr/ashr by an amount below the width on W-bit lanes, results truncated to W bits; ashr
 * is computed without relying on C's signed right shift. Every kernel runs for every length
 * 0..70 at offsets 0..3 (unaligned vector bodies, tails and zero trips); elements outside [0, n)
 * must stay untouched. `./bin` prints the summary and exits 0 on success; `./bin trap K` calls the
 * K-th out-of-range loop with n = 5, which must trap; `var_shl_i32` is checked with amounts 0..31. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static long checks, fails;
static uint64_t rs = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs; }
static uint8_t sar_i8(uint8_t x, unsigned a) { uint8_t r = (uint8_t)(x >> a); if (a && (x >> (8 - 1))) r |= (uint8_t)~((uint8_t)~(uint8_t)0 >> a); return r; }
static uint16_t sar_i16(uint16_t x, unsigned a) { uint16_t r = (uint16_t)(x >> a); if (a && (x >> (16 - 1))) r |= (uint16_t)~((uint16_t)~(uint16_t)0 >> a); return r; }
static uint32_t sar_i32(uint32_t x, unsigned a) { uint32_t r = (uint32_t)(x >> a); if (a && (x >> (32 - 1))) r |= (uint32_t)~((uint32_t)~(uint32_t)0 >> a); return r; }
static uint64_t sar_i64(uint64_t x, unsigned a) { uint64_t r = (uint64_t)(x >> a); if (a && (x >> (64 - 1))) r |= (uint64_t)~((uint64_t)~(uint64_t)0 >> a); return r; }
void shl_i8_0(const void *, void *, intptr_t);
void shl_i8_1(const void *, void *, intptr_t);
void shl_i8_3(const void *, void *, intptr_t);
void shl_i8_7(const void *, void *, intptr_t);
void lshr_i8_0(const void *, void *, intptr_t);
void lshr_i8_1(const void *, void *, intptr_t);
void lshr_i8_3(const void *, void *, intptr_t);
void lshr_i8_7(const void *, void *, intptr_t);
void ashr_i8_0(const void *, void *, intptr_t);
void ashr_i8_1(const void *, void *, intptr_t);
void ashr_i8_3(const void *, void *, intptr_t);
void ashr_i8_7(const void *, void *, intptr_t);
void cv_lshr_i8(const void *, void *, intptr_t);
void shl_i16_0(const void *, void *, intptr_t);
void shl_i16_1(const void *, void *, intptr_t);
void shl_i16_3(const void *, void *, intptr_t);
void shl_i16_15(const void *, void *, intptr_t);
void lshr_i16_0(const void *, void *, intptr_t);
void lshr_i16_1(const void *, void *, intptr_t);
void lshr_i16_3(const void *, void *, intptr_t);
void lshr_i16_15(const void *, void *, intptr_t);
void ashr_i16_0(const void *, void *, intptr_t);
void ashr_i16_1(const void *, void *, intptr_t);
void ashr_i16_3(const void *, void *, intptr_t);
void ashr_i16_15(const void *, void *, intptr_t);
void cv_lshr_i16(const void *, void *, intptr_t);
void shl_i32_0(const void *, void *, intptr_t);
void shl_i32_1(const void *, void *, intptr_t);
void shl_i32_3(const void *, void *, intptr_t);
void shl_i32_31(const void *, void *, intptr_t);
void lshr_i32_0(const void *, void *, intptr_t);
void lshr_i32_1(const void *, void *, intptr_t);
void lshr_i32_3(const void *, void *, intptr_t);
void lshr_i32_31(const void *, void *, intptr_t);
void ashr_i32_0(const void *, void *, intptr_t);
void ashr_i32_1(const void *, void *, intptr_t);
void ashr_i32_3(const void *, void *, intptr_t);
void ashr_i32_31(const void *, void *, intptr_t);
void cv_lshr_i32(const void *, void *, intptr_t);
void shl_i64_0(const void *, void *, intptr_t);
void shl_i64_1(const void *, void *, intptr_t);
void shl_i64_3(const void *, void *, intptr_t);
void shl_i64_63(const void *, void *, intptr_t);
void lshr_i64_0(const void *, void *, intptr_t);
void lshr_i64_1(const void *, void *, intptr_t);
void lshr_i64_3(const void *, void *, intptr_t);
void lshr_i64_63(const void *, void *, intptr_t);
void ashr_i64_0(const void *, void *, intptr_t);
void ashr_i64_1(const void *, void *, intptr_t);
void ashr_i64_3(const void *, void *, intptr_t);
void ashr_i64_63(const void *, void *, intptr_t);
void cv_lshr_i64(const void *, void *, intptr_t);
void mix_i32(const void *, void *, intptr_t);
void mix_i16(const void *, void *, intptr_t);
void ext_i8(const void *, void *, intptr_t);
void stencil_i32(const void *, void *, intptr_t);
void hv_i32x4(const void *, void *);
void hv_i16x8(const void *, void *);
void hv_i64x2(const void *, void *);
void slp_shl4_i32(const void *, void *);
void slp_shlv_i32(const void *, const void *, void *);
void oobl_shl_i32(const void *, void *, intptr_t);
void oobl_lshr_i16(const void *, void *, intptr_t);
void oobl_ashr_i8(const void *, void *, intptr_t);
void var_shl_i32(const void *, void *, intptr_t, int32_t);

static void check_i8(const char *name, void (*f)(const void *, void *, intptr_t), uint8_t (*want)(uint8_t)) {
    static uint8_t in[80], out[80];
    for (int off = 0; off < 4; off++)
        for (intptr_t n = 0; n <= 70; n++) {
            for (int i = 0; i < 80; i++) { uint64_t r = rnd(); in[i] = (uint8_t)(i % 7 == 0 ? ~0ull : i % 11 == 0 ? (1ull << (8 - 1)) : r); out[i] = (uint8_t)0x5a5a5a5a5a5a5a5aull; }
            f(in + off, out + off, n);
            for (int i = 0; i < 80; i++) {
                uint8_t e = (i >= off && i < off + n) ? want(in[i]) : (uint8_t)0x5a5a5a5a5a5a5a5aull;
                checks++;
                if (out[i] != e) { if (fails < 20) printf("%s off=%d n=%ld i=%d got=%llx want=%llx\n", name, off, (long)n, i, (unsigned long long)out[i], (unsigned long long)e); fails++; }
            }
        }
}
static void check_i16(const char *name, void (*f)(const void *, void *, intptr_t), uint16_t (*want)(uint16_t)) {
    static uint16_t in[80], out[80];
    for (int off = 0; off < 4; off++)
        for (intptr_t n = 0; n <= 70; n++) {
            for (int i = 0; i < 80; i++) { uint64_t r = rnd(); in[i] = (uint16_t)(i % 7 == 0 ? ~0ull : i % 11 == 0 ? (1ull << (16 - 1)) : r); out[i] = (uint16_t)0x5a5a5a5a5a5a5a5aull; }
            f(in + off, out + off, n);
            for (int i = 0; i < 80; i++) {
                uint16_t e = (i >= off && i < off + n) ? want(in[i]) : (uint16_t)0x5a5a5a5a5a5a5a5aull;
                checks++;
                if (out[i] != e) { if (fails < 20) printf("%s off=%d n=%ld i=%d got=%llx want=%llx\n", name, off, (long)n, i, (unsigned long long)out[i], (unsigned long long)e); fails++; }
            }
        }
}
static void check_i32(const char *name, void (*f)(const void *, void *, intptr_t), uint32_t (*want)(uint32_t)) {
    static uint32_t in[80], out[80];
    for (int off = 0; off < 4; off++)
        for (intptr_t n = 0; n <= 70; n++) {
            for (int i = 0; i < 80; i++) { uint64_t r = rnd(); in[i] = (uint32_t)(i % 7 == 0 ? ~0ull : i % 11 == 0 ? (1ull << (32 - 1)) : r); out[i] = (uint32_t)0x5a5a5a5a5a5a5a5aull; }
            f(in + off, out + off, n);
            for (int i = 0; i < 80; i++) {
                uint32_t e = (i >= off && i < off + n) ? want(in[i]) : (uint32_t)0x5a5a5a5a5a5a5a5aull;
                checks++;
                if (out[i] != e) { if (fails < 20) printf("%s off=%d n=%ld i=%d got=%llx want=%llx\n", name, off, (long)n, i, (unsigned long long)out[i], (unsigned long long)e); fails++; }
            }
        }
}
static void check_i64(const char *name, void (*f)(const void *, void *, intptr_t), uint64_t (*want)(uint64_t)) {
    static uint64_t in[80], out[80];
    for (int off = 0; off < 4; off++)
        for (intptr_t n = 0; n <= 70; n++) {
            for (int i = 0; i < 80; i++) { uint64_t r = rnd(); in[i] = (uint64_t)(i % 7 == 0 ? ~0ull : i % 11 == 0 ? (1ull << (64 - 1)) : r); out[i] = (uint64_t)0x5a5a5a5a5a5a5a5aull; }
            f(in + off, out + off, n);
            for (int i = 0; i < 80; i++) {
                uint64_t e = (i >= off && i < off + n) ? want(in[i]) : (uint64_t)0x5a5a5a5a5a5a5a5aull;
                checks++;
                if (out[i] != e) { if (fails < 20) printf("%s off=%d n=%ld i=%d got=%llx want=%llx\n", name, off, (long)n, i, (unsigned long long)out[i], (unsigned long long)e); fails++; }
            }
        }
}
static uint8_t w_shl_i8_0(uint8_t x) { return (uint8_t)(x << 0); }
static uint8_t w_shl_i8_1(uint8_t x) { return (uint8_t)(x << 1); }
static uint8_t w_shl_i8_3(uint8_t x) { return (uint8_t)(x << 3); }
static uint8_t w_shl_i8_7(uint8_t x) { return (uint8_t)(x << 7); }
static uint8_t w_lshr_i8_0(uint8_t x) { return (uint8_t)(x >> 0); }
static uint8_t w_lshr_i8_1(uint8_t x) { return (uint8_t)(x >> 1); }
static uint8_t w_lshr_i8_3(uint8_t x) { return (uint8_t)(x >> 3); }
static uint8_t w_lshr_i8_7(uint8_t x) { return (uint8_t)(x >> 7); }
static uint8_t w_ashr_i8_0(uint8_t x) { return (uint8_t)sar_i8(x, 0); }
static uint8_t w_ashr_i8_1(uint8_t x) { return (uint8_t)sar_i8(x, 1); }
static uint8_t w_ashr_i8_3(uint8_t x) { return (uint8_t)sar_i8(x, 3); }
static uint8_t w_ashr_i8_7(uint8_t x) { return (uint8_t)sar_i8(x, 7); }
static uint8_t w_cv_lshr_i8(uint8_t x) { return (uint8_t)(x >> 2); }
static uint16_t w_shl_i16_0(uint16_t x) { return (uint16_t)(x << 0); }
static uint16_t w_shl_i16_1(uint16_t x) { return (uint16_t)(x << 1); }
static uint16_t w_shl_i16_3(uint16_t x) { return (uint16_t)(x << 3); }
static uint16_t w_shl_i16_15(uint16_t x) { return (uint16_t)(x << 15); }
static uint16_t w_lshr_i16_0(uint16_t x) { return (uint16_t)(x >> 0); }
static uint16_t w_lshr_i16_1(uint16_t x) { return (uint16_t)(x >> 1); }
static uint16_t w_lshr_i16_3(uint16_t x) { return (uint16_t)(x >> 3); }
static uint16_t w_lshr_i16_15(uint16_t x) { return (uint16_t)(x >> 15); }
static uint16_t w_ashr_i16_0(uint16_t x) { return (uint16_t)sar_i16(x, 0); }
static uint16_t w_ashr_i16_1(uint16_t x) { return (uint16_t)sar_i16(x, 1); }
static uint16_t w_ashr_i16_3(uint16_t x) { return (uint16_t)sar_i16(x, 3); }
static uint16_t w_ashr_i16_15(uint16_t x) { return (uint16_t)sar_i16(x, 15); }
static uint16_t w_cv_lshr_i16(uint16_t x) { return (uint16_t)(x >> 2); }
static uint32_t w_shl_i32_0(uint32_t x) { return (uint32_t)(x << 0); }
static uint32_t w_shl_i32_1(uint32_t x) { return (uint32_t)(x << 1); }
static uint32_t w_shl_i32_3(uint32_t x) { return (uint32_t)(x << 3); }
static uint32_t w_shl_i32_31(uint32_t x) { return (uint32_t)(x << 31); }
static uint32_t w_lshr_i32_0(uint32_t x) { return (uint32_t)(x >> 0); }
static uint32_t w_lshr_i32_1(uint32_t x) { return (uint32_t)(x >> 1); }
static uint32_t w_lshr_i32_3(uint32_t x) { return (uint32_t)(x >> 3); }
static uint32_t w_lshr_i32_31(uint32_t x) { return (uint32_t)(x >> 31); }
static uint32_t w_ashr_i32_0(uint32_t x) { return (uint32_t)sar_i32(x, 0); }
static uint32_t w_ashr_i32_1(uint32_t x) { return (uint32_t)sar_i32(x, 1); }
static uint32_t w_ashr_i32_3(uint32_t x) { return (uint32_t)sar_i32(x, 3); }
static uint32_t w_ashr_i32_31(uint32_t x) { return (uint32_t)sar_i32(x, 31); }
static uint32_t w_cv_lshr_i32(uint32_t x) { return (uint32_t)(x >> 2); }
static uint64_t w_shl_i64_0(uint64_t x) { return (uint64_t)(x << 0); }
static uint64_t w_shl_i64_1(uint64_t x) { return (uint64_t)(x << 1); }
static uint64_t w_shl_i64_3(uint64_t x) { return (uint64_t)(x << 3); }
static uint64_t w_shl_i64_63(uint64_t x) { return (uint64_t)(x << 63); }
static uint64_t w_lshr_i64_0(uint64_t x) { return (uint64_t)(x >> 0); }
static uint64_t w_lshr_i64_1(uint64_t x) { return (uint64_t)(x >> 1); }
static uint64_t w_lshr_i64_3(uint64_t x) { return (uint64_t)(x >> 3); }
static uint64_t w_lshr_i64_63(uint64_t x) { return (uint64_t)(x >> 63); }
static uint64_t w_ashr_i64_0(uint64_t x) { return (uint64_t)sar_i64(x, 0); }
static uint64_t w_ashr_i64_1(uint64_t x) { return (uint64_t)sar_i64(x, 1); }
static uint64_t w_ashr_i64_3(uint64_t x) { return (uint64_t)sar_i64(x, 3); }
static uint64_t w_ashr_i64_63(uint64_t x) { return (uint64_t)sar_i64(x, 63); }
static uint64_t w_cv_lshr_i64(uint64_t x) { return (uint64_t)(x >> 2); }
static uint32_t w_mix_i32(uint32_t x) { return (uint32_t)(((x >> 3) ^ (uint32_t)(x << 5)) + (uint32_t)sar_i32(x, 7)); }
static uint16_t w_mix_i16(uint16_t x) { return (uint16_t)((x >> 4) | (uint16_t)(x << 4)); }
static uint8_t w_ext_i8(uint8_t x) { return (uint8_t)sar_i8((uint8_t)(x << 4), 4); }

int main(int argc, char **argv) {
    if (argc == 3 && strcmp(argv[1], "trap") == 0) {
        static uint32_t in[8] = {1, 2, 3, 4, 5, 6, 7, 8}, out[8];
        switch (atoi(argv[2])) {
        case 0: oobl_shl_i32(in, out, 5); break;
        case 1: oobl_lshr_i16(in, out, 5); break;
        case 2: oobl_ashr_i8(in, out, 5); break;
        default: return 2;
        }
        printf("no trap\n");
        return 3;
    }
    check_i8("shl_i8_0", shl_i8_0, w_shl_i8_0);
    check_i8("shl_i8_1", shl_i8_1, w_shl_i8_1);
    check_i8("shl_i8_3", shl_i8_3, w_shl_i8_3);
    check_i8("shl_i8_7", shl_i8_7, w_shl_i8_7);
    check_i8("lshr_i8_0", lshr_i8_0, w_lshr_i8_0);
    check_i8("lshr_i8_1", lshr_i8_1, w_lshr_i8_1);
    check_i8("lshr_i8_3", lshr_i8_3, w_lshr_i8_3);
    check_i8("lshr_i8_7", lshr_i8_7, w_lshr_i8_7);
    check_i8("ashr_i8_0", ashr_i8_0, w_ashr_i8_0);
    check_i8("ashr_i8_1", ashr_i8_1, w_ashr_i8_1);
    check_i8("ashr_i8_3", ashr_i8_3, w_ashr_i8_3);
    check_i8("ashr_i8_7", ashr_i8_7, w_ashr_i8_7);
    check_i8("cv_lshr_i8", cv_lshr_i8, w_cv_lshr_i8);
    check_i16("shl_i16_0", shl_i16_0, w_shl_i16_0);
    check_i16("shl_i16_1", shl_i16_1, w_shl_i16_1);
    check_i16("shl_i16_3", shl_i16_3, w_shl_i16_3);
    check_i16("shl_i16_15", shl_i16_15, w_shl_i16_15);
    check_i16("lshr_i16_0", lshr_i16_0, w_lshr_i16_0);
    check_i16("lshr_i16_1", lshr_i16_1, w_lshr_i16_1);
    check_i16("lshr_i16_3", lshr_i16_3, w_lshr_i16_3);
    check_i16("lshr_i16_15", lshr_i16_15, w_lshr_i16_15);
    check_i16("ashr_i16_0", ashr_i16_0, w_ashr_i16_0);
    check_i16("ashr_i16_1", ashr_i16_1, w_ashr_i16_1);
    check_i16("ashr_i16_3", ashr_i16_3, w_ashr_i16_3);
    check_i16("ashr_i16_15", ashr_i16_15, w_ashr_i16_15);
    check_i16("cv_lshr_i16", cv_lshr_i16, w_cv_lshr_i16);
    check_i32("shl_i32_0", shl_i32_0, w_shl_i32_0);
    check_i32("shl_i32_1", shl_i32_1, w_shl_i32_1);
    check_i32("shl_i32_3", shl_i32_3, w_shl_i32_3);
    check_i32("shl_i32_31", shl_i32_31, w_shl_i32_31);
    check_i32("lshr_i32_0", lshr_i32_0, w_lshr_i32_0);
    check_i32("lshr_i32_1", lshr_i32_1, w_lshr_i32_1);
    check_i32("lshr_i32_3", lshr_i32_3, w_lshr_i32_3);
    check_i32("lshr_i32_31", lshr_i32_31, w_lshr_i32_31);
    check_i32("ashr_i32_0", ashr_i32_0, w_ashr_i32_0);
    check_i32("ashr_i32_1", ashr_i32_1, w_ashr_i32_1);
    check_i32("ashr_i32_3", ashr_i32_3, w_ashr_i32_3);
    check_i32("ashr_i32_31", ashr_i32_31, w_ashr_i32_31);
    check_i32("cv_lshr_i32", cv_lshr_i32, w_cv_lshr_i32);
    check_i64("shl_i64_0", shl_i64_0, w_shl_i64_0);
    check_i64("shl_i64_1", shl_i64_1, w_shl_i64_1);
    check_i64("shl_i64_3", shl_i64_3, w_shl_i64_3);
    check_i64("shl_i64_63", shl_i64_63, w_shl_i64_63);
    check_i64("lshr_i64_0", lshr_i64_0, w_lshr_i64_0);
    check_i64("lshr_i64_1", lshr_i64_1, w_lshr_i64_1);
    check_i64("lshr_i64_3", lshr_i64_3, w_lshr_i64_3);
    check_i64("lshr_i64_63", lshr_i64_63, w_lshr_i64_63);
    check_i64("ashr_i64_0", ashr_i64_0, w_ashr_i64_0);
    check_i64("ashr_i64_1", ashr_i64_1, w_ashr_i64_1);
    check_i64("ashr_i64_3", ashr_i64_3, w_ashr_i64_3);
    check_i64("ashr_i64_63", ashr_i64_63, w_ashr_i64_63);
    check_i64("cv_lshr_i64", cv_lshr_i64, w_cv_lshr_i64);
    check_i32("mix_i32", mix_i32, w_mix_i32);
    check_i16("mix_i16", mix_i16, w_mix_i16);
    check_i8("ext_i8", ext_i8, w_ext_i8);
    {
        static uint32_t in[80], out[80];
        for (int t = 0; t < 4; t++)
            for (intptr_t n = 0; n <= 70; n++) {
                for (int i = 0; i < 80; i++) { in[i] = (uint32_t)rnd(); out[i] = 0x5a5a5a5au; }
                stencil_i32(in + t, out + t, n);
                for (int i = 0; i < 80; i++) {
                    uint32_t e = (i >= t + 1 && i < t + n && i + 1 < 80) ? in[i - 1] + in[i] * 2u + in[i + 1] : 0x5a5a5a5au;
                    checks++;
                    if (out[i] != e) { if (fails < 20) printf("stencil_i32 t=%d n=%ld i=%d got=%x want=%x\n", t, (long)n, i, out[i], e); fails++; }
                }
            }
        for (int k = 0; k < 32; k++)
            for (intptr_t n = 0; n <= 40; n++) {
                for (int i = 0; i < 80; i++) { in[i] = (uint32_t)rnd(); out[i] = 0x5a5a5a5au; }
                var_shl_i32(in, out, n, k);
                for (int i = 0; i < 80; i++) {
                    uint32_t e = i < n ? in[i] << k : 0x5a5a5a5au;
                    checks++;
                    if (out[i] != e) { if (fails < 20) printf("var_shl_i32 k=%d n=%ld i=%d\n", k, (long)n, i); fails++; }
                }
            }
    }
    for (int it = 0; it < 64; it++) {
        static uint32_t in[8], out[64];
        for (int i = 0; i < 4; i++) { uint64_t r = rnd(); in[i] = (uint32_t)(it == 0 ? ~0ull : it == 1 ? (1ull << (32 - 1)) : r); }
        hv_i32x4(in, out);
        for (int i = 0; i < 4; i++) { uint32_t e = (uint32_t)(in[i] >> 0); checks++; if (out[0 + i] != e) { if (fails < 20) printf("hv_i32x4 op0 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[0 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 4; i++) { uint32_t e = sar_i32(in[i], 0); checks++; if (out[4 + i] != e) { if (fails < 20) printf("hv_i32x4 op1 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[4 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 4; i++) { uint32_t e = (uint32_t)(in[i] << 31); checks++; if (out[8 + i] != e) { if (fails < 20) printf("hv_i32x4 op2 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[8 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 4; i++) { uint32_t e = (uint32_t)(in[i] >> 1); checks++; if (out[12 + i] != e) { if (fails < 20) printf("hv_i32x4 op3 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[12 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 4; i++) { uint32_t e = sar_i32(in[i], 31); checks++; if (out[16 + i] != e) { if (fails < 20) printf("hv_i32x4 op4 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[16 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 4; i++) { uint32_t e = (uint32_t)(in[i] << 0); checks++; if (out[20 + i] != e) { if (fails < 20) printf("hv_i32x4 op5 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[20 + i], (unsigned long long)e); fails++; } }
    }
    for (int it = 0; it < 64; it++) {
        static uint16_t in[8], out[64];
        for (int i = 0; i < 8; i++) { uint64_t r = rnd(); in[i] = (uint16_t)(it == 0 ? ~0ull : it == 1 ? (1ull << (16 - 1)) : r); }
        hv_i16x8(in, out);
        for (int i = 0; i < 8; i++) { uint16_t e = (uint16_t)(in[i] >> 0); checks++; if (out[0 + i] != e) { if (fails < 20) printf("hv_i16x8 op0 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[0 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 8; i++) { uint16_t e = sar_i16(in[i], 15); checks++; if (out[8 + i] != e) { if (fails < 20) printf("hv_i16x8 op1 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[8 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 8; i++) { uint16_t e = (uint16_t)(in[i] << 15); checks++; if (out[16 + i] != e) { if (fails < 20) printf("hv_i16x8 op2 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[16 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 8; i++) { uint16_t e = (uint16_t)(in[i] >> 9); checks++; if (out[24 + i] != e) { if (fails < 20) printf("hv_i16x8 op3 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[24 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 8; i++) { uint16_t e = sar_i16(in[i], 0); checks++; if (out[32 + i] != e) { if (fails < 20) printf("hv_i16x8 op4 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[32 + i], (unsigned long long)e); fails++; } }
    }
    for (int it = 0; it < 64; it++) {
        static uint64_t in[8], out[64];
        for (int i = 0; i < 2; i++) { uint64_t r = rnd(); in[i] = (uint64_t)(it == 0 ? ~0ull : it == 1 ? (1ull << (64 - 1)) : r); }
        hv_i64x2(in, out);
        for (int i = 0; i < 2; i++) { uint64_t e = (uint64_t)(in[i] >> 0); checks++; if (out[0 + i] != e) { if (fails < 20) printf("hv_i64x2 op0 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[0 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 2; i++) { uint64_t e = (uint64_t)(in[i] << 63); checks++; if (out[2 + i] != e) { if (fails < 20) printf("hv_i64x2 op1 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[2 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 2; i++) { uint64_t e = (uint64_t)(in[i] >> 63); checks++; if (out[4 + i] != e) { if (fails < 20) printf("hv_i64x2 op2 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[4 + i], (unsigned long long)e); fails++; } }
        for (int i = 0; i < 2; i++) { uint64_t e = (uint64_t)(in[i] << 0); checks++; if (out[6 + i] != e) { if (fails < 20) printf("hv_i64x2 op3 i=%d got=%llx want=%llx\n", i, (unsigned long long)out[6 + i], (unsigned long long)e); fails++; } }
    }
    for (int it = 0; it < 64; it++) {
        static uint32_t in[4], out[4];
        for (int i = 0; i < 4; i++) in[i] = (uint32_t)rnd();
        slp_shl4_i32(in, out);
        for (int i = 0; i < 4; i++) { uint32_t e = in[i] << (i + 1); checks++; if (out[i] != e) { if (fails < 20) printf("slp_shl4_i32 i=%d\n", i); fails++; } }
    }
    for (int it = 0; it < 64; it++) {
        static uint32_t in[4], am[4], out[4];
        for (int i = 0; i < 4; i++) { in[i] = (uint32_t)rnd(); am[i] = (uint32_t)(rnd() % 32); }
        slp_shlv_i32(in, am, out);
        for (int i = 0; i < 4; i++) { uint32_t e = in[i] << am[i]; checks++; if (out[i] != e) { if (fails < 20) printf("slp_shlv_i32 i=%d\n", i); fails++; } }
    }
    printf("vec_shift: %ld checks, %ld failures, 3 trap cases\n", checks, fails);
    return fails != 0;
}
