/* P6.R16b oracle for tests/fixtures/select_arms.hir. Build: cc -std=c11 -O0 select_arms_driver.c select_arms.o. */
#include <stdint.h>
#include <stdio.h>
typedef uint64_t u64;
static long checks, fails;
static void eq(const char *n, u64 g, u64 w) { checks++; if (g != w && fails++ < 20) printf("FAIL %s: got %llx want %llx\n", n, (unsigned long long)g, (unsigned long long)w); }
int64_t sa_zero_zero_8(int8_t, int8_t, int8_t);
static u64 c_sa_zero_zero_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x == y ? 0 : 0); }
int64_t sa_zero_one_8(int8_t, int8_t, int8_t);
static u64 c_sa_zero_one_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x > y ? 0 : 1); }
int64_t sa_zero_inc_8(int8_t, int8_t, int8_t);
static u64 c_sa_zero_inc_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x == y ? 0 : (y + 1)); }
int64_t sa_zero_neg_8(int8_t, int8_t, int8_t);
static u64 c_sa_zero_neg_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((int8_t)x < (int8_t)y ? 0 : (0 - (u64)y)); }
int64_t sa_one_one_8(int8_t, int8_t, int8_t);
static u64 c_sa_one_one_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x > y ? 1 : 1); }
int64_t sa_one_inc_8(int8_t, int8_t, int8_t);
static u64 c_sa_one_inc_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x == y ? 1 : (y + 1)); }
int64_t sa_one_neg_8(int8_t, int8_t, int8_t);
static u64 c_sa_one_neg_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((int8_t)x < (int8_t)y ? 1 : (0 - (u64)y)); }
int64_t sa_ones_one_8(int8_t, int8_t, int8_t);
static u64 c_sa_ones_one_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x > y ? -1 : 1); }
int64_t sa_ones_ones_8(int8_t, int8_t, int8_t);
static u64 c_sa_ones_ones_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((int8_t)x < (int8_t)y ? -1 : -1); }
int64_t sa_ones_inc_8(int8_t, int8_t, int8_t);
static u64 c_sa_ones_inc_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x == y ? -1 : (y + 1)); }
int64_t sa_ones_neg_8(int8_t, int8_t, int8_t);
static u64 c_sa_ones_neg_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((int8_t)x < (int8_t)y ? -1 : (0 - (u64)y)); }
int64_t sa_inc_one_8(int8_t, int8_t, int8_t);
static u64 c_sa_inc_one_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x > y ? (z + 1) : 1); }
int64_t sa_inc_inc_8(int8_t, int8_t, int8_t);
static u64 c_sa_inc_inc_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x == y ? (z + 1) : (y + 1)); }
int64_t sa_inc_neg_8(int8_t, int8_t, int8_t);
static u64 c_sa_inc_neg_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((int8_t)x < (int8_t)y ? (z + 1) : (0 - (u64)y)); }
int64_t sa_not_one_8(int8_t, int8_t, int8_t);
static u64 c_sa_not_one_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x > y ? (~(u64)z) : 1); }
int64_t sa_not_inc_8(int8_t, int8_t, int8_t);
static u64 c_sa_not_inc_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x == y ? (~(u64)z) : (y + 1)); }
int64_t sa_not_not_8(int8_t, int8_t, int8_t);
static u64 c_sa_not_not_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x > y ? (~(u64)z) : (~(u64)y)); }
int64_t sa_not_neg_8(int8_t, int8_t, int8_t);
static u64 c_sa_not_neg_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((int8_t)x < (int8_t)y ? (~(u64)z) : (0 - (u64)y)); }
int64_t sa_neg_one_8(int8_t, int8_t, int8_t);
static u64 c_sa_neg_one_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x > y ? (0 - (u64)z) : 1); }
int64_t sa_neg_inc_8(int8_t, int8_t, int8_t);
static u64 c_sa_neg_inc_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(x == y ? (0 - (u64)z) : (y + 1)); }
int64_t sa_neg_neg_8(int8_t, int8_t, int8_t);
static u64 c_sa_neg_neg_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((int8_t)x < (int8_t)y ? (0 - (u64)z) : (0 - (u64)y)); }
int64_t sa_shared_8(int8_t, int8_t, int8_t);
static u64 c_sa_shared_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((x < y ? z + 1 : y) ^ (z + 1)); }
int64_t sa_many_8(int8_t, int8_t, int8_t);
static u64 c_sa_many_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((((int8_t)x < (int8_t)y ? y : x) ^ ((int8_t)x < (int8_t)y ? x : 0)) + ((int8_t)x < (int8_t)y ? z : z + 1)) - (u64)((int8_t)x < (int8_t)y ? z : y) * 3); }
int64_t sa_chain_8(int8_t, int8_t, int8_t);
static u64 c_sa_chain_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)((((x & y) == 0 || x < y) ? (x < y ? ((x < y ? y : x) < z ? z : (x < y ? y : x)) : 1) : ((x < y ? y : x) < z ? z : (x < y ? y : x))) + (((x & y) == 0 || x < y) ? 0 : (x < y ? y : x))); }
int64_t sa_const_0_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_0_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 1ull) < (uint8_t)(y - 1ull)) ? (y - 1ull) + (((uint8_t)(x + 1ull)) ^ 1ull) : 1ull); }
int64_t sa_const_1_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_1_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 255ull) < (uint8_t)(y - 255ull)) ? (y - 255ull) + (((uint8_t)(x + 255ull)) ^ 255ull) : 255ull); }
int64_t sa_const_2_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_2_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 5ull) < (uint8_t)(y - 5ull)) ? (y - 5ull) + (((uint8_t)(x + 5ull)) ^ 5ull) : 5ull); }
int64_t sa_const_3_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_3_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 251ull) < (uint8_t)(y - 251ull)) ? (y - 251ull) + (((uint8_t)(x + 251ull)) ^ 251ull) : 251ull); }
int64_t sa_const_4_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_4_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 127ull) < (uint8_t)(y - 127ull)) ? (y - 127ull) + (((uint8_t)(x + 127ull)) ^ 127ull) : 127ull); }
int64_t sa_const_5_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_5_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 128ull) < (uint8_t)(y - 128ull)) ? (y - 128ull) + (((uint8_t)(x + 128ull)) ^ 128ull) : 128ull); }
int64_t sa_const_6_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_6_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 15ull) < (uint8_t)(y - 15ull)) ? (y - 15ull) + (((uint8_t)(x + 15ull)) ^ 15ull) : 15ull); }
int64_t sa_const_7_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_7_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 52ull) < (uint8_t)(y - 52ull)) ? (y - 52ull) + (((uint8_t)(x + 52ull)) ^ 52ull) : 52ull); }
int64_t sa_const_10_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_10_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 0ull) < (uint8_t)(y - 0ull)) ? (y - 0ull) + (((uint8_t)(x + 0ull)) ^ 0ull) : 0ull); }
int64_t sa_const_13_8(int8_t, int8_t, int8_t);
static u64 c_sa_const_13_8(uint8_t x, uint8_t y, uint8_t z) { (void)z; return (uint8_t)(((uint8_t)(x + 240ull) < (uint8_t)(y - 240ull)) ? (y - 240ull) + (((uint8_t)(x + 240ull)) ^ 240ull) : 240ull); }
int64_t sa_zero_zero_16(int16_t, int16_t, int16_t);
static u64 c_sa_zero_zero_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x == y ? 0 : 0); }
int64_t sa_zero_one_16(int16_t, int16_t, int16_t);
static u64 c_sa_zero_one_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x > y ? 0 : 1); }
int64_t sa_zero_inc_16(int16_t, int16_t, int16_t);
static u64 c_sa_zero_inc_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x == y ? 0 : (y + 1)); }
int64_t sa_zero_neg_16(int16_t, int16_t, int16_t);
static u64 c_sa_zero_neg_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((int16_t)x < (int16_t)y ? 0 : (0 - (u64)y)); }
int64_t sa_one_one_16(int16_t, int16_t, int16_t);
static u64 c_sa_one_one_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x > y ? 1 : 1); }
int64_t sa_one_inc_16(int16_t, int16_t, int16_t);
static u64 c_sa_one_inc_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x == y ? 1 : (y + 1)); }
int64_t sa_one_neg_16(int16_t, int16_t, int16_t);
static u64 c_sa_one_neg_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((int16_t)x < (int16_t)y ? 1 : (0 - (u64)y)); }
int64_t sa_ones_one_16(int16_t, int16_t, int16_t);
static u64 c_sa_ones_one_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x > y ? -1 : 1); }
int64_t sa_ones_ones_16(int16_t, int16_t, int16_t);
static u64 c_sa_ones_ones_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((int16_t)x < (int16_t)y ? -1 : -1); }
int64_t sa_ones_inc_16(int16_t, int16_t, int16_t);
static u64 c_sa_ones_inc_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x == y ? -1 : (y + 1)); }
int64_t sa_ones_neg_16(int16_t, int16_t, int16_t);
static u64 c_sa_ones_neg_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((int16_t)x < (int16_t)y ? -1 : (0 - (u64)y)); }
int64_t sa_inc_one_16(int16_t, int16_t, int16_t);
static u64 c_sa_inc_one_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x > y ? (z + 1) : 1); }
int64_t sa_inc_inc_16(int16_t, int16_t, int16_t);
static u64 c_sa_inc_inc_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x == y ? (z + 1) : (y + 1)); }
int64_t sa_inc_neg_16(int16_t, int16_t, int16_t);
static u64 c_sa_inc_neg_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((int16_t)x < (int16_t)y ? (z + 1) : (0 - (u64)y)); }
int64_t sa_not_one_16(int16_t, int16_t, int16_t);
static u64 c_sa_not_one_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x > y ? (~(u64)z) : 1); }
int64_t sa_not_inc_16(int16_t, int16_t, int16_t);
static u64 c_sa_not_inc_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x == y ? (~(u64)z) : (y + 1)); }
int64_t sa_not_not_16(int16_t, int16_t, int16_t);
static u64 c_sa_not_not_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x > y ? (~(u64)z) : (~(u64)y)); }
int64_t sa_not_neg_16(int16_t, int16_t, int16_t);
static u64 c_sa_not_neg_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((int16_t)x < (int16_t)y ? (~(u64)z) : (0 - (u64)y)); }
int64_t sa_neg_one_16(int16_t, int16_t, int16_t);
static u64 c_sa_neg_one_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x > y ? (0 - (u64)z) : 1); }
int64_t sa_neg_inc_16(int16_t, int16_t, int16_t);
static u64 c_sa_neg_inc_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(x == y ? (0 - (u64)z) : (y + 1)); }
int64_t sa_neg_neg_16(int16_t, int16_t, int16_t);
static u64 c_sa_neg_neg_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((int16_t)x < (int16_t)y ? (0 - (u64)z) : (0 - (u64)y)); }
int64_t sa_shared_16(int16_t, int16_t, int16_t);
static u64 c_sa_shared_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((x < y ? z + 1 : y) ^ (z + 1)); }
int64_t sa_many_16(int16_t, int16_t, int16_t);
static u64 c_sa_many_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((((int16_t)x < (int16_t)y ? y : x) ^ ((int16_t)x < (int16_t)y ? x : 0)) + ((int16_t)x < (int16_t)y ? z : z + 1)) - (u64)((int16_t)x < (int16_t)y ? z : y) * 3); }
int64_t sa_chain_16(int16_t, int16_t, int16_t);
static u64 c_sa_chain_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)((((x & y) == 0 || x < y) ? (x < y ? ((x < y ? y : x) < z ? z : (x < y ? y : x)) : 1) : ((x < y ? y : x) < z ? z : (x < y ? y : x))) + (((x & y) == 0 || x < y) ? 0 : (x < y ? y : x))); }
int64_t sa_const_0_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_0_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 1ull) < (uint16_t)(y - 1ull)) ? (y - 1ull) + (((uint16_t)(x + 1ull)) ^ 1ull) : 1ull); }
int64_t sa_const_1_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_1_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 65535ull) < (uint16_t)(y - 65535ull)) ? (y - 65535ull) + (((uint16_t)(x + 65535ull)) ^ 65535ull) : 65535ull); }
int64_t sa_const_2_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_2_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 5ull) < (uint16_t)(y - 5ull)) ? (y - 5ull) + (((uint16_t)(x + 5ull)) ^ 5ull) : 5ull); }
int64_t sa_const_3_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_3_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 65531ull) < (uint16_t)(y - 65531ull)) ? (y - 65531ull) + (((uint16_t)(x + 65531ull)) ^ 65531ull) : 65531ull); }
int64_t sa_const_4_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_4_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 32767ull) < (uint16_t)(y - 32767ull)) ? (y - 32767ull) + (((uint16_t)(x + 32767ull)) ^ 32767ull) : 32767ull); }
int64_t sa_const_5_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_5_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 32768ull) < (uint16_t)(y - 32768ull)) ? (y - 32768ull) + (((uint16_t)(x + 32768ull)) ^ 32768ull) : 32768ull); }
int64_t sa_const_6_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_6_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 3855ull) < (uint16_t)(y - 3855ull)) ? (y - 3855ull) + (((uint16_t)(x + 3855ull)) ^ 3855ull) : 3855ull); }
int64_t sa_const_7_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_7_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 4660ull) < (uint16_t)(y - 4660ull)) ? (y - 4660ull) + (((uint16_t)(x + 4660ull)) ^ 4660ull) : 4660ull); }
int64_t sa_const_9_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_9_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 255ull) < (uint16_t)(y - 255ull)) ? (y - 255ull) + (((uint16_t)(x + 255ull)) ^ 255ull) : 255ull); }
int64_t sa_const_10_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_10_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 0ull) < (uint16_t)(y - 0ull)) ? (y - 0ull) + (((uint16_t)(x + 0ull)) ^ 0ull) : 0ull); }
int64_t sa_const_13_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_13_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 57072ull) < (uint16_t)(y - 57072ull)) ? (y - 57072ull) + (((uint16_t)(x + 57072ull)) ^ 57072ull) : 57072ull); }
int64_t sa_const_16_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_16_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 4095ull) < (uint16_t)(y - 4095ull)) ? (y - 4095ull) + (((uint16_t)(x + 4095ull)) ^ 4095ull) : 4095ull); }
int64_t sa_const_17_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_17_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 4096ull) < (uint16_t)(y - 4096ull)) ? (y - 4096ull) + (((uint16_t)(x + 4096ull)) ^ 4096ull) : 4096ull); }
int64_t sa_const_18_16(int16_t, int16_t, int16_t);
static u64 c_sa_const_18_16(uint16_t x, uint16_t y, uint16_t z) { (void)z; return (uint16_t)(((uint16_t)(x + 61440ull) < (uint16_t)(y - 61440ull)) ? (y - 61440ull) + (((uint16_t)(x + 61440ull)) ^ 61440ull) : 61440ull); }
int64_t sa_zero_zero_32(int32_t, int32_t, int32_t);
static u64 c_sa_zero_zero_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? 0 : 0); }
int64_t sa_zero_one_32(int32_t, int32_t, int32_t);
static u64 c_sa_zero_one_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? 0 : 1); }
int64_t sa_zero_ones_32(int32_t, int32_t, int32_t);
static u64 c_sa_zero_ones_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? 0 : -1); }
int64_t sa_zero_inc_32(int32_t, int32_t, int32_t);
static u64 c_sa_zero_inc_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? 0 : (y + 1)); }
int64_t sa_zero_not_32(int32_t, int32_t, int32_t);
static u64 c_sa_zero_not_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? 0 : (~(u64)y)); }
int64_t sa_zero_neg_32(int32_t, int32_t, int32_t);
static u64 c_sa_zero_neg_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? 0 : (0 - (u64)y)); }
int64_t sa_one_zero_32(int32_t, int32_t, int32_t);
static u64 c_sa_one_zero_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? 1 : 0); }
int64_t sa_one_one_32(int32_t, int32_t, int32_t);
static u64 c_sa_one_one_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? 1 : 1); }
int64_t sa_one_ones_32(int32_t, int32_t, int32_t);
static u64 c_sa_one_ones_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? 1 : -1); }
int64_t sa_one_inc_32(int32_t, int32_t, int32_t);
static u64 c_sa_one_inc_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? 1 : (y + 1)); }
int64_t sa_one_not_32(int32_t, int32_t, int32_t);
static u64 c_sa_one_not_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? 1 : (~(u64)y)); }
int64_t sa_one_neg_32(int32_t, int32_t, int32_t);
static u64 c_sa_one_neg_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? 1 : (0 - (u64)y)); }
int64_t sa_ones_zero_32(int32_t, int32_t, int32_t);
static u64 c_sa_ones_zero_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? -1 : 0); }
int64_t sa_ones_one_32(int32_t, int32_t, int32_t);
static u64 c_sa_ones_one_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? -1 : 1); }
int64_t sa_ones_ones_32(int32_t, int32_t, int32_t);
static u64 c_sa_ones_ones_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? -1 : -1); }
int64_t sa_ones_inc_32(int32_t, int32_t, int32_t);
static u64 c_sa_ones_inc_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? -1 : (y + 1)); }
int64_t sa_ones_not_32(int32_t, int32_t, int32_t);
static u64 c_sa_ones_not_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? -1 : (~(u64)y)); }
int64_t sa_ones_neg_32(int32_t, int32_t, int32_t);
static u64 c_sa_ones_neg_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? -1 : (0 - (u64)y)); }
int64_t sa_inc_zero_32(int32_t, int32_t, int32_t);
static u64 c_sa_inc_zero_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? (z + 1) : 0); }
int64_t sa_inc_one_32(int32_t, int32_t, int32_t);
static u64 c_sa_inc_one_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? (z + 1) : 1); }
int64_t sa_inc_ones_32(int32_t, int32_t, int32_t);
static u64 c_sa_inc_ones_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? (z + 1) : -1); }
int64_t sa_inc_inc_32(int32_t, int32_t, int32_t);
static u64 c_sa_inc_inc_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? (z + 1) : (y + 1)); }
int64_t sa_inc_not_32(int32_t, int32_t, int32_t);
static u64 c_sa_inc_not_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? (z + 1) : (~(u64)y)); }
int64_t sa_inc_neg_32(int32_t, int32_t, int32_t);
static u64 c_sa_inc_neg_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? (z + 1) : (0 - (u64)y)); }
int64_t sa_not_zero_32(int32_t, int32_t, int32_t);
static u64 c_sa_not_zero_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? (~(u64)z) : 0); }
int64_t sa_not_one_32(int32_t, int32_t, int32_t);
static u64 c_sa_not_one_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? (~(u64)z) : 1); }
int64_t sa_not_ones_32(int32_t, int32_t, int32_t);
static u64 c_sa_not_ones_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? (~(u64)z) : -1); }
int64_t sa_not_inc_32(int32_t, int32_t, int32_t);
static u64 c_sa_not_inc_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? (~(u64)z) : (y + 1)); }
int64_t sa_not_not_32(int32_t, int32_t, int32_t);
static u64 c_sa_not_not_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? (~(u64)z) : (~(u64)y)); }
int64_t sa_not_neg_32(int32_t, int32_t, int32_t);
static u64 c_sa_not_neg_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? (~(u64)z) : (0 - (u64)y)); }
int64_t sa_neg_zero_32(int32_t, int32_t, int32_t);
static u64 c_sa_neg_zero_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? (0 - (u64)z) : 0); }
int64_t sa_neg_one_32(int32_t, int32_t, int32_t);
static u64 c_sa_neg_one_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? (0 - (u64)z) : 1); }
int64_t sa_neg_ones_32(int32_t, int32_t, int32_t);
static u64 c_sa_neg_ones_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? (0 - (u64)z) : -1); }
int64_t sa_neg_inc_32(int32_t, int32_t, int32_t);
static u64 c_sa_neg_inc_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x == y ? (0 - (u64)z) : (y + 1)); }
int64_t sa_neg_not_32(int32_t, int32_t, int32_t);
static u64 c_sa_neg_not_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(x > y ? (0 - (u64)z) : (~(u64)y)); }
int64_t sa_neg_neg_32(int32_t, int32_t, int32_t);
static u64 c_sa_neg_neg_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((int32_t)x < (int32_t)y ? (0 - (u64)z) : (0 - (u64)y)); }
int64_t sa_shared_32(int32_t, int32_t, int32_t);
static u64 c_sa_shared_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((x < y ? z + 1 : y) ^ (z + 1)); }
int64_t sa_many_32(int32_t, int32_t, int32_t);
static u64 c_sa_many_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((((int32_t)x < (int32_t)y ? y : x) ^ ((int32_t)x < (int32_t)y ? x : 0)) + ((int32_t)x < (int32_t)y ? z : z + 1)) - (u64)((int32_t)x < (int32_t)y ? z : y) * 3); }
int64_t sa_chain_32(int32_t, int32_t, int32_t);
static u64 c_sa_chain_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)((((x & y) == 0 || x < y) ? (x < y ? ((x < y ? y : x) < z ? z : (x < y ? y : x)) : 1) : ((x < y ? y : x) < z ? z : (x < y ? y : x))) + (((x & y) == 0 || x < y) ? 0 : (x < y ? y : x))); }
int64_t sa_const_0_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_0_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 1ull) < (uint32_t)(y - 1ull)) ? (y - 1ull) + (((uint32_t)(x + 1ull)) ^ 1ull) : 1ull); }
int64_t sa_const_1_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_1_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 4294967295ull) < (uint32_t)(y - 4294967295ull)) ? (y - 4294967295ull) + (((uint32_t)(x + 4294967295ull)) ^ 4294967295ull) : 4294967295ull); }
int64_t sa_const_2_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_2_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 5ull) < (uint32_t)(y - 5ull)) ? (y - 5ull) + (((uint32_t)(x + 5ull)) ^ 5ull) : 5ull); }
int64_t sa_const_3_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_3_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 4294967291ull) < (uint32_t)(y - 4294967291ull)) ? (y - 4294967291ull) + (((uint32_t)(x + 4294967291ull)) ^ 4294967291ull) : 4294967291ull); }
int64_t sa_const_4_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_4_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 2147483647ull) < (uint32_t)(y - 2147483647ull)) ? (y - 2147483647ull) + (((uint32_t)(x + 2147483647ull)) ^ 2147483647ull) : 2147483647ull); }
int64_t sa_const_5_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_5_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 2147483648ull) < (uint32_t)(y - 2147483648ull)) ? (y - 2147483648ull) + (((uint32_t)(x + 2147483648ull)) ^ 2147483648ull) : 2147483648ull); }
int64_t sa_const_6_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_6_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 252645135ull) < (uint32_t)(y - 252645135ull)) ? (y - 252645135ull) + (((uint32_t)(x + 252645135ull)) ^ 252645135ull) : 252645135ull); }
int64_t sa_const_7_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_7_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 4294906420ull) < (uint32_t)(y - 4294906420ull)) ? (y - 4294906420ull) + (((uint32_t)(x + 4294906420ull)) ^ 4294906420ull) : 4294906420ull); }
int64_t sa_const_9_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_9_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 16711935ull) < (uint32_t)(y - 16711935ull)) ? (y - 16711935ull) + (((uint32_t)(x + 16711935ull)) ^ 16711935ull) : 16711935ull); }
int64_t sa_const_10_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_10_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 0ull) < (uint32_t)(y - 0ull)) ? (y - 0ull) + (((uint32_t)(x + 0ull)) ^ 0ull) : 0ull); }
int64_t sa_const_13_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_13_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 2596069104ull) < (uint32_t)(y - 2596069104ull)) ? (y - 2596069104ull) + (((uint32_t)(x + 2596069104ull)) ^ 2596069104ull) : 2596069104ull); }
int64_t sa_const_14_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_14_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 65535ull) < (uint32_t)(y - 65535ull)) ? (y - 65535ull) + (((uint32_t)(x + 65535ull)) ^ 65535ull) : 65535ull); }
int64_t sa_const_15_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_15_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 4294901760ull) < (uint32_t)(y - 4294901760ull)) ? (y - 4294901760ull) + (((uint32_t)(x + 4294901760ull)) ^ 4294901760ull) : 4294901760ull); }
int64_t sa_const_16_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_16_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 4095ull) < (uint32_t)(y - 4095ull)) ? (y - 4095ull) + (((uint32_t)(x + 4095ull)) ^ 4095ull) : 4095ull); }
int64_t sa_const_17_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_17_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 4096ull) < (uint32_t)(y - 4096ull)) ? (y - 4096ull) + (((uint32_t)(x + 4096ull)) ^ 4096ull) : 4096ull); }
int64_t sa_const_18_32(int32_t, int32_t, int32_t);
static u64 c_sa_const_18_32(uint32_t x, uint32_t y, uint32_t z) { (void)z; return (uint32_t)(((uint32_t)(x + 4294963200ull) < (uint32_t)(y - 4294963200ull)) ? (y - 4294963200ull) + (((uint32_t)(x + 4294963200ull)) ^ 4294963200ull) : 4294963200ull); }
int64_t sa_zero_zero_64(int64_t, int64_t, int64_t);
static u64 c_sa_zero_zero_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? 0 : 0); }
int64_t sa_zero_one_64(int64_t, int64_t, int64_t);
static u64 c_sa_zero_one_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? 0 : 1); }
int64_t sa_zero_ones_64(int64_t, int64_t, int64_t);
static u64 c_sa_zero_ones_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? 0 : -1); }
int64_t sa_zero_inc_64(int64_t, int64_t, int64_t);
static u64 c_sa_zero_inc_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? 0 : (y + 1)); }
int64_t sa_zero_not_64(int64_t, int64_t, int64_t);
static u64 c_sa_zero_not_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? 0 : (~(u64)y)); }
int64_t sa_zero_neg_64(int64_t, int64_t, int64_t);
static u64 c_sa_zero_neg_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? 0 : (0 - (u64)y)); }
int64_t sa_one_zero_64(int64_t, int64_t, int64_t);
static u64 c_sa_one_zero_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? 1 : 0); }
int64_t sa_one_one_64(int64_t, int64_t, int64_t);
static u64 c_sa_one_one_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? 1 : 1); }
int64_t sa_one_ones_64(int64_t, int64_t, int64_t);
static u64 c_sa_one_ones_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? 1 : -1); }
int64_t sa_one_inc_64(int64_t, int64_t, int64_t);
static u64 c_sa_one_inc_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? 1 : (y + 1)); }
int64_t sa_one_not_64(int64_t, int64_t, int64_t);
static u64 c_sa_one_not_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? 1 : (~(u64)y)); }
int64_t sa_one_neg_64(int64_t, int64_t, int64_t);
static u64 c_sa_one_neg_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? 1 : (0 - (u64)y)); }
int64_t sa_ones_zero_64(int64_t, int64_t, int64_t);
static u64 c_sa_ones_zero_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? -1 : 0); }
int64_t sa_ones_one_64(int64_t, int64_t, int64_t);
static u64 c_sa_ones_one_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? -1 : 1); }
int64_t sa_ones_ones_64(int64_t, int64_t, int64_t);
static u64 c_sa_ones_ones_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? -1 : -1); }
int64_t sa_ones_inc_64(int64_t, int64_t, int64_t);
static u64 c_sa_ones_inc_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? -1 : (y + 1)); }
int64_t sa_ones_not_64(int64_t, int64_t, int64_t);
static u64 c_sa_ones_not_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? -1 : (~(u64)y)); }
int64_t sa_ones_neg_64(int64_t, int64_t, int64_t);
static u64 c_sa_ones_neg_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? -1 : (0 - (u64)y)); }
int64_t sa_inc_zero_64(int64_t, int64_t, int64_t);
static u64 c_sa_inc_zero_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? (z + 1) : 0); }
int64_t sa_inc_one_64(int64_t, int64_t, int64_t);
static u64 c_sa_inc_one_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? (z + 1) : 1); }
int64_t sa_inc_ones_64(int64_t, int64_t, int64_t);
static u64 c_sa_inc_ones_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? (z + 1) : -1); }
int64_t sa_inc_inc_64(int64_t, int64_t, int64_t);
static u64 c_sa_inc_inc_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? (z + 1) : (y + 1)); }
int64_t sa_inc_not_64(int64_t, int64_t, int64_t);
static u64 c_sa_inc_not_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? (z + 1) : (~(u64)y)); }
int64_t sa_inc_neg_64(int64_t, int64_t, int64_t);
static u64 c_sa_inc_neg_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? (z + 1) : (0 - (u64)y)); }
int64_t sa_not_zero_64(int64_t, int64_t, int64_t);
static u64 c_sa_not_zero_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? (~(u64)z) : 0); }
int64_t sa_not_one_64(int64_t, int64_t, int64_t);
static u64 c_sa_not_one_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? (~(u64)z) : 1); }
int64_t sa_not_ones_64(int64_t, int64_t, int64_t);
static u64 c_sa_not_ones_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? (~(u64)z) : -1); }
int64_t sa_not_inc_64(int64_t, int64_t, int64_t);
static u64 c_sa_not_inc_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? (~(u64)z) : (y + 1)); }
int64_t sa_not_not_64(int64_t, int64_t, int64_t);
static u64 c_sa_not_not_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? (~(u64)z) : (~(u64)y)); }
int64_t sa_not_neg_64(int64_t, int64_t, int64_t);
static u64 c_sa_not_neg_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? (~(u64)z) : (0 - (u64)y)); }
int64_t sa_neg_zero_64(int64_t, int64_t, int64_t);
static u64 c_sa_neg_zero_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? (0 - (u64)z) : 0); }
int64_t sa_neg_one_64(int64_t, int64_t, int64_t);
static u64 c_sa_neg_one_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? (0 - (u64)z) : 1); }
int64_t sa_neg_ones_64(int64_t, int64_t, int64_t);
static u64 c_sa_neg_ones_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? (0 - (u64)z) : -1); }
int64_t sa_neg_inc_64(int64_t, int64_t, int64_t);
static u64 c_sa_neg_inc_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x == y ? (0 - (u64)z) : (y + 1)); }
int64_t sa_neg_not_64(int64_t, int64_t, int64_t);
static u64 c_sa_neg_not_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(x > y ? (0 - (u64)z) : (~(u64)y)); }
int64_t sa_neg_neg_64(int64_t, int64_t, int64_t);
static u64 c_sa_neg_neg_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((int64_t)x < (int64_t)y ? (0 - (u64)z) : (0 - (u64)y)); }
int64_t sa_shared_64(int64_t, int64_t, int64_t);
static u64 c_sa_shared_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((x < y ? z + 1 : y) ^ (z + 1)); }
int64_t sa_many_64(int64_t, int64_t, int64_t);
static u64 c_sa_many_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((((int64_t)x < (int64_t)y ? y : x) ^ ((int64_t)x < (int64_t)y ? x : 0)) + ((int64_t)x < (int64_t)y ? z : z + 1)) - (u64)((int64_t)x < (int64_t)y ? z : y) * 3); }
int64_t sa_chain_64(int64_t, int64_t, int64_t);
static u64 c_sa_chain_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)((((x & y) == 0 || x < y) ? (x < y ? ((x < y ? y : x) < z ? z : (x < y ? y : x)) : 1) : ((x < y ? y : x) < z ? z : (x < y ? y : x))) + (((x & y) == 0 || x < y) ? 0 : (x < y ? y : x))); }
int64_t sa_const_0_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_0_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 1ull) < (uint64_t)(y - 1ull)) ? (y - 1ull) + (((uint64_t)(x + 1ull)) ^ 1ull) : 1ull); }
int64_t sa_const_1_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_1_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 18446744073709551615ull) < (uint64_t)(y - 18446744073709551615ull)) ? (y - 18446744073709551615ull) + (((uint64_t)(x + 18446744073709551615ull)) ^ 18446744073709551615ull) : 18446744073709551615ull); }
int64_t sa_const_2_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_2_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 5ull) < (uint64_t)(y - 5ull)) ? (y - 5ull) + (((uint64_t)(x + 5ull)) ^ 5ull) : 5ull); }
int64_t sa_const_3_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_3_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 18446744073709551611ull) < (uint64_t)(y - 18446744073709551611ull)) ? (y - 18446744073709551611ull) + (((uint64_t)(x + 18446744073709551611ull)) ^ 18446744073709551611ull) : 18446744073709551611ull); }
int64_t sa_const_4_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_4_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 9223372036854775807ull) < (uint64_t)(y - 9223372036854775807ull)) ? (y - 9223372036854775807ull) + (((uint64_t)(x + 9223372036854775807ull)) ^ 9223372036854775807ull) : 9223372036854775807ull); }
int64_t sa_const_5_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_5_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 9223372036854775808ull) < (uint64_t)(y - 9223372036854775808ull)) ? (y - 9223372036854775808ull) + (((uint64_t)(x + 9223372036854775808ull)) ^ 9223372036854775808ull) : 9223372036854775808ull); }
int64_t sa_const_6_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_6_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 1085102592571150095ull) < (uint64_t)(y - 1085102592571150095ull)) ? (y - 1085102592571150095ull) + (((uint64_t)(x + 1085102592571150095ull)) ^ 1085102592571150095ull) : 1085102592571150095ull); }
int64_t sa_const_7_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_7_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 18446462603027747380ull) < (uint64_t)(y - 18446462603027747380ull)) ? (y - 18446462603027747380ull) + (((uint64_t)(x + 18446462603027747380ull)) ^ 18446462603027747380ull) : 18446462603027747380ull); }
int64_t sa_const_8_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_8_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 18446744073709490740ull) < (uint64_t)(y - 18446744073709490740ull)) ? (y - 18446744073709490740ull) + (((uint64_t)(x + 18446744073709490740ull)) ^ 18446744073709490740ull) : 18446744073709490740ull); }
int64_t sa_const_9_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_9_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 71777214294589695ull) < (uint64_t)(y - 71777214294589695ull)) ? (y - 71777214294589695ull) + (((uint64_t)(x + 71777214294589695ull)) ^ 71777214294589695ull) : 71777214294589695ull); }
int64_t sa_const_10_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_10_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 1311768464867721216ull) < (uint64_t)(y - 1311768464867721216ull)) ? (y - 1311768464867721216ull) + (((uint64_t)(x + 1311768464867721216ull)) ^ 1311768464867721216ull) : 1311768464867721216ull); }
int64_t sa_const_11_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_11_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 18446744069414584319ull) < (uint64_t)(y - 18446744069414584319ull)) ? (y - 18446744069414584319ull) + (((uint64_t)(x + 18446744069414584319ull)) ^ 18446744069414584319ull) : 18446744069414584319ull); }
int64_t sa_const_12_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_12_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 9223372036854775809ull) < (uint64_t)(y - 9223372036854775809ull)) ? (y - 9223372036854775809ull) + (((uint64_t)(x + 9223372036854775809ull)) ^ 9223372036854775809ull) : 9223372036854775809ull); }
int64_t sa_const_13_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_13_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 1311768467463790320ull) < (uint64_t)(y - 1311768467463790320ull)) ? (y - 1311768467463790320ull) + (((uint64_t)(x + 1311768467463790320ull)) ^ 1311768467463790320ull) : 1311768467463790320ull); }
int64_t sa_const_14_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_14_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 65535ull) < (uint64_t)(y - 65535ull)) ? (y - 65535ull) + (((uint64_t)(x + 65535ull)) ^ 65535ull) : 65535ull); }
int64_t sa_const_15_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_15_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 4294901760ull) < (uint64_t)(y - 4294901760ull)) ? (y - 4294901760ull) + (((uint64_t)(x + 4294901760ull)) ^ 4294901760ull) : 4294901760ull); }
int64_t sa_const_16_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_16_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 4095ull) < (uint64_t)(y - 4095ull)) ? (y - 4095ull) + (((uint64_t)(x + 4095ull)) ^ 4095ull) : 4095ull); }
int64_t sa_const_17_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_17_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 4096ull) < (uint64_t)(y - 4096ull)) ? (y - 4096ull) + (((uint64_t)(x + 4096ull)) ^ 4096ull) : 4096ull); }
int64_t sa_const_18_64(int64_t, int64_t, int64_t);
static u64 c_sa_const_18_64(uint64_t x, uint64_t y, uint64_t z) { (void)z; return (uint64_t)(((uint64_t)(x + 18446744073709547520ull) < (uint64_t)(y - 18446744073709547520ull)) ? (y - 18446744073709547520ull) + (((uint64_t)(x + 18446744073709547520ull)) ^ 18446744073709547520ull) : 18446744073709547520ull); }
int main(void) {
    static const u64 v[] = {0, 1, 2, 5, 127, 128, 255, 256, 32767, 32768, 65535, 65536, 0x7fffffff, 0x80000000, 0xffffffff, 0x100000000, 0x7fffffffffffffff, 0x8000000000000000, 0xffffffffffffff80, 0xffffffffffff8000, ~0ull};
    enum { N = sizeof v / sizeof *v };
    u64 s = 88172645463325252ull;
    for (int i = 0; i < N * N + 200; i++) {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17;
        u64 x = i < N * N ? v[i / N] : s, y = i < N * N ? v[i % N] : i & 1 ? s >> 20 : s * 31, z = s >> (i & 31);
        eq("sa_zero_zero_8", (u64)sa_zero_zero_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_zero_zero_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_zero_one_8", (u64)sa_zero_one_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_zero_one_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_zero_inc_8", (u64)sa_zero_inc_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_zero_inc_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_zero_neg_8", (u64)sa_zero_neg_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_zero_neg_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_one_one_8", (u64)sa_one_one_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_one_one_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_one_inc_8", (u64)sa_one_inc_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_one_inc_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_one_neg_8", (u64)sa_one_neg_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_one_neg_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_ones_one_8", (u64)sa_ones_one_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_ones_one_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_ones_ones_8", (u64)sa_ones_ones_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_ones_ones_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_ones_inc_8", (u64)sa_ones_inc_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_ones_inc_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_ones_neg_8", (u64)sa_ones_neg_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_ones_neg_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_inc_one_8", (u64)sa_inc_one_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_inc_one_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_inc_inc_8", (u64)sa_inc_inc_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_inc_inc_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_inc_neg_8", (u64)sa_inc_neg_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_inc_neg_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_not_one_8", (u64)sa_not_one_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_not_one_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_not_inc_8", (u64)sa_not_inc_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_not_inc_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_not_not_8", (u64)sa_not_not_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_not_not_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_not_neg_8", (u64)sa_not_neg_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_not_neg_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_neg_one_8", (u64)sa_neg_one_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_neg_one_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_neg_inc_8", (u64)sa_neg_inc_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_neg_inc_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_neg_neg_8", (u64)sa_neg_neg_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_neg_neg_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_shared_8", (u64)sa_shared_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_shared_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_many_8", (u64)sa_many_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_many_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_chain_8", (u64)sa_chain_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_chain_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_0_8", (u64)sa_const_0_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_0_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_1_8", (u64)sa_const_1_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_1_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_2_8", (u64)sa_const_2_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_2_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_3_8", (u64)sa_const_3_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_3_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_4_8", (u64)sa_const_4_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_4_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_5_8", (u64)sa_const_5_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_5_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_6_8", (u64)sa_const_6_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_6_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_7_8", (u64)sa_const_7_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_7_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_10_8", (u64)sa_const_10_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_10_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_const_13_8", (u64)sa_const_13_8((int8_t)x, (int8_t)y, (int8_t)z), c_sa_const_13_8((uint8_t)x, (uint8_t)y, (uint8_t)z));
        eq("sa_zero_zero_16", (u64)sa_zero_zero_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_zero_zero_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_zero_one_16", (u64)sa_zero_one_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_zero_one_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_zero_inc_16", (u64)sa_zero_inc_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_zero_inc_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_zero_neg_16", (u64)sa_zero_neg_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_zero_neg_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_one_one_16", (u64)sa_one_one_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_one_one_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_one_inc_16", (u64)sa_one_inc_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_one_inc_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_one_neg_16", (u64)sa_one_neg_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_one_neg_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_ones_one_16", (u64)sa_ones_one_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_ones_one_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_ones_ones_16", (u64)sa_ones_ones_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_ones_ones_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_ones_inc_16", (u64)sa_ones_inc_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_ones_inc_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_ones_neg_16", (u64)sa_ones_neg_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_ones_neg_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_inc_one_16", (u64)sa_inc_one_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_inc_one_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_inc_inc_16", (u64)sa_inc_inc_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_inc_inc_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_inc_neg_16", (u64)sa_inc_neg_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_inc_neg_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_not_one_16", (u64)sa_not_one_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_not_one_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_not_inc_16", (u64)sa_not_inc_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_not_inc_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_not_not_16", (u64)sa_not_not_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_not_not_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_not_neg_16", (u64)sa_not_neg_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_not_neg_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_neg_one_16", (u64)sa_neg_one_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_neg_one_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_neg_inc_16", (u64)sa_neg_inc_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_neg_inc_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_neg_neg_16", (u64)sa_neg_neg_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_neg_neg_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_shared_16", (u64)sa_shared_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_shared_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_many_16", (u64)sa_many_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_many_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_chain_16", (u64)sa_chain_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_chain_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_0_16", (u64)sa_const_0_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_0_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_1_16", (u64)sa_const_1_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_1_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_2_16", (u64)sa_const_2_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_2_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_3_16", (u64)sa_const_3_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_3_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_4_16", (u64)sa_const_4_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_4_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_5_16", (u64)sa_const_5_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_5_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_6_16", (u64)sa_const_6_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_6_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_7_16", (u64)sa_const_7_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_7_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_9_16", (u64)sa_const_9_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_9_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_10_16", (u64)sa_const_10_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_10_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_13_16", (u64)sa_const_13_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_13_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_16_16", (u64)sa_const_16_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_16_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_17_16", (u64)sa_const_17_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_17_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_const_18_16", (u64)sa_const_18_16((int16_t)x, (int16_t)y, (int16_t)z), c_sa_const_18_16((uint16_t)x, (uint16_t)y, (uint16_t)z));
        eq("sa_zero_zero_32", (u64)sa_zero_zero_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_zero_zero_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_zero_one_32", (u64)sa_zero_one_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_zero_one_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_zero_ones_32", (u64)sa_zero_ones_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_zero_ones_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_zero_inc_32", (u64)sa_zero_inc_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_zero_inc_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_zero_not_32", (u64)sa_zero_not_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_zero_not_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_zero_neg_32", (u64)sa_zero_neg_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_zero_neg_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_one_zero_32", (u64)sa_one_zero_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_one_zero_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_one_one_32", (u64)sa_one_one_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_one_one_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_one_ones_32", (u64)sa_one_ones_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_one_ones_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_one_inc_32", (u64)sa_one_inc_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_one_inc_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_one_not_32", (u64)sa_one_not_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_one_not_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_one_neg_32", (u64)sa_one_neg_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_one_neg_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_ones_zero_32", (u64)sa_ones_zero_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_ones_zero_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_ones_one_32", (u64)sa_ones_one_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_ones_one_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_ones_ones_32", (u64)sa_ones_ones_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_ones_ones_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_ones_inc_32", (u64)sa_ones_inc_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_ones_inc_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_ones_not_32", (u64)sa_ones_not_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_ones_not_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_ones_neg_32", (u64)sa_ones_neg_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_ones_neg_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_inc_zero_32", (u64)sa_inc_zero_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_inc_zero_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_inc_one_32", (u64)sa_inc_one_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_inc_one_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_inc_ones_32", (u64)sa_inc_ones_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_inc_ones_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_inc_inc_32", (u64)sa_inc_inc_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_inc_inc_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_inc_not_32", (u64)sa_inc_not_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_inc_not_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_inc_neg_32", (u64)sa_inc_neg_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_inc_neg_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_not_zero_32", (u64)sa_not_zero_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_not_zero_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_not_one_32", (u64)sa_not_one_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_not_one_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_not_ones_32", (u64)sa_not_ones_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_not_ones_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_not_inc_32", (u64)sa_not_inc_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_not_inc_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_not_not_32", (u64)sa_not_not_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_not_not_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_not_neg_32", (u64)sa_not_neg_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_not_neg_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_neg_zero_32", (u64)sa_neg_zero_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_neg_zero_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_neg_one_32", (u64)sa_neg_one_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_neg_one_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_neg_ones_32", (u64)sa_neg_ones_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_neg_ones_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_neg_inc_32", (u64)sa_neg_inc_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_neg_inc_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_neg_not_32", (u64)sa_neg_not_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_neg_not_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_neg_neg_32", (u64)sa_neg_neg_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_neg_neg_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_shared_32", (u64)sa_shared_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_shared_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_many_32", (u64)sa_many_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_many_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_chain_32", (u64)sa_chain_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_chain_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_0_32", (u64)sa_const_0_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_0_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_1_32", (u64)sa_const_1_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_1_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_2_32", (u64)sa_const_2_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_2_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_3_32", (u64)sa_const_3_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_3_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_4_32", (u64)sa_const_4_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_4_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_5_32", (u64)sa_const_5_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_5_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_6_32", (u64)sa_const_6_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_6_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_7_32", (u64)sa_const_7_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_7_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_9_32", (u64)sa_const_9_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_9_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_10_32", (u64)sa_const_10_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_10_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_13_32", (u64)sa_const_13_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_13_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_14_32", (u64)sa_const_14_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_14_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_15_32", (u64)sa_const_15_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_15_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_16_32", (u64)sa_const_16_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_16_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_17_32", (u64)sa_const_17_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_17_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_const_18_32", (u64)sa_const_18_32((int32_t)x, (int32_t)y, (int32_t)z), c_sa_const_18_32((uint32_t)x, (uint32_t)y, (uint32_t)z));
        eq("sa_zero_zero_64", (u64)sa_zero_zero_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_zero_zero_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_zero_one_64", (u64)sa_zero_one_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_zero_one_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_zero_ones_64", (u64)sa_zero_ones_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_zero_ones_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_zero_inc_64", (u64)sa_zero_inc_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_zero_inc_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_zero_not_64", (u64)sa_zero_not_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_zero_not_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_zero_neg_64", (u64)sa_zero_neg_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_zero_neg_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_one_zero_64", (u64)sa_one_zero_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_one_zero_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_one_one_64", (u64)sa_one_one_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_one_one_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_one_ones_64", (u64)sa_one_ones_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_one_ones_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_one_inc_64", (u64)sa_one_inc_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_one_inc_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_one_not_64", (u64)sa_one_not_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_one_not_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_one_neg_64", (u64)sa_one_neg_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_one_neg_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_ones_zero_64", (u64)sa_ones_zero_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_ones_zero_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_ones_one_64", (u64)sa_ones_one_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_ones_one_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_ones_ones_64", (u64)sa_ones_ones_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_ones_ones_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_ones_inc_64", (u64)sa_ones_inc_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_ones_inc_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_ones_not_64", (u64)sa_ones_not_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_ones_not_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_ones_neg_64", (u64)sa_ones_neg_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_ones_neg_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_inc_zero_64", (u64)sa_inc_zero_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_inc_zero_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_inc_one_64", (u64)sa_inc_one_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_inc_one_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_inc_ones_64", (u64)sa_inc_ones_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_inc_ones_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_inc_inc_64", (u64)sa_inc_inc_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_inc_inc_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_inc_not_64", (u64)sa_inc_not_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_inc_not_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_inc_neg_64", (u64)sa_inc_neg_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_inc_neg_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_not_zero_64", (u64)sa_not_zero_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_not_zero_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_not_one_64", (u64)sa_not_one_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_not_one_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_not_ones_64", (u64)sa_not_ones_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_not_ones_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_not_inc_64", (u64)sa_not_inc_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_not_inc_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_not_not_64", (u64)sa_not_not_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_not_not_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_not_neg_64", (u64)sa_not_neg_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_not_neg_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_neg_zero_64", (u64)sa_neg_zero_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_neg_zero_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_neg_one_64", (u64)sa_neg_one_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_neg_one_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_neg_ones_64", (u64)sa_neg_ones_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_neg_ones_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_neg_inc_64", (u64)sa_neg_inc_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_neg_inc_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_neg_not_64", (u64)sa_neg_not_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_neg_not_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_neg_neg_64", (u64)sa_neg_neg_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_neg_neg_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_shared_64", (u64)sa_shared_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_shared_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_many_64", (u64)sa_many_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_many_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_chain_64", (u64)sa_chain_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_chain_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_0_64", (u64)sa_const_0_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_0_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_1_64", (u64)sa_const_1_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_1_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_2_64", (u64)sa_const_2_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_2_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_3_64", (u64)sa_const_3_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_3_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_4_64", (u64)sa_const_4_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_4_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_5_64", (u64)sa_const_5_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_5_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_6_64", (u64)sa_const_6_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_6_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_7_64", (u64)sa_const_7_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_7_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_8_64", (u64)sa_const_8_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_8_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_9_64", (u64)sa_const_9_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_9_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_10_64", (u64)sa_const_10_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_10_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_11_64", (u64)sa_const_11_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_11_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_12_64", (u64)sa_const_12_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_12_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_13_64", (u64)sa_const_13_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_13_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_14_64", (u64)sa_const_14_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_14_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_15_64", (u64)sa_const_15_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_15_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_16_64", (u64)sa_const_16_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_16_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_17_64", (u64)sa_const_17_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_17_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
        eq("sa_const_18_64", (u64)sa_const_18_64((int64_t)x, (int64_t)y, (int64_t)z), c_sa_const_18_64((uint64_t)x, (uint64_t)y, (uint64_t)z));
    }
    printf("select_arms: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
