/* P6.R6 oracle for tests/fixtures/div_facts.hir: quotient and remainder of one divide in every width,
 * divisions whose checks are proven unnecessary, and 32-bit divides of 64-bit numbers. C division is
 * the reference; inputs that would trap are left out (int_edge covers the traps).
 * Build: cc -std=c11 -O0 div_facts_driver.c div_facts.o. Exit 0 = all passed. */
#include <stdint.h>
#include <stdio.h>

typedef int64_t i64;
typedef uint64_t u64;
void df_u8_any_0(uint8_t, uint8_t, i64 *);
void df_u8_any_1(uint8_t, uint8_t, i64 *);
void df_u8_odd_0(uint8_t, uint8_t, i64 *);
void df_u8_odd_1(uint8_t, uint8_t, i64 *);
void df_u8_small_0(uint8_t, uint8_t, i64 *);
void df_u8_small_1(uint8_t, uint8_t, i64 *);
void df_s8_any_0(int8_t, int8_t, i64 *);
void df_s8_any_1(int8_t, int8_t, i64 *);
void df_s8_odd_0(int8_t, int8_t, i64 *);
void df_s8_odd_1(int8_t, int8_t, i64 *);
void df_s8_small_0(int8_t, int8_t, i64 *);
void df_s8_small_1(int8_t, int8_t, i64 *);
void df_u16_any_0(uint16_t, uint16_t, i64 *);
void df_u16_any_1(uint16_t, uint16_t, i64 *);
void df_u16_odd_0(uint16_t, uint16_t, i64 *);
void df_u16_odd_1(uint16_t, uint16_t, i64 *);
void df_u16_small_0(uint16_t, uint16_t, i64 *);
void df_u16_small_1(uint16_t, uint16_t, i64 *);
void df_s16_any_0(int16_t, int16_t, i64 *);
void df_s16_any_1(int16_t, int16_t, i64 *);
void df_s16_odd_0(int16_t, int16_t, i64 *);
void df_s16_odd_1(int16_t, int16_t, i64 *);
void df_s16_small_0(int16_t, int16_t, i64 *);
void df_s16_small_1(int16_t, int16_t, i64 *);
void df_u32_any_0(uint32_t, uint32_t, i64 *);
void df_u32_any_1(uint32_t, uint32_t, i64 *);
void df_u32_odd_0(uint32_t, uint32_t, i64 *);
void df_u32_odd_1(uint32_t, uint32_t, i64 *);
void df_u32_small_0(uint32_t, uint32_t, i64 *);
void df_u32_small_1(uint32_t, uint32_t, i64 *);
void df_s32_any_0(int32_t, int32_t, i64 *);
void df_s32_any_1(int32_t, int32_t, i64 *);
void df_s32_odd_0(int32_t, int32_t, i64 *);
void df_s32_odd_1(int32_t, int32_t, i64 *);
void df_s32_small_0(int32_t, int32_t, i64 *);
void df_s32_small_1(int32_t, int32_t, i64 *);
void df_u64_any_0(uint64_t, uint64_t, i64 *);
void df_u64_any_1(uint64_t, uint64_t, i64 *);
void df_u64_odd_0(uint64_t, uint64_t, i64 *);
void df_u64_odd_1(uint64_t, uint64_t, i64 *);
void df_u64_small_0(uint64_t, uint64_t, i64 *);
void df_u64_small_1(uint64_t, uint64_t, i64 *);
void df_s64_any_0(int64_t, int64_t, i64 *);
void df_s64_any_1(int64_t, int64_t, i64 *);
void df_s64_odd_0(int64_t, int64_t, i64 *);
void df_s64_odd_1(int64_t, int64_t, i64 *);
void df_s64_small_0(int64_t, int64_t, i64 *);
void df_s64_small_1(int64_t, int64_t, i64 *);
i64 df_gcd32(i64, i64);
i64 df_gcd64(i64, i64);
i64 df_33(i64, i64);
i64 df_pressure(const i64 *);
i64 df_cmp_u8(uint8_t, uint8_t, uint8_t, uint8_t);
i64 df_cmp_s8(int8_t, int8_t, int8_t, int8_t);
i64 df_cmp_u16(uint16_t, uint16_t, uint16_t, uint16_t);
i64 df_cmp_s16(int16_t, int16_t, int16_t, int16_t);

