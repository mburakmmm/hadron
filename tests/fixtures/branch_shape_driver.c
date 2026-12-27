/* P6.R16a oracle for tests/fixtures/branch_shape.hir. Build: cc -std=c11 -O0 branch_shape_driver.c branch_shape.o. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef int64_t i64;
typedef uint64_t u64;
i64 bh_hex(const uint8_t *, uint8_t *, i64);
static long checks, fails;
static void eq(const char *name, i64 n, u64 got, u64 want) {
    checks++;
    if (got != want && fails++ < 20) printf("FAIL %s(%lld): got %llx want %llx\n", name, (long long)n, (unsigned long long)got, (unsigned long long)want);
}
static u64 state = 88172645463325252ull;
static u64 rnd(void) { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state; }
static int digit(uint8_t c) {
    if ((uint8_t)(c - 48) < 10) return c - 48;
    uint8_t e = (uint8_t)((c | 32) - 97);
    return e < 6 ? e + 10 : -1;
}
i64 bh_add_i8_0(const uint8_t *, i64, int8_t);
static u64 c_bh_add_i8_0(const uint8_t *a, i64 n, uint8_t k) { uint8_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint8_t)(s + (uint8_t)((u64)a[i] * k)); return s; }
i64 bh_add_i8_1(const uint8_t *, i64, int8_t);
static u64 c_bh_add_i8_1(const uint8_t *a, i64 n, uint8_t k) { uint8_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint8_t)(s + (uint8_t)((u64)a[i] * k)); return s; }
i64 bh_sub_i8_0(const uint8_t *, i64, int8_t);
static u64 c_bh_sub_i8_0(const uint8_t *a, i64 n, uint8_t k) { uint8_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint8_t)(s - (uint8_t)((u64)a[i] * k)); return s; }
i64 bh_sub_i8_1(const uint8_t *, i64, int8_t);
static u64 c_bh_sub_i8_1(const uint8_t *a, i64 n, uint8_t k) { uint8_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint8_t)(s - (uint8_t)((u64)a[i] * k)); return s; }
i64 bh_or_i8_0(const uint8_t *, i64, int8_t);
static u64 c_bh_or_i8_0(const uint8_t *a, i64 n, uint8_t k) { uint8_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint8_t)(s | (uint8_t)((u64)a[i] * k)); return s; }
i64 bh_or_i8_1(const uint8_t *, i64, int8_t);
static u64 c_bh_or_i8_1(const uint8_t *a, i64 n, uint8_t k) { uint8_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint8_t)(s | (uint8_t)((u64)a[i] * k)); return s; }
i64 bh_xor_i8_0(const uint8_t *, i64, int8_t);
static u64 c_bh_xor_i8_0(const uint8_t *a, i64 n, uint8_t k) { uint8_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint8_t)(s ^ (uint8_t)((u64)a[i] * k)); return s; }
i64 bh_xor_i8_1(const uint8_t *, i64, int8_t);
static u64 c_bh_xor_i8_1(const uint8_t *a, i64 n, uint8_t k) { uint8_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint8_t)(s ^ (uint8_t)((u64)a[i] * k)); return s; }
i64 bh_step_i8_0(int8_t);
static u64 c_bh_step_i8_0(uint8_t x) { uint8_t y = (uint8_t)(x - (uint8_t)1ull); uint8_t z = (uint8_t)(y + (uint8_t)1ull), w = (uint8_t)(z - (uint8_t)0ull); uint8_t e = y == (uint8_t)0ull ? w : z, m = y != (uint8_t)0ull ? e : y; return (int8_t)w < (int8_t)(uint8_t)1ull ? m : x; }
i64 bh_step_i8_1(int8_t);
static u64 c_bh_step_i8_1(uint8_t x) { uint8_t y = (uint8_t)(x + (uint8_t)127ull); uint8_t z = (uint8_t)(y + (uint8_t)127ull), w = (uint8_t)(z - (uint8_t)128ull); uint8_t e = y == (uint8_t)128ull ? w : z, m = y != (uint8_t)128ull ? e : y; return (int8_t)w < (int8_t)(uint8_t)127ull ? m : x; }
i64 bh_step_i8_2(int8_t);
static u64 c_bh_step_i8_2(uint8_t x) { uint8_t y = (uint8_t)(x - (uint8_t)128ull); uint8_t z = (uint8_t)(y + (uint8_t)128ull), w = (uint8_t)(z - (uint8_t)127ull); uint8_t e = y == (uint8_t)127ull ? w : z, m = y != (uint8_t)127ull ? e : y; return (int8_t)w < (int8_t)(uint8_t)128ull ? m : x; }
i64 bh_step_i8_3(int8_t);
static u64 c_bh_step_i8_3(uint8_t x) { uint8_t y = (uint8_t)(x + (uint8_t)5ull); uint8_t z = (uint8_t)(y + (uint8_t)5ull), w = (uint8_t)(z - (uint8_t)3ull); uint8_t e = y == (uint8_t)3ull ? w : z, m = y != (uint8_t)3ull ? e : y; return (int8_t)w < (int8_t)(uint8_t)5ull ? m : x; }
i64 bh_add_i16_0(const uint16_t *, i64, int16_t);
static u64 c_bh_add_i16_0(const uint16_t *a, i64 n, uint16_t k) { uint16_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint16_t)(s + (uint16_t)((u64)a[i] * k)); return s; }
i64 bh_add_i16_1(const uint16_t *, i64, int16_t);
static u64 c_bh_add_i16_1(const uint16_t *a, i64 n, uint16_t k) { uint16_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint16_t)(s + (uint16_t)((u64)a[i] * k)); return s; }
i64 bh_sub_i16_0(const uint16_t *, i64, int16_t);
static u64 c_bh_sub_i16_0(const uint16_t *a, i64 n, uint16_t k) { uint16_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint16_t)(s - (uint16_t)((u64)a[i] * k)); return s; }
i64 bh_sub_i16_1(const uint16_t *, i64, int16_t);
static u64 c_bh_sub_i16_1(const uint16_t *a, i64 n, uint16_t k) { uint16_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint16_t)(s - (uint16_t)((u64)a[i] * k)); return s; }
i64 bh_or_i16_0(const uint16_t *, i64, int16_t);
static u64 c_bh_or_i16_0(const uint16_t *a, i64 n, uint16_t k) { uint16_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint16_t)(s | (uint16_t)((u64)a[i] * k)); return s; }
i64 bh_or_i16_1(const uint16_t *, i64, int16_t);
static u64 c_bh_or_i16_1(const uint16_t *a, i64 n, uint16_t k) { uint16_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint16_t)(s | (uint16_t)((u64)a[i] * k)); return s; }
i64 bh_xor_i16_0(const uint16_t *, i64, int16_t);
static u64 c_bh_xor_i16_0(const uint16_t *a, i64 n, uint16_t k) { uint16_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint16_t)(s ^ (uint16_t)((u64)a[i] * k)); return s; }
i64 bh_xor_i16_1(const uint16_t *, i64, int16_t);
static u64 c_bh_xor_i16_1(const uint16_t *a, i64 n, uint16_t k) { uint16_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint16_t)(s ^ (uint16_t)((u64)a[i] * k)); return s; }
i64 bh_step_i16_0(int16_t);
static u64 c_bh_step_i16_0(uint16_t x) { uint16_t y = (uint16_t)(x - (uint16_t)1ull); uint16_t z = (uint16_t)(y + (uint16_t)1ull), w = (uint16_t)(z - (uint16_t)0ull); uint16_t e = y == (uint16_t)0ull ? w : z, m = y != (uint16_t)0ull ? e : y; return (int16_t)w < (int16_t)(uint16_t)1ull ? m : x; }
i64 bh_step_i16_1(int16_t);
static u64 c_bh_step_i16_1(uint16_t x) { uint16_t y = (uint16_t)(x + (uint16_t)32767ull); uint16_t z = (uint16_t)(y + (uint16_t)32767ull), w = (uint16_t)(z - (uint16_t)32768ull); uint16_t e = y == (uint16_t)32768ull ? w : z, m = y != (uint16_t)32768ull ? e : y; return (int16_t)w < (int16_t)(uint16_t)32767ull ? m : x; }
i64 bh_step_i16_2(int16_t);
static u64 c_bh_step_i16_2(uint16_t x) { uint16_t y = (uint16_t)(x - (uint16_t)32768ull); uint16_t z = (uint16_t)(y + (uint16_t)32768ull), w = (uint16_t)(z - (uint16_t)32767ull); uint16_t e = y == (uint16_t)32767ull ? w : z, m = y != (uint16_t)32767ull ? e : y; return (int16_t)w < (int16_t)(uint16_t)32768ull ? m : x; }
i64 bh_step_i16_3(int16_t);
static u64 c_bh_step_i16_3(uint16_t x) { uint16_t y = (uint16_t)(x + (uint16_t)5ull); uint16_t z = (uint16_t)(y + (uint16_t)5ull), w = (uint16_t)(z - (uint16_t)3ull); uint16_t e = y == (uint16_t)3ull ? w : z, m = y != (uint16_t)3ull ? e : y; return (int16_t)w < (int16_t)(uint16_t)5ull ? m : x; }
i64 bh_add_i32_0(const uint32_t *, i64, int32_t);
static u64 c_bh_add_i32_0(const uint32_t *a, i64 n, uint32_t k) { uint32_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint32_t)(s + (uint32_t)((u64)a[i] * k)); return s; }
i64 bh_add_i32_1(const uint32_t *, i64, int32_t);
static u64 c_bh_add_i32_1(const uint32_t *a, i64 n, uint32_t k) { uint32_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint32_t)(s + (uint32_t)((u64)a[i] * k)); return s; }
i64 bh_sub_i32_0(const uint32_t *, i64, int32_t);
static u64 c_bh_sub_i32_0(const uint32_t *a, i64 n, uint32_t k) { uint32_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint32_t)(s - (uint32_t)((u64)a[i] * k)); return s; }
i64 bh_sub_i32_1(const uint32_t *, i64, int32_t);
static u64 c_bh_sub_i32_1(const uint32_t *a, i64 n, uint32_t k) { uint32_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint32_t)(s - (uint32_t)((u64)a[i] * k)); return s; }
i64 bh_or_i32_0(const uint32_t *, i64, int32_t);
static u64 c_bh_or_i32_0(const uint32_t *a, i64 n, uint32_t k) { uint32_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint32_t)(s | (uint32_t)((u64)a[i] * k)); return s; }
i64 bh_or_i32_1(const uint32_t *, i64, int32_t);
static u64 c_bh_or_i32_1(const uint32_t *a, i64 n, uint32_t k) { uint32_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint32_t)(s | (uint32_t)((u64)a[i] * k)); return s; }
i64 bh_xor_i32_0(const uint32_t *, i64, int32_t);
static u64 c_bh_xor_i32_0(const uint32_t *a, i64 n, uint32_t k) { uint32_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint32_t)(s ^ (uint32_t)((u64)a[i] * k)); return s; }
i64 bh_xor_i32_1(const uint32_t *, i64, int32_t);
static u64 c_bh_xor_i32_1(const uint32_t *a, i64 n, uint32_t k) { uint32_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint32_t)(s ^ (uint32_t)((u64)a[i] * k)); return s; }
i64 bh_step_i32_0(int32_t);
static u64 c_bh_step_i32_0(uint32_t x) { uint32_t y = (uint32_t)(x - (uint32_t)1ull); uint32_t z = (uint32_t)(y + (uint32_t)1ull), w = (uint32_t)(z - (uint32_t)0ull); uint32_t e = y == (uint32_t)0ull ? w : z, m = y != (uint32_t)0ull ? e : y; return (int32_t)w < (int32_t)(uint32_t)1ull ? m : x; }
i64 bh_step_i32_1(int32_t);
static u64 c_bh_step_i32_1(uint32_t x) { uint32_t y = (uint32_t)(x + (uint32_t)2147483647ull); uint32_t z = (uint32_t)(y + (uint32_t)2147483647ull), w = (uint32_t)(z - (uint32_t)2147483648ull); uint32_t e = y == (uint32_t)2147483648ull ? w : z, m = y != (uint32_t)2147483648ull ? e : y; return (int32_t)w < (int32_t)(uint32_t)2147483647ull ? m : x; }
i64 bh_step_i32_2(int32_t);
static u64 c_bh_step_i32_2(uint32_t x) { uint32_t y = (uint32_t)(x - (uint32_t)2147483648ull); uint32_t z = (uint32_t)(y + (uint32_t)2147483648ull), w = (uint32_t)(z - (uint32_t)2147483647ull); uint32_t e = y == (uint32_t)2147483647ull ? w : z, m = y != (uint32_t)2147483647ull ? e : y; return (int32_t)w < (int32_t)(uint32_t)2147483648ull ? m : x; }
i64 bh_step_i32_3(int32_t);
static u64 c_bh_step_i32_3(uint32_t x) { uint32_t y = (uint32_t)(x + (uint32_t)5ull); uint32_t z = (uint32_t)(y + (uint32_t)5ull), w = (uint32_t)(z - (uint32_t)3ull); uint32_t e = y == (uint32_t)3ull ? w : z, m = y != (uint32_t)3ull ? e : y; return (int32_t)w < (int32_t)(uint32_t)5ull ? m : x; }
i64 bh_add_i64_0(const uint64_t *, i64, int64_t);
static u64 c_bh_add_i64_0(const uint64_t *a, i64 n, uint64_t k) { uint64_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint64_t)(s + (uint64_t)((u64)a[i] * k)); return s; }
i64 bh_add_i64_1(const uint64_t *, i64, int64_t);
static u64 c_bh_add_i64_1(const uint64_t *a, i64 n, uint64_t k) { uint64_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint64_t)(s + (uint64_t)((u64)a[i] * k)); return s; }
i64 bh_sub_i64_0(const uint64_t *, i64, int64_t);
static u64 c_bh_sub_i64_0(const uint64_t *a, i64 n, uint64_t k) { uint64_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint64_t)(s - (uint64_t)((u64)a[i] * k)); return s; }
i64 bh_sub_i64_1(const uint64_t *, i64, int64_t);
static u64 c_bh_sub_i64_1(const uint64_t *a, i64 n, uint64_t k) { uint64_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint64_t)(s - (uint64_t)((u64)a[i] * k)); return s; }
i64 bh_or_i64_0(const uint64_t *, i64, int64_t);
static u64 c_bh_or_i64_0(const uint64_t *a, i64 n, uint64_t k) { uint64_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint64_t)(s | (uint64_t)((u64)a[i] * k)); return s; }
i64 bh_or_i64_1(const uint64_t *, i64, int64_t);
static u64 c_bh_or_i64_1(const uint64_t *a, i64 n, uint64_t k) { uint64_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint64_t)(s | (uint64_t)((u64)a[i] * k)); return s; }
i64 bh_xor_i64_0(const uint64_t *, i64, int64_t);
static u64 c_bh_xor_i64_0(const uint64_t *a, i64 n, uint64_t k) { uint64_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) == 1) s = (uint64_t)(s ^ (uint64_t)((u64)a[i] * k)); return s; }
i64 bh_xor_i64_1(const uint64_t *, i64, int64_t);
static u64 c_bh_xor_i64_1(const uint64_t *a, i64 n, uint64_t k) { uint64_t s = 7; for (i64 i = 0; i < n; i++) if ((a[i] & 3) != 1) s = (uint64_t)(s ^ (uint64_t)((u64)a[i] * k)); return s; }
i64 bh_step_i64_0(int64_t);
static u64 c_bh_step_i64_0(uint64_t x) { uint64_t y = (uint64_t)(x - (uint64_t)1ull); uint64_t z = (uint64_t)(y + (uint64_t)1ull), w = (uint64_t)(z - (uint64_t)0ull); uint64_t e = y == (uint64_t)0ull ? w : z, m = y != (uint64_t)0ull ? e : y; return (int64_t)w < (int64_t)(uint64_t)1ull ? m : x; }
i64 bh_step_i64_1(int64_t);
static u64 c_bh_step_i64_1(uint64_t x) { uint64_t y = (uint64_t)(x + (uint64_t)9223372036854775807ull); uint64_t z = (uint64_t)(y + (uint64_t)9223372036854775807ull), w = (uint64_t)(z - (uint64_t)9223372036854775808ull); uint64_t e = y == (uint64_t)9223372036854775808ull ? w : z, m = y != (uint64_t)9223372036854775808ull ? e : y; return (int64_t)w < (int64_t)(uint64_t)9223372036854775807ull ? m : x; }
i64 bh_step_i64_2(int64_t);
static u64 c_bh_step_i64_2(uint64_t x) { uint64_t y = (uint64_t)(x - (uint64_t)9223372036854775808ull); uint64_t z = (uint64_t)(y + (uint64_t)9223372036854775808ull), w = (uint64_t)(z - (uint64_t)9223372036854775807ull); uint64_t e = y == (uint64_t)9223372036854775807ull ? w : z, m = y != (uint64_t)9223372036854775807ull ? e : y; return (int64_t)w < (int64_t)(uint64_t)9223372036854775808ull ? m : x; }
i64 bh_step_i64_3(int64_t);
static u64 c_bh_step_i64_3(uint64_t x) { uint64_t y = (uint64_t)(x + (uint64_t)5ull); uint64_t z = (uint64_t)(y + (uint64_t)5ull), w = (uint64_t)(z - (uint64_t)3ull); uint64_t e = y == (uint64_t)3ull ? w : z, m = y != (uint64_t)3ull ? e : y; return (int64_t)w < (int64_t)(uint64_t)5ull ? m : x; }

int main(void) {
    static const char digits[] = "0123456789abcdefABCDEF @G`g/:~";
    for (int round = 0; round < 6; round++) {
        u64 raw[40];
        for (int i = 0; i < 40; i++) raw[i] = rnd();
        uint8_t s[64], got[64], want[64];
        for (int i = 0; i < 64; i++) s[i] = round % 2 ? (uint8_t)rnd() : (uint8_t)digits[rnd() % (sizeof digits - 1)];
        for (i64 n = 0; n <= 40; n++) {
            u64 bad = 0;
            memset(got, 0, 64); memset(want, 0, 64);
            for (i64 i = 0; i < n; i++) {
                int h = digit(s[i]), l = digit(s[i + 1]);
                bad += h < 0 || l < 0;
                want[i] = (uint8_t)((unsigned)h << 4 | (unsigned)l);
            }
            eq("bh_hex", n, (u64)bh_hex(s, got, n), bad);
            eq("bh_hex bytes", n, (u64)memcmp(got, want, 64), 0);
            { uint8_t t[40]; memcpy(t, raw, sizeof t); uint8_t k = (uint8_t)rnd(); eq("bh_add_i8_0", n, (u64)bh_add_i8_0(t, n, (int8_t)k), c_bh_add_i8_0(t, n, k)); }
            { uint8_t t[40]; memcpy(t, raw, sizeof t); uint8_t k = (uint8_t)rnd(); eq("bh_add_i8_1", n, (u64)bh_add_i8_1(t, n, (int8_t)k), c_bh_add_i8_1(t, n, k)); }
            { uint8_t t[40]; memcpy(t, raw, sizeof t); uint8_t k = (uint8_t)rnd(); eq("bh_sub_i8_0", n, (u64)bh_sub_i8_0(t, n, (int8_t)k), c_bh_sub_i8_0(t, n, k)); }
            { uint8_t t[40]; memcpy(t, raw, sizeof t); uint8_t k = (uint8_t)rnd(); eq("bh_sub_i8_1", n, (u64)bh_sub_i8_1(t, n, (int8_t)k), c_bh_sub_i8_1(t, n, k)); }
            { uint8_t t[40]; memcpy(t, raw, sizeof t); uint8_t k = (uint8_t)rnd(); eq("bh_or_i8_0", n, (u64)bh_or_i8_0(t, n, (int8_t)k), c_bh_or_i8_0(t, n, k)); }
            { uint8_t t[40]; memcpy(t, raw, sizeof t); uint8_t k = (uint8_t)rnd(); eq("bh_or_i8_1", n, (u64)bh_or_i8_1(t, n, (int8_t)k), c_bh_or_i8_1(t, n, k)); }
            { uint8_t t[40]; memcpy(t, raw, sizeof t); uint8_t k = (uint8_t)rnd(); eq("bh_xor_i8_0", n, (u64)bh_xor_i8_0(t, n, (int8_t)k), c_bh_xor_i8_0(t, n, k)); }
            { uint8_t t[40]; memcpy(t, raw, sizeof t); uint8_t k = (uint8_t)rnd(); eq("bh_xor_i8_1", n, (u64)bh_xor_i8_1(t, n, (int8_t)k), c_bh_xor_i8_1(t, n, k)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint8_t x = (uint8_t)((q == 0 ? 0 : q == 1 ? (uint8_t)0ull : q == 2 ? (uint8_t)1ull : q == 3 ? (u64)(uint8_t)1ull + (uint8_t)0ull : (u64)(uint8_t)0ull - (uint8_t)1ull) + (u64)d); if (n == 0) eq("bh_step_i8_0", d, (u64)bh_step_i8_0((int8_t)x), c_bh_step_i8_0(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint8_t x = (uint8_t)((q == 0 ? 0 : q == 1 ? (uint8_t)128ull : q == 2 ? (uint8_t)127ull : q == 3 ? (u64)(uint8_t)127ull + (uint8_t)128ull : (u64)(uint8_t)128ull - (uint8_t)127ull) + (u64)d); if (n == 0) eq("bh_step_i8_1", d, (u64)bh_step_i8_1((int8_t)x), c_bh_step_i8_1(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint8_t x = (uint8_t)((q == 0 ? 0 : q == 1 ? (uint8_t)127ull : q == 2 ? (uint8_t)128ull : q == 3 ? (u64)(uint8_t)128ull + (uint8_t)127ull : (u64)(uint8_t)127ull - (uint8_t)128ull) + (u64)d); if (n == 0) eq("bh_step_i8_2", d, (u64)bh_step_i8_2((int8_t)x), c_bh_step_i8_2(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint8_t x = (uint8_t)((q == 0 ? 0 : q == 1 ? (uint8_t)3ull : q == 2 ? (uint8_t)5ull : q == 3 ? (u64)(uint8_t)5ull + (uint8_t)3ull : (u64)(uint8_t)3ull - (uint8_t)5ull) + (u64)d); if (n == 0) eq("bh_step_i8_3", d, (u64)bh_step_i8_3((int8_t)x), c_bh_step_i8_3(x)); }
            { uint16_t t[40]; memcpy(t, raw, sizeof t); uint16_t k = (uint16_t)rnd(); eq("bh_add_i16_0", n, (u64)bh_add_i16_0(t, n, (int16_t)k), c_bh_add_i16_0(t, n, k)); }
            { uint16_t t[40]; memcpy(t, raw, sizeof t); uint16_t k = (uint16_t)rnd(); eq("bh_add_i16_1", n, (u64)bh_add_i16_1(t, n, (int16_t)k), c_bh_add_i16_1(t, n, k)); }
            { uint16_t t[40]; memcpy(t, raw, sizeof t); uint16_t k = (uint16_t)rnd(); eq("bh_sub_i16_0", n, (u64)bh_sub_i16_0(t, n, (int16_t)k), c_bh_sub_i16_0(t, n, k)); }
            { uint16_t t[40]; memcpy(t, raw, sizeof t); uint16_t k = (uint16_t)rnd(); eq("bh_sub_i16_1", n, (u64)bh_sub_i16_1(t, n, (int16_t)k), c_bh_sub_i16_1(t, n, k)); }
            { uint16_t t[40]; memcpy(t, raw, sizeof t); uint16_t k = (uint16_t)rnd(); eq("bh_or_i16_0", n, (u64)bh_or_i16_0(t, n, (int16_t)k), c_bh_or_i16_0(t, n, k)); }
            { uint16_t t[40]; memcpy(t, raw, sizeof t); uint16_t k = (uint16_t)rnd(); eq("bh_or_i16_1", n, (u64)bh_or_i16_1(t, n, (int16_t)k), c_bh_or_i16_1(t, n, k)); }
            { uint16_t t[40]; memcpy(t, raw, sizeof t); uint16_t k = (uint16_t)rnd(); eq("bh_xor_i16_0", n, (u64)bh_xor_i16_0(t, n, (int16_t)k), c_bh_xor_i16_0(t, n, k)); }
            { uint16_t t[40]; memcpy(t, raw, sizeof t); uint16_t k = (uint16_t)rnd(); eq("bh_xor_i16_1", n, (u64)bh_xor_i16_1(t, n, (int16_t)k), c_bh_xor_i16_1(t, n, k)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint16_t x = (uint16_t)((q == 0 ? 0 : q == 1 ? (uint16_t)0ull : q == 2 ? (uint16_t)1ull : q == 3 ? (u64)(uint16_t)1ull + (uint16_t)0ull : (u64)(uint16_t)0ull - (uint16_t)1ull) + (u64)d); if (n == 0) eq("bh_step_i16_0", d, (u64)bh_step_i16_0((int16_t)x), c_bh_step_i16_0(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint16_t x = (uint16_t)((q == 0 ? 0 : q == 1 ? (uint16_t)32768ull : q == 2 ? (uint16_t)32767ull : q == 3 ? (u64)(uint16_t)32767ull + (uint16_t)32768ull : (u64)(uint16_t)32768ull - (uint16_t)32767ull) + (u64)d); if (n == 0) eq("bh_step_i16_1", d, (u64)bh_step_i16_1((int16_t)x), c_bh_step_i16_1(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint16_t x = (uint16_t)((q == 0 ? 0 : q == 1 ? (uint16_t)32767ull : q == 2 ? (uint16_t)32768ull : q == 3 ? (u64)(uint16_t)32768ull + (uint16_t)32767ull : (u64)(uint16_t)32767ull - (uint16_t)32768ull) + (u64)d); if (n == 0) eq("bh_step_i16_2", d, (u64)bh_step_i16_2((int16_t)x), c_bh_step_i16_2(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint16_t x = (uint16_t)((q == 0 ? 0 : q == 1 ? (uint16_t)3ull : q == 2 ? (uint16_t)5ull : q == 3 ? (u64)(uint16_t)5ull + (uint16_t)3ull : (u64)(uint16_t)3ull - (uint16_t)5ull) + (u64)d); if (n == 0) eq("bh_step_i16_3", d, (u64)bh_step_i16_3((int16_t)x), c_bh_step_i16_3(x)); }
            { uint32_t t[40]; memcpy(t, raw, sizeof t); uint32_t k = (uint32_t)rnd(); eq("bh_add_i32_0", n, (u64)bh_add_i32_0(t, n, (int32_t)k), c_bh_add_i32_0(t, n, k)); }
            { uint32_t t[40]; memcpy(t, raw, sizeof t); uint32_t k = (uint32_t)rnd(); eq("bh_add_i32_1", n, (u64)bh_add_i32_1(t, n, (int32_t)k), c_bh_add_i32_1(t, n, k)); }
            { uint32_t t[40]; memcpy(t, raw, sizeof t); uint32_t k = (uint32_t)rnd(); eq("bh_sub_i32_0", n, (u64)bh_sub_i32_0(t, n, (int32_t)k), c_bh_sub_i32_0(t, n, k)); }
            { uint32_t t[40]; memcpy(t, raw, sizeof t); uint32_t k = (uint32_t)rnd(); eq("bh_sub_i32_1", n, (u64)bh_sub_i32_1(t, n, (int32_t)k), c_bh_sub_i32_1(t, n, k)); }
            { uint32_t t[40]; memcpy(t, raw, sizeof t); uint32_t k = (uint32_t)rnd(); eq("bh_or_i32_0", n, (u64)bh_or_i32_0(t, n, (int32_t)k), c_bh_or_i32_0(t, n, k)); }
            { uint32_t t[40]; memcpy(t, raw, sizeof t); uint32_t k = (uint32_t)rnd(); eq("bh_or_i32_1", n, (u64)bh_or_i32_1(t, n, (int32_t)k), c_bh_or_i32_1(t, n, k)); }
            { uint32_t t[40]; memcpy(t, raw, sizeof t); uint32_t k = (uint32_t)rnd(); eq("bh_xor_i32_0", n, (u64)bh_xor_i32_0(t, n, (int32_t)k), c_bh_xor_i32_0(t, n, k)); }
            { uint32_t t[40]; memcpy(t, raw, sizeof t); uint32_t k = (uint32_t)rnd(); eq("bh_xor_i32_1", n, (u64)bh_xor_i32_1(t, n, (int32_t)k), c_bh_xor_i32_1(t, n, k)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint32_t x = (uint32_t)((q == 0 ? 0 : q == 1 ? (uint32_t)0ull : q == 2 ? (uint32_t)1ull : q == 3 ? (u64)(uint32_t)1ull + (uint32_t)0ull : (u64)(uint32_t)0ull - (uint32_t)1ull) + (u64)d); if (n == 0) eq("bh_step_i32_0", d, (u64)bh_step_i32_0((int32_t)x), c_bh_step_i32_0(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint32_t x = (uint32_t)((q == 0 ? 0 : q == 1 ? (uint32_t)2147483648ull : q == 2 ? (uint32_t)2147483647ull : q == 3 ? (u64)(uint32_t)2147483647ull + (uint32_t)2147483648ull : (u64)(uint32_t)2147483648ull - (uint32_t)2147483647ull) + (u64)d); if (n == 0) eq("bh_step_i32_1", d, (u64)bh_step_i32_1((int32_t)x), c_bh_step_i32_1(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint32_t x = (uint32_t)((q == 0 ? 0 : q == 1 ? (uint32_t)2147483647ull : q == 2 ? (uint32_t)2147483648ull : q == 3 ? (u64)(uint32_t)2147483648ull + (uint32_t)2147483647ull : (u64)(uint32_t)2147483647ull - (uint32_t)2147483648ull) + (u64)d); if (n == 0) eq("bh_step_i32_2", d, (u64)bh_step_i32_2((int32_t)x), c_bh_step_i32_2(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint32_t x = (uint32_t)((q == 0 ? 0 : q == 1 ? (uint32_t)3ull : q == 2 ? (uint32_t)5ull : q == 3 ? (u64)(uint32_t)5ull + (uint32_t)3ull : (u64)(uint32_t)3ull - (uint32_t)5ull) + (u64)d); if (n == 0) eq("bh_step_i32_3", d, (u64)bh_step_i32_3((int32_t)x), c_bh_step_i32_3(x)); }
            { uint64_t t[40]; memcpy(t, raw, sizeof t); uint64_t k = (uint64_t)rnd(); eq("bh_add_i64_0", n, (u64)bh_add_i64_0(t, n, (int64_t)k), c_bh_add_i64_0(t, n, k)); }
            { uint64_t t[40]; memcpy(t, raw, sizeof t); uint64_t k = (uint64_t)rnd(); eq("bh_add_i64_1", n, (u64)bh_add_i64_1(t, n, (int64_t)k), c_bh_add_i64_1(t, n, k)); }
            { uint64_t t[40]; memcpy(t, raw, sizeof t); uint64_t k = (uint64_t)rnd(); eq("bh_sub_i64_0", n, (u64)bh_sub_i64_0(t, n, (int64_t)k), c_bh_sub_i64_0(t, n, k)); }
            { uint64_t t[40]; memcpy(t, raw, sizeof t); uint64_t k = (uint64_t)rnd(); eq("bh_sub_i64_1", n, (u64)bh_sub_i64_1(t, n, (int64_t)k), c_bh_sub_i64_1(t, n, k)); }
            { uint64_t t[40]; memcpy(t, raw, sizeof t); uint64_t k = (uint64_t)rnd(); eq("bh_or_i64_0", n, (u64)bh_or_i64_0(t, n, (int64_t)k), c_bh_or_i64_0(t, n, k)); }
            { uint64_t t[40]; memcpy(t, raw, sizeof t); uint64_t k = (uint64_t)rnd(); eq("bh_or_i64_1", n, (u64)bh_or_i64_1(t, n, (int64_t)k), c_bh_or_i64_1(t, n, k)); }
            { uint64_t t[40]; memcpy(t, raw, sizeof t); uint64_t k = (uint64_t)rnd(); eq("bh_xor_i64_0", n, (u64)bh_xor_i64_0(t, n, (int64_t)k), c_bh_xor_i64_0(t, n, k)); }
            { uint64_t t[40]; memcpy(t, raw, sizeof t); uint64_t k = (uint64_t)rnd(); eq("bh_xor_i64_1", n, (u64)bh_xor_i64_1(t, n, (int64_t)k), c_bh_xor_i64_1(t, n, k)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint64_t x = (uint64_t)((q == 0 ? 0 : q == 1 ? (uint64_t)0ull : q == 2 ? (uint64_t)1ull : q == 3 ? (u64)(uint64_t)1ull + (uint64_t)0ull : (u64)(uint64_t)0ull - (uint64_t)1ull) + (u64)d); if (n == 0) eq("bh_step_i64_0", d, (u64)bh_step_i64_0((int64_t)x), c_bh_step_i64_0(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint64_t x = (uint64_t)((q == 0 ? 0 : q == 1 ? (uint64_t)9223372036854775808ull : q == 2 ? (uint64_t)9223372036854775807ull : q == 3 ? (u64)(uint64_t)9223372036854775807ull + (uint64_t)9223372036854775808ull : (u64)(uint64_t)9223372036854775808ull - (uint64_t)9223372036854775807ull) + (u64)d); if (n == 0) eq("bh_step_i64_1", d, (u64)bh_step_i64_1((int64_t)x), c_bh_step_i64_1(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint64_t x = (uint64_t)((q == 0 ? 0 : q == 1 ? (uint64_t)9223372036854775807ull : q == 2 ? (uint64_t)9223372036854775808ull : q == 3 ? (u64)(uint64_t)9223372036854775808ull + (uint64_t)9223372036854775807ull : (u64)(uint64_t)9223372036854775807ull - (uint64_t)9223372036854775808ull) + (u64)d); if (n == 0) eq("bh_step_i64_2", d, (u64)bh_step_i64_2((int64_t)x), c_bh_step_i64_2(x)); }
            for (int d = -3; d <= 3; d++) for (int q = 0; q < 5; q++) { uint64_t x = (uint64_t)((q == 0 ? 0 : q == 1 ? (uint64_t)3ull : q == 2 ? (uint64_t)5ull : q == 3 ? (u64)(uint64_t)5ull + (uint64_t)3ull : (u64)(uint64_t)3ull - (uint64_t)5ull) + (u64)d); if (n == 0) eq("bh_step_i64_3", d, (u64)bh_step_i64_3((int64_t)x), c_bh_step_i64_3(x)); }
        }
    }
    printf("branch_shape: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
