/* Independent C oracle for tests/fixtures/iv_data.hir (M05P/P4.4 IV-as-data & base+iv). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

extern uint32_t direct_iv_red_i32(int32_t n);
extern uint64_t direct_iv_red_i64(int64_t n);
extern uint8_t direct_iv_red_i8(uint8_t n);
extern uint16_t direct_iv_red_i16(uint16_t n);
extern void isize_sext_i64(const uint64_t *a, uint64_t *b, intptr_t n);
extern void isize_zext_i64(const uint64_t *a, uint64_t *b, intptr_t n);
extern void isize_trunc_i32(int32_t *out, intptr_t n);
extern void isize_trunc_i16(uint16_t *out, intptr_t n);
extern void isize_trunc_i8(uint8_t *out, intptr_t n);
extern uint64_t isize_red_sext_i64(const uint64_t *a, intptr_t n);
extern int64_t i32_signed_sext_neg(int32_t *out, int32_t start, int32_t end);
extern uint64_t i32_unsigned_zext_mid(uint32_t start, uint32_t end);
extern uint64_t neg_signed_zext_cross0(int32_t start, int32_t end);
extern int64_t neg_unsigned_sext_crossmax(uint32_t start, uint32_t end);
extern uint64_t stackbuf_like(const uint64_t *a, intptr_t n);
extern uint64_t base_plus_iv_load(const uint64_t *a, intptr_t base, intptr_t n);
extern void rev_copy_i8(const uint8_t *a, uint8_t *b, intptr_t n);
extern void rev_copy_i16(const uint16_t *a, uint16_t *b, intptr_t n);
extern void rev_copy_i32(const int32_t *a, int32_t *b, intptr_t n);
extern uint64_t rev_red_i64(const uint64_t *a, intptr_t n);

static long checks = 0, fails = 0;
static void chk64(const char *name, intptr_t k, uint64_t got, uint64_t want) {
    checks++;
    if (got != want) {
        if (fails < 20) printf("FAIL %s(k=%ld): got=0x%llx want=0x%llx\n", name, (long)k, (unsigned long long)got, (unsigned long long)want);
        fails++;
    }
}

int main(void) {
    static uint64_t a64[512], b64[512];
    static int32_t o32[80];
    static uint16_t o16[80];
    static uint8_t o8[80];
    for (int i = 0; i < 512; i++) a64[i] = 0x9e3779b97f4a7c15ull * (uint64_t)(i + 1) ^ ((uint64_t)i << 17);

    for (int n = 0; n <= 70; n++) {
        uint32_t r32 = 0;
        uint64_t r64 = 0;
        uint8_t r8 = 0;
        uint16_t r16 = 0;
        for (int i = 0; i < n; i++) {
            r32 += (uint32_t)i * 3u;
            r64 ^= (uint64_t)i * 0x9e37ull;
            r8 = (uint8_t)(r8 + (uint8_t)(i ^ 0x5a));
            r16 = (uint16_t)(r16 + (uint16_t)(i + 100));
        }
        chk64("direct_iv_red_i32", n, direct_iv_red_i32(n), r32);
        chk64("direct_iv_red_i64", n, direct_iv_red_i64(n), r64);
        chk64("direct_iv_red_i8", n, direct_iv_red_i8((uint8_t)n), r8);
        chk64("direct_iv_red_i16", n, direct_iv_red_i16((uint16_t)n), r16);

        memset(b64, 0x5a, sizeof b64);
        isize_sext_i64(a64, b64, n);
        for (int i = 0; i < 80; i++) chk64("isize_sext_i64", n * 100 + i, b64[i], i < n ? (a64[i] ^ (uint64_t)(int64_t)i) : 0x5a5a5a5a5a5a5a5aull);

        memset(b64, 0x5a, sizeof b64);
        isize_zext_i64(a64, b64, n);
        for (int i = 0; i < 80; i++) chk64("isize_zext_i64", n * 100 + i, b64[i], i < n ? (a64[i] + (uint64_t)i) : 0x5a5a5a5a5a5a5a5aull);

        memset(o32, 0x5a, sizeof o32);
        isize_trunc_i32(o32, n);
        for (int i = 0; i < 80; i++) chk64("isize_trunc_i32", n * 100 + i, (uint32_t)o32[i], i < n ? (uint32_t)((uint32_t)i * 7u) : 0x5a5a5a5au);

        memset(o16, 0x5a, sizeof o16);
        isize_trunc_i16(o16, n);
        for (int i = 0; i < 80; i++) chk64("isize_trunc_i16", n * 100 + i, o16[i], i < n ? (uint16_t)(i + 3) : 0x5a5au);

        memset(o8, 0x5a, sizeof o8);
        isize_trunc_i8(o8, n);
        for (int i = 0; i < 80; i++) chk64("isize_trunc_i8", n * 100 + i, o8[i], i < n ? (uint8_t)(i ^ 0x33) : 0x5au);

        uint64_t red_want = 0;
        for (int i = 0; i < n; i++) red_want += a64[i] * (uint64_t)(int64_t)i;
        chk64("isize_red_sext_i64", n, isize_red_sext_i64(a64, n), red_want);

        uint64_t bpi_want = 0;
        intptr_t base = (n * 3) & 63;
        for (int j = 0; j < n; j++) bpi_want += (a64[base + j] ^ (uint64_t)(int64_t)j);
        chk64("base_plus_iv_load", n, base_plus_iv_load(a64, base, n), bpi_want);
    }

    // Signed sext crossing 0 (-10..20) and negative-legality signed zext crossing 0.
    for (int end = -10; end <= 25; end++) {
        int64_t w_sext = 0;
        uint64_t w_zext = 0;
        for (int32_t i = -10; i < end; i++) {
            w_sext += (int64_t)i;
            w_zext += (uint64_t)(uint32_t)i;
        }
        chk64("i32_signed_sext_neg", end, (uint64_t)i32_signed_sext_neg(o32, -10, end), (uint64_t)w_sext);
        chk64("neg_signed_zext_cross0", end, neg_signed_zext_cross0(-10, end), w_zext);
    }

    // Unsigned zext crossing INT32_MAX and negative-legality unsigned sext crossing INT32_MAX.
    for (uint32_t end = 0x7ffffff8u; end <= 0x80000018u; end++) {
        uint64_t w_zext = 0;
        int64_t w_sext = 0;
        for (uint32_t i = 0x7ffffff8u; i < end; i++) {
            w_zext += (uint64_t)i;
            w_sext += (int64_t)(int32_t)i;
        }
        chk64("i32_unsigned_zext_mid", (intptr_t)end, i32_unsigned_zext_mid(0x7ffffff8u, end), w_zext);
        chk64("neg_unsigned_sext_crossmax", (intptr_t)end, (uint64_t)neg_unsigned_sext_crossmax(0x7ffffff8u, end), (uint64_t)w_sext);
    }

    // stackbuf-like (0, 256, 512).
    for (intptr_t n = 0; n <= 512; n += 256) {
        uint64_t acc = 0;
        uint64_t buf[256];
        for (intptr_t base = 0; base < n; base += 256) {
            for (intptr_t j = 0; j < 256; j++) buf[j] = a64[base + j] ^ (uint64_t)j;
            for (intptr_t k = 0; k < 256; k++) acc += buf[255 - k] * (uint64_t)k;
        }
        chk64("stackbuf_like", n, stackbuf_like(a64, n), acc);
    }

    // Reverse-stride contiguous loads across i8/i16/i32/i64 (tails n=0..70).
    static uint8_t ri8[80], ro8[80];
    static uint16_t ri16[80], ro16[80];
    static int32_t ri32[80], ro32[80];
    for (int i = 0; i < 80; i++) {
        ri8[i] = (uint8_t)(i * 7 + 3);
        ri16[i] = (uint16_t)(i * 313 + 17);
        ri32[i] = (int32_t)(i * 1000003 - 42);
    }
    for (int n = 0; n <= 70; n++) {
        memset(ro8, 0x5a, sizeof ro8);
        rev_copy_i8(ri8, ro8, n);
        for (int i = 0; i < 80; i++) chk64("rev_copy_i8", n * 100 + i, ro8[i], i < n ? ri8[79 - i] : 0x5au);

        memset(ro16, 0x5a, sizeof ro16);
        rev_copy_i16(ri16, ro16, n);
        for (int i = 0; i < 80; i++) chk64("rev_copy_i16", n * 100 + i, ro16[i], i < n ? ri16[79 - i] : 0x5a5au);

        memset(ro32, 0x5a, sizeof ro32);
        rev_copy_i32(ri32, ro32, n);
        for (int i = 0; i < 80; i++) chk64("rev_copy_i32", n * 100 + i, (uint32_t)ro32[i], i < n ? (uint32_t)ri32[79 - i] : 0x5a5a5a5au);

        uint64_t rwant = 0;
        for (int k = 0; k < n; k++) rwant += a64[79 - k] * (uint64_t)(int64_t)k;
        chk64("rev_red_i64", n, rev_red_i64(a64, n), rwant);
    }

    printf("iv_data: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
