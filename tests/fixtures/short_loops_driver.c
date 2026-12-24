/* P6.R11: C oracle of short_loops.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
static unsigned long checks, fails;
#define CHECK(a, b) do { checks++; if ((a) != (b) && fails++ < 20) printf("FAIL %s:%d\n", __func__, __LINE__); } while (0)
static uint64_t state = 88172645463325252ull;
static uint64_t rnd(void) { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state; }
uint8_t s_shl_8_0(uint8_t, uint8_t);
uint8_t s_shl_8_1(uint8_t, uint8_t);
uint8_t s_shl_8_2(uint8_t, uint8_t);
uint8_t s_shl_8_3(uint8_t, uint8_t);
uint8_t s_lshr_8_0(uint8_t, uint8_t);
uint8_t s_lshr_8_1(uint8_t, uint8_t);
uint8_t s_lshr_8_2(uint8_t, uint8_t);
uint8_t s_lshr_8_3(uint8_t, uint8_t);
uint8_t s_ashr_8_0(uint8_t, uint8_t);
uint8_t s_ashr_8_1(uint8_t, uint8_t);
uint8_t s_ashr_8_2(uint8_t, uint8_t);
uint8_t s_ashr_8_3(uint8_t, uint8_t);
uint8_t one_8(uint8_t);
uint16_t s_shl_16_0(uint16_t, uint16_t);
uint16_t s_shl_16_1(uint16_t, uint16_t);
uint16_t s_shl_16_2(uint16_t, uint16_t);
uint16_t s_shl_16_3(uint16_t, uint16_t);
uint16_t s_lshr_16_0(uint16_t, uint16_t);
uint16_t s_lshr_16_1(uint16_t, uint16_t);
uint16_t s_lshr_16_2(uint16_t, uint16_t);
uint16_t s_lshr_16_3(uint16_t, uint16_t);
uint16_t s_ashr_16_0(uint16_t, uint16_t);
uint16_t s_ashr_16_1(uint16_t, uint16_t);
uint16_t s_ashr_16_2(uint16_t, uint16_t);
uint16_t s_ashr_16_3(uint16_t, uint16_t);
uint16_t one_16(uint16_t);
uint32_t s_shl_32_0(uint32_t, uint32_t);
uint32_t s_shl_32_1(uint32_t, uint32_t);
uint32_t s_shl_32_2(uint32_t, uint32_t);
uint32_t s_shl_32_3(uint32_t, uint32_t);
uint32_t s_lshr_32_0(uint32_t, uint32_t);
uint32_t s_lshr_32_1(uint32_t, uint32_t);
uint32_t s_lshr_32_2(uint32_t, uint32_t);
uint32_t s_lshr_32_3(uint32_t, uint32_t);
uint32_t s_ashr_32_0(uint32_t, uint32_t);
uint32_t s_ashr_32_1(uint32_t, uint32_t);
uint32_t s_ashr_32_2(uint32_t, uint32_t);
uint32_t s_ashr_32_3(uint32_t, uint32_t);
uint32_t one_32(uint32_t);
uint64_t s_shl_64_0(uint64_t, uint64_t);
uint64_t s_shl_64_1(uint64_t, uint64_t);
uint64_t s_shl_64_2(uint64_t, uint64_t);
uint64_t s_shl_64_3(uint64_t, uint64_t);
uint64_t s_lshr_64_0(uint64_t, uint64_t);
uint64_t s_lshr_64_1(uint64_t, uint64_t);
uint64_t s_lshr_64_2(uint64_t, uint64_t);
uint64_t s_lshr_64_3(uint64_t, uint64_t);
uint64_t s_ashr_64_0(uint64_t, uint64_t);
uint64_t s_ashr_64_1(uint64_t, uint64_t);
uint64_t s_ashr_64_2(uint64_t, uint64_t);
uint64_t s_ashr_64_3(uint64_t, uint64_t);
uint64_t one_64(uint64_t);
uint8_t muls_8(uint8_t);
static const int64_t cs_8[] = {(int64_t)1ll, (int64_t)2ll, (int64_t)3ll, (int64_t)4ll, (int64_t)5ll, (int64_t)7ll, (int64_t)9ll, (int64_t)13ll, (int64_t)64ll, (int64_t)100ll, (int64_t)127ll, (int64_t)-1ll, (int64_t)-2ll, (int64_t)-3ll, (int64_t)-5ll, (int64_t)-128ll};
uint8_t range_8_0(uint8_t);
uint8_t range_8_1(uint8_t);
uint16_t muls_16(uint16_t);
static const int64_t cs_16[] = {(int64_t)1ll, (int64_t)2ll, (int64_t)3ll, (int64_t)4ll, (int64_t)5ll, (int64_t)7ll, (int64_t)9ll, (int64_t)13ll, (int64_t)64ll, (int64_t)100ll, (int64_t)127ll, (int64_t)128ll, (int64_t)129ll, (int64_t)1000ll, (int64_t)32767ll, (int64_t)-1ll, (int64_t)-2ll, (int64_t)-3ll, (int64_t)-5ll, (int64_t)-128ll, (int64_t)-129ll};
uint16_t range_16_0(uint16_t);
uint16_t range_16_1(uint16_t);
uint32_t muls_32(uint32_t);
static const int64_t cs_32[] = {(int64_t)1ll, (int64_t)2ll, (int64_t)3ll, (int64_t)4ll, (int64_t)5ll, (int64_t)7ll, (int64_t)9ll, (int64_t)13ll, (int64_t)64ll, (int64_t)100ll, (int64_t)127ll, (int64_t)128ll, (int64_t)129ll, (int64_t)1000ll, (int64_t)32767ll, (int64_t)65536ll, (int64_t)2147483647ll, (int64_t)-1ll, (int64_t)-2ll, (int64_t)-3ll, (int64_t)-5ll, (int64_t)-128ll, (int64_t)-129ll, (int64_t)-2147483648ll};
uint32_t range_32_0(uint32_t);
uint32_t range_32_1(uint32_t);
uint64_t muls_64(uint64_t);
static const int64_t cs_64[] = {(int64_t)1ll, (int64_t)2ll, (int64_t)3ll, (int64_t)4ll, (int64_t)5ll, (int64_t)7ll, (int64_t)9ll, (int64_t)13ll, (int64_t)64ll, (int64_t)100ll, (int64_t)127ll, (int64_t)128ll, (int64_t)129ll, (int64_t)1000ll, (int64_t)32767ll, (int64_t)65536ll, (int64_t)2147483647ll, (int64_t)2147483648ll, (int64_t)2147483649ll, (int64_t)4294967297ll, (int64_t)4611686018427387904ll, (int64_t)-1ll, (int64_t)-2ll, (int64_t)-3ll, (int64_t)-5ll, (int64_t)-128ll, (int64_t)-129ll, (int64_t)-2147483648ll, (int64_t)-2147483649ll};
uint64_t range_64_0(uint64_t);
uint64_t range_64_1(uint64_t);
void copy_f64(double *, double *, intptr_t, intptr_t);
void row_f64(double *, intptr_t, intptr_t, intptr_t, intptr_t, double);
void swap_f64(double *, intptr_t, intptr_t, intptr_t, intptr_t);
void copy_i32(uint32_t *, uint32_t *, intptr_t, intptr_t);
void row_i32(uint32_t *, intptr_t, intptr_t, intptr_t, intptr_t, uint32_t);
void swap_i32(uint32_t *, intptr_t, intptr_t, intptr_t, intptr_t);
void copy_i8(uint8_t *, uint8_t *, intptr_t, intptr_t);
void row_i8(uint8_t *, intptr_t, intptr_t, intptr_t, intptr_t, uint8_t);
void swap_i8(uint8_t *, intptr_t, intptr_t, intptr_t, intptr_t);
uint64_t lp_0_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_0_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_0_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_1_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_1_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_1_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_2_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_2_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_2_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_3_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_3_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_3_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_4_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_4_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_4_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_5_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_5_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_5_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_6_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_6_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_6_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_7_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_7_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_7_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_8_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_8_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_8_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_9_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_9_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_9_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_10_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_10_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_10_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_11_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_11_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_11_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_12_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_12_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_12_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_13_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_13_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_13_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_14_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_14_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_14_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_15_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_15_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_15_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_16_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_16_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_16_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_17_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_17_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_17_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_18_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_18_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_18_m2(uint8_t *, uint64_t, uint64_t);
uint64_t lp_40_0(uint8_t *, uint64_t, uint64_t);
uint64_t lp_40_3(uint8_t *, uint64_t, uint64_t);
uint64_t lp_40_m2(uint8_t *, uint64_t, uint64_t);
static const struct { uint64_t (*f)(uint8_t *, uint64_t, uint64_t); int lo, n; } loops[] = {{lp_0_0, 0, 0}, {lp_0_3, 3, 0}, {lp_0_m2, -2, 0}, {lp_1_0, 0, 1}, {lp_1_3, 3, 1}, {lp_1_m2, -2, 1}, {lp_2_0, 0, 2}, {lp_2_3, 3, 2}, {lp_2_m2, -2, 2}, {lp_3_0, 0, 3}, {lp_3_3, 3, 3}, {lp_3_m2, -2, 3}, {lp_4_0, 0, 4}, {lp_4_3, 3, 4}, {lp_4_m2, -2, 4}, {lp_5_0, 0, 5}, {lp_5_3, 3, 5}, {lp_5_m2, -2, 5}, {lp_6_0, 0, 6}, {lp_6_3, 3, 6}, {lp_6_m2, -2, 6}, {lp_7_0, 0, 7}, {lp_7_3, 3, 7}, {lp_7_m2, -2, 7}, {lp_8_0, 0, 8}, {lp_8_3, 3, 8}, {lp_8_m2, -2, 8}, {lp_9_0, 0, 9}, {lp_9_3, 3, 9}, {lp_9_m2, -2, 9}, {lp_10_0, 0, 10}, {lp_10_3, 3, 10}, {lp_10_m2, -2, 10}, {lp_11_0, 0, 11}, {lp_11_3, 3, 11}, {lp_11_m2, -2, 11}, {lp_12_0, 0, 12}, {lp_12_3, 3, 12}, {lp_12_m2, -2, 12}, {lp_13_0, 0, 13}, {lp_13_3, 3, 13}, {lp_13_m2, -2, 13}, {lp_14_0, 0, 14}, {lp_14_3, 3, 14}, {lp_14_m2, -2, 14}, {lp_15_0, 0, 15}, {lp_15_3, 3, 15}, {lp_15_m2, -2, 15}, {lp_16_0, 0, 16}, {lp_16_3, 3, 16}, {lp_16_m2, -2, 16}, {lp_17_0, 0, 17}, {lp_17_3, 3, 17}, {lp_17_m2, -2, 17}, {lp_18_0, 0, 18}, {lp_18_3, 3, 18}, {lp_18_m2, -2, 18}, {lp_40_0, 0, 40}, {lp_40_3, 3, 40}, {lp_40_m2, -2, 40}};
int64_t last(int64_t);
static void t_s_shl_8_0(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_shl_8_0(x, n), (uint8_t)((uint8_t)((uint8_t)x << (n & 7)) ^ (n & 7))); }
static void t_s_shl_8_1(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_shl_8_1(x, n), (uint8_t)((uint8_t)((uint8_t)x << (n & 3)) ^ (n & 3))); }
static void t_s_shl_8_2(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_shl_8_2(x, n), (uint8_t)((uint8_t)((uint8_t)x << (n % 5)) ^ (n % 5))); }
static void t_s_shl_8_3(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_shl_8_3(x, n), (uint8_t)((uint8_t)((uint8_t)x << ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_s_lshr_8_0(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_lshr_8_0(x, n), (uint8_t)((uint8_t)((uint8_t)x >> (n & 7)) ^ (n & 7))); }
static void t_s_lshr_8_1(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_lshr_8_1(x, n), (uint8_t)((uint8_t)((uint8_t)x >> (n & 3)) ^ (n & 3))); }
static void t_s_lshr_8_2(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_lshr_8_2(x, n), (uint8_t)((uint8_t)((uint8_t)x >> (n % 5)) ^ (n % 5))); }
static void t_s_lshr_8_3(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_lshr_8_3(x, n), (uint8_t)((uint8_t)((uint8_t)x >> ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_s_ashr_8_0(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_ashr_8_0(x, n), (uint8_t)((uint8_t)((int8_t)x >> (n & 7)) ^ (n & 7))); }
static void t_s_ashr_8_1(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_ashr_8_1(x, n), (uint8_t)((uint8_t)((int8_t)x >> (n & 3)) ^ (n & 3))); }
static void t_s_ashr_8_2(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_ashr_8_2(x, n), (uint8_t)((uint8_t)((int8_t)x >> (n % 5)) ^ (n % 5))); }
static void t_s_ashr_8_3(uint64_t a, uint64_t b) { uint8_t x = (uint8_t)a, n = (uint8_t)b; CHECK(s_ashr_8_3(x, n), (uint8_t)((uint8_t)((int8_t)x >> ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_one_8(uint64_t a, uint64_t b) { (void)a; uint8_t n = (uint8_t)b; CHECK(one_8(n), (uint8_t)((uint64_t)1 << (n & 7))); }
static void t_s_shl_16_0(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_shl_16_0(x, n), (uint16_t)((uint16_t)((uint16_t)x << (n & 15)) ^ (n & 15))); }
static void t_s_shl_16_1(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_shl_16_1(x, n), (uint16_t)((uint16_t)((uint16_t)x << (n & 7)) ^ (n & 7))); }
static void t_s_shl_16_2(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_shl_16_2(x, n), (uint16_t)((uint16_t)((uint16_t)x << (n % 13)) ^ (n % 13))); }
static void t_s_shl_16_3(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_shl_16_3(x, n), (uint16_t)((uint16_t)((uint16_t)x << ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_s_lshr_16_0(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_lshr_16_0(x, n), (uint16_t)((uint16_t)((uint16_t)x >> (n & 15)) ^ (n & 15))); }
static void t_s_lshr_16_1(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_lshr_16_1(x, n), (uint16_t)((uint16_t)((uint16_t)x >> (n & 7)) ^ (n & 7))); }
static void t_s_lshr_16_2(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_lshr_16_2(x, n), (uint16_t)((uint16_t)((uint16_t)x >> (n % 13)) ^ (n % 13))); }
static void t_s_lshr_16_3(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_lshr_16_3(x, n), (uint16_t)((uint16_t)((uint16_t)x >> ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_s_ashr_16_0(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_ashr_16_0(x, n), (uint16_t)((uint16_t)((int16_t)x >> (n & 15)) ^ (n & 15))); }
static void t_s_ashr_16_1(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_ashr_16_1(x, n), (uint16_t)((uint16_t)((int16_t)x >> (n & 7)) ^ (n & 7))); }
static void t_s_ashr_16_2(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_ashr_16_2(x, n), (uint16_t)((uint16_t)((int16_t)x >> (n % 13)) ^ (n % 13))); }
static void t_s_ashr_16_3(uint64_t a, uint64_t b) { uint16_t x = (uint16_t)a, n = (uint16_t)b; CHECK(s_ashr_16_3(x, n), (uint16_t)((uint16_t)((int16_t)x >> ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_one_16(uint64_t a, uint64_t b) { (void)a; uint16_t n = (uint16_t)b; CHECK(one_16(n), (uint16_t)((uint64_t)1 << (n & 15))); }
static void t_s_shl_32_0(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_shl_32_0(x, n), (uint32_t)((uint32_t)((uint32_t)x << (n & 31)) ^ (n & 31))); }
static void t_s_shl_32_1(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_shl_32_1(x, n), (uint32_t)((uint32_t)((uint32_t)x << (n & 15)) ^ (n & 15))); }
static void t_s_shl_32_2(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_shl_32_2(x, n), (uint32_t)((uint32_t)((uint32_t)x << (n % 29)) ^ (n % 29))); }
static void t_s_shl_32_3(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_shl_32_3(x, n), (uint32_t)((uint32_t)((uint32_t)x << ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_s_lshr_32_0(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_lshr_32_0(x, n), (uint32_t)((uint32_t)((uint32_t)x >> (n & 31)) ^ (n & 31))); }
static void t_s_lshr_32_1(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_lshr_32_1(x, n), (uint32_t)((uint32_t)((uint32_t)x >> (n & 15)) ^ (n & 15))); }
static void t_s_lshr_32_2(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_lshr_32_2(x, n), (uint32_t)((uint32_t)((uint32_t)x >> (n % 29)) ^ (n % 29))); }
static void t_s_lshr_32_3(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_lshr_32_3(x, n), (uint32_t)((uint32_t)((uint32_t)x >> ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_s_ashr_32_0(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_ashr_32_0(x, n), (uint32_t)((uint32_t)((int32_t)x >> (n & 31)) ^ (n & 31))); }
static void t_s_ashr_32_1(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_ashr_32_1(x, n), (uint32_t)((uint32_t)((int32_t)x >> (n & 15)) ^ (n & 15))); }
static void t_s_ashr_32_2(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_ashr_32_2(x, n), (uint32_t)((uint32_t)((int32_t)x >> (n % 29)) ^ (n % 29))); }
static void t_s_ashr_32_3(uint64_t a, uint64_t b) { uint32_t x = (uint32_t)a, n = (uint32_t)b; CHECK(s_ashr_32_3(x, n), (uint32_t)((uint32_t)((int32_t)x >> ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_one_32(uint64_t a, uint64_t b) { (void)a; uint32_t n = (uint32_t)b; CHECK(one_32(n), (uint32_t)((uint64_t)1 << (n & 31))); }
static void t_s_shl_64_0(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_shl_64_0(x, n), (uint64_t)((uint64_t)((uint64_t)x << (n & 63)) ^ (n & 63))); }
static void t_s_shl_64_1(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_shl_64_1(x, n), (uint64_t)((uint64_t)((uint64_t)x << (n & 31)) ^ (n & 31))); }
static void t_s_shl_64_2(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_shl_64_2(x, n), (uint64_t)((uint64_t)((uint64_t)x << (n % 61)) ^ (n % 61))); }
static void t_s_shl_64_3(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_shl_64_3(x, n), (uint64_t)((uint64_t)((uint64_t)x << ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_s_lshr_64_0(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_lshr_64_0(x, n), (uint64_t)((uint64_t)((uint64_t)x >> (n & 63)) ^ (n & 63))); }
static void t_s_lshr_64_1(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_lshr_64_1(x, n), (uint64_t)((uint64_t)((uint64_t)x >> (n & 31)) ^ (n & 31))); }
static void t_s_lshr_64_2(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_lshr_64_2(x, n), (uint64_t)((uint64_t)((uint64_t)x >> (n % 61)) ^ (n % 61))); }
static void t_s_lshr_64_3(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_lshr_64_3(x, n), (uint64_t)((uint64_t)((uint64_t)x >> ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_s_ashr_64_0(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_ashr_64_0(x, n), (uint64_t)((uint64_t)((int64_t)x >> (n & 63)) ^ (n & 63))); }
static void t_s_ashr_64_1(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_ashr_64_1(x, n), (uint64_t)((uint64_t)((int64_t)x >> (n & 31)) ^ (n & 31))); }
static void t_s_ashr_64_2(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_ashr_64_2(x, n), (uint64_t)((uint64_t)((int64_t)x >> (n % 61)) ^ (n % 61))); }
static void t_s_ashr_64_3(uint64_t a, uint64_t b) { uint64_t x = (uint64_t)a, n = (uint64_t)b; CHECK(s_ashr_64_3(x, n), (uint64_t)((uint64_t)((int64_t)x >> ((n & 3) + 2)) ^ ((n & 3) + 2))); }
static void t_one_64(uint64_t a, uint64_t b) { (void)a; uint64_t n = (uint64_t)b; CHECK(one_64(n), (uint64_t)((uint64_t)1 << (n & 63))); }
static void t_muls_8(uint64_t a, uint64_t b) { (void)b; uint8_t s = 0; for (unsigned i = 0; i < sizeof cs_8 / 8; i++) { volatile uint64_t c = (uint64_t)cs_8[i]; s ^= (uint8_t)(a * c); s = (uint8_t)(s << 3 | s >> 5); } CHECK(muls_8((uint8_t)a), s); }
static void t_range_8_0(uint64_t a, uint64_t b) { (void)b; uint8_t n = (uint8_t)a, m = (n & 7) * 1; CHECK(range_8_0(n), (uint8_t)((uint64_t)1 << (m < 8 ? m : 0) ^ m)); }
static void t_range_8_1(uint64_t a, uint64_t b) { (void)b; uint8_t n = (uint8_t)a, m = (uint8_t)(n / 128u * 3); CHECK(range_8_1(n), (uint8_t)((uint64_t)1 << (m < 8 ? m : 0) ^ m)); }
static void t_muls_16(uint64_t a, uint64_t b) { (void)b; uint16_t s = 0; for (unsigned i = 0; i < sizeof cs_16 / 8; i++) { volatile uint64_t c = (uint64_t)cs_16[i]; s ^= (uint16_t)(a * c); s = (uint16_t)(s << 3 | s >> 13); } CHECK(muls_16((uint16_t)a), s); }
static void t_range_16_0(uint64_t a, uint64_t b) { (void)b; uint16_t n = (uint16_t)a, m = (n & 7) * 2; CHECK(range_16_0(n), (uint16_t)((uint64_t)1 << (m < 16 ? m : 0) ^ m)); }
static void t_range_16_1(uint64_t a, uint64_t b) { (void)b; uint16_t n = (uint16_t)a, m = (uint16_t)(n / 16384u * 3); CHECK(range_16_1(n), (uint16_t)((uint64_t)1 << (m < 16 ? m : 0) ^ m)); }
static void t_muls_32(uint64_t a, uint64_t b) { (void)b; uint32_t s = 0; for (unsigned i = 0; i < sizeof cs_32 / 8; i++) { volatile uint64_t c = (uint64_t)cs_32[i]; s ^= (uint32_t)(a * c); s = (uint32_t)(s << 3 | s >> 29); } CHECK(muls_32((uint32_t)a), s); }
static void t_range_32_0(uint64_t a, uint64_t b) { (void)b; uint32_t n = (uint32_t)a, m = (n & 7) * 4; CHECK(range_32_0(n), (uint32_t)((uint64_t)1 << (m < 32 ? m : 0) ^ m)); }
static void t_range_32_1(uint64_t a, uint64_t b) { (void)b; uint32_t n = (uint32_t)a, m = (uint32_t)(n / 536870912u * 3); CHECK(range_32_1(n), (uint32_t)((uint64_t)1 << (m < 32 ? m : 0) ^ m)); }
static void t_muls_64(uint64_t a, uint64_t b) { (void)b; uint64_t s = 0; for (unsigned i = 0; i < sizeof cs_64 / 8; i++) { volatile uint64_t c = (uint64_t)cs_64[i]; s ^= (uint64_t)(a * c); s = (uint64_t)(s << 3 | s >> 61); } CHECK(muls_64((uint64_t)a), s); }
static void t_range_64_0(uint64_t a, uint64_t b) { (void)b; uint64_t n = (uint64_t)a, m = (n & 7) * 8; CHECK(range_64_0(n), (uint64_t)((uint64_t)1 << (m < 64 ? m : 0) ^ m)); }
static void t_range_64_1(uint64_t a, uint64_t b) { (void)b; uint64_t n = (uint64_t)a, m = (uint64_t)(n / 1152921504606846976u * 3); CHECK(range_64_1(n), (uint64_t)((uint64_t)1 << (m < 64 ? m : 0) ^ m)); }
static void copies_f64(void) {
    static double a[300], b[300];
    for (intptr_t d = -36; d <= 36; d++) for (intptr_t off = -40; off <= 40; off += 20) for (intptr_t n = 0; n < 36; n++) {
        for (int i = 0; i < 300; i++) a[i] = b[i] = (double)(rnd() % 100);
        copy_f64(a + 120 - off, a + 120 + d, off, n);
        for (intptr_t i = 0; i < n; i++) { volatile double *q = b; double v = q[120 + i]; q[120 + d + i] = (double)(v + v); }
        CHECK(memcmp(a, b, sizeof a), 0);
    }
}
static void rows_f64(void) {
    static double a[400], b[400];
    for (intptr_t d = -40; d <= 40; d++) for (intptr_t lo = -3; lo <= 5; lo += 4) for (intptr_t n = lo - 1; n < 45; n += 1 + (n > 20) * 5) for (int s = 0; s < 2; s++) {
        for (int i = 0; i < 400; i++) a[i] = b[i] = (double)(rnd() % 100);
        intptr_t r = 150, c = 150 + d;
        if (s) swap_f64(a, r, c, lo, n); else row_f64(a, r, c, lo, n, (double)3);
        for (intptr_t i = lo; i < n; i++) {
            volatile double *q = b;
            double x = q[r + i], y = q[c + i];
            if (s) { q[r + i] = y; q[c + i] = x; } else { volatile double m = (double)(y * (double)3); q[r + i] = (double)(x - m); }
        }
        CHECK(memcmp(a, b, sizeof a), 0);
    }
}
static void copies_i32(void) {
    static uint32_t a[300], b[300];
    for (intptr_t d = -36; d <= 36; d++) for (intptr_t off = -40; off <= 40; off += 20) for (intptr_t n = 0; n < 36; n++) {
        for (int i = 0; i < 300; i++) a[i] = b[i] = (uint32_t)(rnd() % 100);
        copy_i32(a + 120 - off, a + 120 + d, off, n);
        for (intptr_t i = 0; i < n; i++) { volatile uint32_t *q = b; uint32_t v = q[120 + i]; q[120 + d + i] = (uint32_t)(v + v); }
        CHECK(memcmp(a, b, sizeof a), 0);
    }
}
static void rows_i32(void) {
    static uint32_t a[400], b[400];
    for (intptr_t d = -40; d <= 40; d++) for (intptr_t lo = -3; lo <= 5; lo += 4) for (intptr_t n = lo - 1; n < 45; n += 1 + (n > 20) * 5) for (int s = 0; s < 2; s++) {
        for (int i = 0; i < 400; i++) a[i] = b[i] = (uint32_t)(rnd() % 100);
        intptr_t r = 150, c = 150 + d;
        if (s) swap_i32(a, r, c, lo, n); else row_i32(a, r, c, lo, n, (uint32_t)3);
        for (intptr_t i = lo; i < n; i++) {
            volatile uint32_t *q = b;
            uint32_t x = q[r + i], y = q[c + i];
            if (s) { q[r + i] = y; q[c + i] = x; } else { volatile uint32_t m = (uint32_t)(y * (uint32_t)3); q[r + i] = (uint32_t)(x - m); }
        }
        CHECK(memcmp(a, b, sizeof a), 0);
    }
}
static void copies_i8(void) {
    static uint8_t a[300], b[300];
    for (intptr_t d = -36; d <= 36; d++) for (intptr_t off = -40; off <= 40; off += 20) for (intptr_t n = 0; n < 36; n++) {
        for (int i = 0; i < 300; i++) a[i] = b[i] = (uint8_t)(rnd() % 100);
        copy_i8(a + 120 - off, a + 120 + d, off, n);
        for (intptr_t i = 0; i < n; i++) { volatile uint8_t *q = b; uint8_t v = q[120 + i]; q[120 + d + i] = (uint8_t)(v + v); }
        CHECK(memcmp(a, b, sizeof a), 0);
    }
}
static void rows_i8(void) {
    static uint8_t a[400], b[400];
    for (intptr_t d = -40; d <= 40; d++) for (intptr_t lo = -3; lo <= 5; lo += 4) for (intptr_t n = lo - 1; n < 45; n += 1 + (n > 20) * 5) for (int s = 0; s < 2; s++) {
        for (int i = 0; i < 400; i++) a[i] = b[i] = (uint8_t)(rnd() % 100);
        intptr_t r = 150, c = 150 + d;
        if (s) swap_i8(a, r, c, lo, n); else row_i8(a, r, c, lo, n, (uint8_t)3);
        for (intptr_t i = lo; i < n; i++) {
            volatile uint8_t *q = b;
            uint8_t x = q[r + i], y = q[c + i];
            if (s) { q[r + i] = y; q[c + i] = x; } else { volatile uint8_t m = (uint8_t)(y * (uint8_t)3); q[r + i] = (uint8_t)(x - m); }
        }
        CHECK(memcmp(a, b, sizeof a), 0);
    }
}
int main(void) {
    for (int i = 0; i < 300; i++) {
        uint64_t a = rnd(), b = i < 140 ? (uint64_t)i : rnd();
        t_s_shl_8_0(a, b);
        t_s_shl_8_1(a, b);
        t_s_shl_8_2(a, b);
        t_s_shl_8_3(a, b);
        t_s_lshr_8_0(a, b);
        t_s_lshr_8_1(a, b);
        t_s_lshr_8_2(a, b);
        t_s_lshr_8_3(a, b);
        t_s_ashr_8_0(a, b);
        t_s_ashr_8_1(a, b);
        t_s_ashr_8_2(a, b);
        t_s_ashr_8_3(a, b);
        t_one_8(a, b);
        t_s_shl_16_0(a, b);
        t_s_shl_16_1(a, b);
        t_s_shl_16_2(a, b);
        t_s_shl_16_3(a, b);
        t_s_lshr_16_0(a, b);
        t_s_lshr_16_1(a, b);
        t_s_lshr_16_2(a, b);
        t_s_lshr_16_3(a, b);
        t_s_ashr_16_0(a, b);
        t_s_ashr_16_1(a, b);
        t_s_ashr_16_2(a, b);
        t_s_ashr_16_3(a, b);
        t_one_16(a, b);
        t_s_shl_32_0(a, b);
        t_s_shl_32_1(a, b);
        t_s_shl_32_2(a, b);
        t_s_shl_32_3(a, b);
        t_s_lshr_32_0(a, b);
        t_s_lshr_32_1(a, b);
        t_s_lshr_32_2(a, b);
        t_s_lshr_32_3(a, b);
        t_s_ashr_32_0(a, b);
        t_s_ashr_32_1(a, b);
        t_s_ashr_32_2(a, b);
        t_s_ashr_32_3(a, b);
        t_one_32(a, b);
        t_s_shl_64_0(a, b);
        t_s_shl_64_1(a, b);
        t_s_shl_64_2(a, b);
        t_s_shl_64_3(a, b);
        t_s_lshr_64_0(a, b);
        t_s_lshr_64_1(a, b);
        t_s_lshr_64_2(a, b);
        t_s_lshr_64_3(a, b);
        t_s_ashr_64_0(a, b);
        t_s_ashr_64_1(a, b);
        t_s_ashr_64_2(a, b);
        t_s_ashr_64_3(a, b);
        t_one_64(a, b);
        t_muls_8(a, b);
        t_range_8_0(a, b);
        t_range_8_1(a, b);
        t_muls_16(a, b);
        t_range_16_0(a, b);
        t_range_16_1(a, b);
        t_muls_32(a, b);
        t_range_32_0(a, b);
        t_range_32_1(a, b);
        t_muls_64(a, b);
        t_range_64_0(a, b);
        t_range_64_1(a, b);
    }
    rows_f64(); rows_i32(); rows_i8();
    copies_f64(); copies_i32(); copies_i8();
    for (unsigned k = 0; k < sizeof loops / sizeof *loops; k++) for (int t = 0; t < 20; t++) {
        uint8_t p[16], q[16];
        for (int i = 0; i < 16; i++) p[i] = q[i] = (uint8_t)rnd();
        uint64_t a = rnd(), b = 7, x = a;
        volatile int64_t i = loops[k].lo;
        for (; i < loops[k].lo + loops[k].n; i++) {
            uint64_t w = a % (uint64_t)(60 - i) & 15, v = q[w]++;
            uint64_t n = (a ^ (b + v)) * 6364136223846793005ull;
            b = a; a = n;
        }
        CHECK(loops[k].f(p, x, 0), (a + b) ^ (uint64_t)i);
        CHECK(memcmp(p, q, 16), 0);
    }
    for (int64_t x = -300; x < 300; x++) if (x < 0 || x > 4) {
        volatile int64_t v = x; int64_t s = 0;
        for (int64_t i = 0; i < 5; i++) s += 5040 / (v - i);
        CHECK(last(x), s);
    }
    printf("short_loops: %lu checks, %lu failures\n", checks, fails);
    return fails != 0;
}