static long checks, fails;
static void eq(const char *name, u64 x, u64 y, u64 got, u64 want) {
    checks++;
    if (got != want && fails++ < 20)
        printf("FAIL %s(%llx, %llx): got %llx want %llx\n", name, (unsigned long long)x, (unsigned long long)y, (unsigned long long)got, (unsigned long long)want);
}
static const u64 V[] = {0, 1, 2, 3, 7, 10, 31, 127, 128, 129, 255, 256, 32767, 32768, 65535, 65536, 0x7fffffff, 0x80000000u, 0xffffffffu,
    0x100000000u, 0x1ffffffffu, 0x7fffffffffffffffu, 0x8000000000000000u, 0x8000000000000001u, 0xffffffffffffff80u, 0xffffffffffff8000u,
    0xffffffff80000000u, 0xffffffffffffffffu, 0xfffffffffffffffeu, 0x123456789abcdef1u, 0xfedcba9876543210u, 1000000007u};
enum { NV = sizeof V / sizeof *V };
#define T(fn, ct, wt, MIN, SG, DIV) { ct a = (ct)x, y1 = (ct)y; ct d = DIV; i64 o[2] = {0, 0}; \
    if (d != 0 && !(SG && a == MIN && d == (ct)-1)) { fn(a, y1, o); eq(#fn " q", x, y, (u64)o[0], (u64)(wt)(ct)(a / d)); eq(#fn " r", x, y, (u64)o[1], (u64)(wt)(ct)(a % d)); } }
static u64 gcd(u64 a, u64 b) { while (b) { u64 t = a % b; a = b; b = t; } return a; }

int main(void) {
    for (int i = 0; i < NV; i++) for (int j = 0; j < NV; j++) {
        u64 x = V[i], y = V[j];
        T(df_u8_any_0, uint8_t, u64, 0, 0, y1)
        T(df_u8_any_1, uint8_t, u64, 0, 0, y1)
        T(df_u8_odd_0, uint8_t, u64, 0, 0, (uint8_t)(y1 | 1))
        T(df_u8_odd_1, uint8_t, u64, 0, 0, (uint8_t)(y1 | 1))
        T(df_u8_small_0, uint8_t, u64, 0, 0, (uint8_t)((y1 & 31) + 1))
        T(df_u8_small_1, uint8_t, u64, 0, 0, (uint8_t)((y1 & 31) + 1))
        T(df_s8_any_0, int8_t, i64, INT8_MIN, 1, y1)
        T(df_s8_any_1, int8_t, i64, INT8_MIN, 1, y1)
        T(df_s8_odd_0, int8_t, i64, INT8_MIN, 1, (int8_t)(y1 | 1))
        T(df_s8_odd_1, int8_t, i64, INT8_MIN, 1, (int8_t)(y1 | 1))
        T(df_s8_small_0, int8_t, i64, INT8_MIN, 1, (int8_t)((y1 & 31) + 1))
        T(df_s8_small_1, int8_t, i64, INT8_MIN, 1, (int8_t)((y1 & 31) + 1))
        T(df_u16_any_0, uint16_t, u64, 0, 0, y1)
        T(df_u16_any_1, uint16_t, u64, 0, 0, y1)
        T(df_u16_odd_0, uint16_t, u64, 0, 0, (uint16_t)(y1 | 1))
        T(df_u16_odd_1, uint16_t, u64, 0, 0, (uint16_t)(y1 | 1))
        T(df_u16_small_0, uint16_t, u64, 0, 0, (uint16_t)((y1 & 31) + 1))
        T(df_u16_small_1, uint16_t, u64, 0, 0, (uint16_t)((y1 & 31) + 1))
        T(df_s16_any_0, int16_t, i64, INT16_MIN, 1, y1)
        T(df_s16_any_1, int16_t, i64, INT16_MIN, 1, y1)
        T(df_s16_odd_0, int16_t, i64, INT16_MIN, 1, (int16_t)(y1 | 1))
        T(df_s16_odd_1, int16_t, i64, INT16_MIN, 1, (int16_t)(y1 | 1))
        T(df_s16_small_0, int16_t, i64, INT16_MIN, 1, (int16_t)((y1 & 31) + 1))
        T(df_s16_small_1, int16_t, i64, INT16_MIN, 1, (int16_t)((y1 & 31) + 1))
        T(df_u32_any_0, uint32_t, u64, 0, 0, y1)
        T(df_u32_any_1, uint32_t, u64, 0, 0, y1)
        T(df_u32_odd_0, uint32_t, u64, 0, 0, (uint32_t)(y1 | 1))
        T(df_u32_odd_1, uint32_t, u64, 0, 0, (uint32_t)(y1 | 1))
        T(df_u32_small_0, uint32_t, u64, 0, 0, (uint32_t)((y1 & 31) + 1))
        T(df_u32_small_1, uint32_t, u64, 0, 0, (uint32_t)((y1 & 31) + 1))
        T(df_s32_any_0, int32_t, i64, INT32_MIN, 1, y1)
        T(df_s32_any_1, int32_t, i64, INT32_MIN, 1, y1)
        T(df_s32_odd_0, int32_t, i64, INT32_MIN, 1, (int32_t)(y1 | 1))
        T(df_s32_odd_1, int32_t, i64, INT32_MIN, 1, (int32_t)(y1 | 1))
        T(df_s32_small_0, int32_t, i64, INT32_MIN, 1, (int32_t)((y1 & 31) + 1))
        T(df_s32_small_1, int32_t, i64, INT32_MIN, 1, (int32_t)((y1 & 31) + 1))
        T(df_u64_any_0, uint64_t, u64, 0, 0, y1)
        T(df_u64_any_1, uint64_t, u64, 0, 0, y1)
        T(df_u64_odd_0, uint64_t, u64, 0, 0, (uint64_t)(y1 | 1))
        T(df_u64_odd_1, uint64_t, u64, 0, 0, (uint64_t)(y1 | 1))
        T(df_u64_small_0, uint64_t, u64, 0, 0, (uint64_t)((y1 & 31) + 1))
        T(df_u64_small_1, uint64_t, u64, 0, 0, (uint64_t)((y1 & 31) + 1))
        T(df_s64_any_0, int64_t, i64, INT64_MIN, 1, y1)
        T(df_s64_any_1, int64_t, i64, INT64_MIN, 1, y1)
        T(df_s64_odd_0, int64_t, i64, INT64_MIN, 1, (int64_t)(y1 | 1))
        T(df_s64_odd_1, int64_t, i64, INT64_MIN, 1, (int64_t)(y1 | 1))
        T(df_s64_small_0, int64_t, i64, INT64_MIN, 1, (int64_t)((y1 & 31) + 1))
        T(df_s64_small_1, int64_t, i64, INT64_MIN, 1, (int64_t)((y1 & 31) + 1))
        if ((uint8_t)y != 0 && !(0 && (uint8_t)x == 0 && (uint8_t)y == (uint8_t)-1))
            eq("df_cmp_u8", x, y, (u64)df_cmp_u8((uint8_t)x, (uint8_t)y, (uint8_t)((uint8_t)x / (uint8_t)y), (uint8_t)((uint8_t)x % (uint8_t)y)), 3);
        if ((int8_t)y != 0 && !(1 && (int8_t)x == INT8_MIN && (int8_t)y == (int8_t)-1))
            eq("df_cmp_s8", x, y, (u64)df_cmp_s8((int8_t)x, (int8_t)y, (int8_t)((int8_t)x / (int8_t)y), (int8_t)((int8_t)x % (int8_t)y)), 3);
        if ((uint16_t)y != 0 && !(0 && (uint16_t)x == 0 && (uint16_t)y == (uint16_t)-1))
            eq("df_cmp_u16", x, y, (u64)df_cmp_u16((uint16_t)x, (uint16_t)y, (uint16_t)((uint16_t)x / (uint16_t)y), (uint16_t)((uint16_t)x % (uint16_t)y)), 3);
        if ((int16_t)y != 0 && !(1 && (int16_t)x == INT16_MIN && (int16_t)y == (int16_t)-1))
            eq("df_cmp_s16", x, y, (u64)df_cmp_s16((int16_t)x, (int16_t)y, (int16_t)((int16_t)x / (int16_t)y), (int16_t)((int16_t)x % (int16_t)y)), 3);
        eq("df_gcd32", x, y, (u64)df_gcd32((i64)x, (i64)y), gcd(x & 0xffffffffu, y >> 32));
        eq("df_gcd64", x, y, (u64)df_gcd64((i64)x, (i64)y), gcd(x, y));
        u64 a = x & 0x1ffffffffu, b = y >> 31 | 1;
        eq("df_33", x, y, (u64)df_33((i64)x, (i64)y), (a / b * 1000003u) ^ (a % b));
    }
    for (u64 r = 1; r < 200; r++) {
        i64 v[14];
        u64 s;
        for (int k = 0; k < 14; k++) v[k] = (i64)((r * 14 + (u64)k) * 0x9e3779b97f4a7c15u >> (k * 7 % 40));
        s = (u64)(v[0] / (v[5] | 1));
        for (int k = 0; k < 14; k++) {
            i64 d = v[(k + 5) % 14] | 1;
            if (k) s = s * 31 + (u64)(v[k] / d);
            s = s * 31 + (u64)(v[k] % d);
        }
        for (int k = 0; k < 14; k++) s = s * 31 ^ (u64)v[k];
        eq("df_pressure", r, 0, (u64)df_pressure(v), s);
    }
    printf("div_facts: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
