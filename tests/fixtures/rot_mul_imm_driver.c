// Independent C oracle for tests/fixtures/rot_mul_imm.hir (generated). HIR §5: rotate amounts are
// taken modulo the width and never trap; products wrap. Every function runs on 64 inputs.
#include <stdint.h>
#include <stdio.h>

extern uint8_t rotl_i8_0(uint8_t);
extern uint8_t rotl_i8_1(uint8_t);
extern uint8_t rotl_i8_2(uint8_t);
extern uint8_t rotl_i8_3(uint8_t);
extern uint8_t rotl_i8_4(uint8_t);
extern uint8_t rotl_i8_5(uint8_t);
extern uint8_t rotl_i8_6(uint8_t);
extern uint8_t rotr_i8_0(uint8_t);
extern uint8_t rotr_i8_1(uint8_t);
extern uint8_t rotr_i8_2(uint8_t);
extern uint8_t rotr_i8_3(uint8_t);
extern uint8_t rotr_i8_4(uint8_t);
extern uint8_t rotr_i8_5(uint8_t);
extern uint8_t rotr_i8_6(uint8_t);
extern uint8_t mul_i8_0(uint8_t);
extern uint8_t mul_i8_1(uint8_t);
extern uint8_t mul_i8_2(uint8_t);
extern uint8_t mul_i8_3(uint8_t);
extern uint8_t mul_i8_4(uint8_t);
extern uint8_t mul_i8_5(uint8_t);
extern uint8_t mul_i8_6(uint8_t);
extern uint8_t mul_i8_c(uint8_t);
extern uint16_t rotl_i16_0(uint16_t);
extern uint16_t rotl_i16_1(uint16_t);
extern uint16_t rotl_i16_2(uint16_t);
extern uint16_t rotl_i16_3(uint16_t);
extern uint16_t rotl_i16_4(uint16_t);
extern uint16_t rotl_i16_5(uint16_t);
extern uint16_t rotl_i16_6(uint16_t);
extern uint16_t rotr_i16_0(uint16_t);
extern uint16_t rotr_i16_1(uint16_t);
extern uint16_t rotr_i16_2(uint16_t);
extern uint16_t rotr_i16_3(uint16_t);
extern uint16_t rotr_i16_4(uint16_t);
extern uint16_t rotr_i16_5(uint16_t);
extern uint16_t rotr_i16_6(uint16_t);
extern uint16_t mul_i16_0(uint16_t);
extern uint16_t mul_i16_1(uint16_t);
extern uint16_t mul_i16_2(uint16_t);
extern uint16_t mul_i16_3(uint16_t);
extern uint16_t mul_i16_4(uint16_t);
extern uint16_t mul_i16_5(uint16_t);
extern uint16_t mul_i16_6(uint16_t);
extern uint16_t mul_i16_c(uint16_t);
extern uint32_t rotl_i32_0(uint32_t);
extern uint32_t rotl_i32_1(uint32_t);
extern uint32_t rotl_i32_2(uint32_t);
extern uint32_t rotl_i32_3(uint32_t);
extern uint32_t rotl_i32_4(uint32_t);
extern uint32_t rotl_i32_5(uint32_t);
extern uint32_t rotl_i32_6(uint32_t);
extern uint32_t rotr_i32_0(uint32_t);
extern uint32_t rotr_i32_1(uint32_t);
extern uint32_t rotr_i32_2(uint32_t);
extern uint32_t rotr_i32_3(uint32_t);
extern uint32_t rotr_i32_4(uint32_t);
extern uint32_t rotr_i32_5(uint32_t);
extern uint32_t rotr_i32_6(uint32_t);
extern uint32_t mul_i32_0(uint32_t);
extern uint32_t mul_i32_1(uint32_t);
extern uint32_t mul_i32_2(uint32_t);
extern uint32_t mul_i32_3(uint32_t);
extern uint32_t mul_i32_4(uint32_t);
extern uint32_t mul_i32_5(uint32_t);
extern uint32_t mul_i32_6(uint32_t);
extern uint32_t mul_i32_c(uint32_t);
extern uint64_t rotl_i64_0(uint64_t);
extern uint64_t rotl_i64_1(uint64_t);
extern uint64_t rotl_i64_2(uint64_t);
extern uint64_t rotl_i64_3(uint64_t);
extern uint64_t rotl_i64_4(uint64_t);
extern uint64_t rotl_i64_5(uint64_t);
extern uint64_t rotl_i64_6(uint64_t);
extern uint64_t rotr_i64_0(uint64_t);
extern uint64_t rotr_i64_1(uint64_t);
extern uint64_t rotr_i64_2(uint64_t);
extern uint64_t rotr_i64_3(uint64_t);
extern uint64_t rotr_i64_4(uint64_t);
extern uint64_t rotr_i64_5(uint64_t);
extern uint64_t rotr_i64_6(uint64_t);
extern uint64_t mul_i64_0(uint64_t);
extern uint64_t mul_i64_1(uint64_t);
extern uint64_t mul_i64_2(uint64_t);
extern uint64_t mul_i64_3(uint64_t);
extern uint64_t mul_i64_4(uint64_t);
extern uint64_t mul_i64_5(uint64_t);
extern uint64_t mul_i64_6(uint64_t);
extern uint64_t mul_i64_c(uint64_t);
static uint64_t st = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { st ^= st << 13; st ^= st >> 7; st ^= st << 17; return st; }
int main(void) {
    long checks = 0, fails = 0;
    for (int it = 0; it < 64; it++) {
        uint64_t v = it == 0 ? 0 : it == 1 ? ~0ull : it == 2 ? 0x8000000000000000ull : it == 3 ? 0x80808080u : rnd();
        { uint8_t x = (uint8_t)v, got = rotl_i8_0(x), want = (uint8_t)(x); checks++; if (got != want) { fails++; printf("rotl_i8_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotl_i8_1(x), want = (uint8_t)((uint8_t)(x << 1) | (x >> 7)); checks++; if (got != want) { fails++; printf("rotl_i8_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotl_i8_2(x), want = (uint8_t)((uint8_t)(x << 1) | (x >> 7)); checks++; if (got != want) { fails++; printf("rotl_i8_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotl_i8_3(x), want = (uint8_t)((uint8_t)(x << 7) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotl_i8_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotl_i8_4(x), want = (uint8_t)(x); checks++; if (got != want) { fails++; printf("rotl_i8_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotl_i8_5(x), want = (uint8_t)((uint8_t)(x << 5) | (x >> 3)); checks++; if (got != want) { fails++; printf("rotl_i8_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotl_i8_6(x), want = (uint8_t)((uint8_t)(x << 7) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotl_i8_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotr_i8_0(x), want = (uint8_t)(x); checks++; if (got != want) { fails++; printf("rotr_i8_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotr_i8_1(x), want = (uint8_t)((uint8_t)(x << 7) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotr_i8_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotr_i8_2(x), want = (uint8_t)((uint8_t)(x << 7) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotr_i8_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotr_i8_3(x), want = (uint8_t)((uint8_t)(x << 1) | (x >> 7)); checks++; if (got != want) { fails++; printf("rotr_i8_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotr_i8_4(x), want = (uint8_t)(x); checks++; if (got != want) { fails++; printf("rotr_i8_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotr_i8_5(x), want = (uint8_t)((uint8_t)(x << 3) | (x >> 5)); checks++; if (got != want) { fails++; printf("rotr_i8_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = rotr_i8_6(x), want = (uint8_t)((uint8_t)(x << 1) | (x >> 7)); checks++; if (got != want) { fails++; printf("rotr_i8_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = mul_i8_0(x), want = (uint8_t)((uint64_t)x * (uint8_t)0ull); checks++; if (got != want) { fails++; printf("mul_i8_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = mul_i8_1(x), want = (uint8_t)((uint64_t)x * (uint8_t)1ull); checks++; if (got != want) { fails++; printf("mul_i8_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = mul_i8_2(x), want = (uint8_t)((uint64_t)x * (uint8_t)2ull); checks++; if (got != want) { fails++; printf("mul_i8_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = mul_i8_3(x), want = (uint8_t)((uint64_t)x * (uint8_t)8ull); checks++; if (got != want) { fails++; printf("mul_i8_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = mul_i8_4(x), want = (uint8_t)((uint64_t)x * (uint8_t)6ull); checks++; if (got != want) { fails++; printf("mul_i8_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = mul_i8_5(x), want = (uint8_t)((uint64_t)x * (uint8_t)255ull); checks++; if (got != want) { fails++; printf("mul_i8_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = mul_i8_6(x), want = (uint8_t)((uint64_t)x * (uint8_t)128ull); checks++; if (got != want) { fails++; printf("mul_i8_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v, got = mul_i8_c(x), want = (uint8_t)((uint64_t)x * 16u); checks++; if (got != want) { fails++; printf("mul_i8_c x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotl_i16_0(x), want = (uint16_t)(x); checks++; if (got != want) { fails++; printf("rotl_i16_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotl_i16_1(x), want = (uint16_t)((uint16_t)(x << 1) | (x >> 15)); checks++; if (got != want) { fails++; printf("rotl_i16_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotl_i16_2(x), want = (uint16_t)((uint16_t)(x << 5) | (x >> 11)); checks++; if (got != want) { fails++; printf("rotl_i16_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotl_i16_3(x), want = (uint16_t)((uint16_t)(x << 15) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotl_i16_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotl_i16_4(x), want = (uint16_t)(x); checks++; if (got != want) { fails++; printf("rotl_i16_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotl_i16_5(x), want = (uint16_t)((uint16_t)(x << 5) | (x >> 11)); checks++; if (got != want) { fails++; printf("rotl_i16_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotl_i16_6(x), want = (uint16_t)((uint16_t)(x << 15) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotl_i16_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotr_i16_0(x), want = (uint16_t)(x); checks++; if (got != want) { fails++; printf("rotr_i16_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotr_i16_1(x), want = (uint16_t)((uint16_t)(x << 15) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotr_i16_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotr_i16_2(x), want = (uint16_t)((uint16_t)(x << 11) | (x >> 5)); checks++; if (got != want) { fails++; printf("rotr_i16_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotr_i16_3(x), want = (uint16_t)((uint16_t)(x << 1) | (x >> 15)); checks++; if (got != want) { fails++; printf("rotr_i16_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotr_i16_4(x), want = (uint16_t)(x); checks++; if (got != want) { fails++; printf("rotr_i16_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotr_i16_5(x), want = (uint16_t)((uint16_t)(x << 11) | (x >> 5)); checks++; if (got != want) { fails++; printf("rotr_i16_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = rotr_i16_6(x), want = (uint16_t)((uint16_t)(x << 1) | (x >> 15)); checks++; if (got != want) { fails++; printf("rotr_i16_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = mul_i16_0(x), want = (uint16_t)((uint64_t)x * (uint16_t)0ull); checks++; if (got != want) { fails++; printf("mul_i16_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = mul_i16_1(x), want = (uint16_t)((uint64_t)x * (uint16_t)1ull); checks++; if (got != want) { fails++; printf("mul_i16_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = mul_i16_2(x), want = (uint16_t)((uint64_t)x * (uint16_t)2ull); checks++; if (got != want) { fails++; printf("mul_i16_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = mul_i16_3(x), want = (uint16_t)((uint64_t)x * (uint16_t)8ull); checks++; if (got != want) { fails++; printf("mul_i16_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = mul_i16_4(x), want = (uint16_t)((uint64_t)x * (uint16_t)6ull); checks++; if (got != want) { fails++; printf("mul_i16_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = mul_i16_5(x), want = (uint16_t)((uint64_t)x * (uint16_t)65535ull); checks++; if (got != want) { fails++; printf("mul_i16_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = mul_i16_6(x), want = (uint16_t)((uint64_t)x * (uint16_t)32768ull); checks++; if (got != want) { fails++; printf("mul_i16_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v, got = mul_i16_c(x), want = (uint16_t)((uint64_t)x * 16u); checks++; if (got != want) { fails++; printf("mul_i16_c x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotl_i32_0(x), want = (uint32_t)(x); checks++; if (got != want) { fails++; printf("rotl_i32_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotl_i32_1(x), want = (uint32_t)((uint32_t)(x << 1) | (x >> 31)); checks++; if (got != want) { fails++; printf("rotl_i32_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotl_i32_2(x), want = (uint32_t)((uint32_t)(x << 13) | (x >> 19)); checks++; if (got != want) { fails++; printf("rotl_i32_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotl_i32_3(x), want = (uint32_t)((uint32_t)(x << 31) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotl_i32_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotl_i32_4(x), want = (uint32_t)(x); checks++; if (got != want) { fails++; printf("rotl_i32_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotl_i32_5(x), want = (uint32_t)((uint32_t)(x << 5) | (x >> 27)); checks++; if (got != want) { fails++; printf("rotl_i32_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotl_i32_6(x), want = (uint32_t)((uint32_t)(x << 31) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotl_i32_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotr_i32_0(x), want = (uint32_t)(x); checks++; if (got != want) { fails++; printf("rotr_i32_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotr_i32_1(x), want = (uint32_t)((uint32_t)(x << 31) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotr_i32_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotr_i32_2(x), want = (uint32_t)((uint32_t)(x << 19) | (x >> 13)); checks++; if (got != want) { fails++; printf("rotr_i32_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotr_i32_3(x), want = (uint32_t)((uint32_t)(x << 1) | (x >> 31)); checks++; if (got != want) { fails++; printf("rotr_i32_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotr_i32_4(x), want = (uint32_t)(x); checks++; if (got != want) { fails++; printf("rotr_i32_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotr_i32_5(x), want = (uint32_t)((uint32_t)(x << 27) | (x >> 5)); checks++; if (got != want) { fails++; printf("rotr_i32_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = rotr_i32_6(x), want = (uint32_t)((uint32_t)(x << 1) | (x >> 31)); checks++; if (got != want) { fails++; printf("rotr_i32_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = mul_i32_0(x), want = (uint32_t)((uint64_t)x * (uint32_t)0ull); checks++; if (got != want) { fails++; printf("mul_i32_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = mul_i32_1(x), want = (uint32_t)((uint64_t)x * (uint32_t)1ull); checks++; if (got != want) { fails++; printf("mul_i32_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = mul_i32_2(x), want = (uint32_t)((uint64_t)x * (uint32_t)2ull); checks++; if (got != want) { fails++; printf("mul_i32_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = mul_i32_3(x), want = (uint32_t)((uint64_t)x * (uint32_t)8ull); checks++; if (got != want) { fails++; printf("mul_i32_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = mul_i32_4(x), want = (uint32_t)((uint64_t)x * (uint32_t)6ull); checks++; if (got != want) { fails++; printf("mul_i32_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = mul_i32_5(x), want = (uint32_t)((uint64_t)x * (uint32_t)4294967295ull); checks++; if (got != want) { fails++; printf("mul_i32_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = mul_i32_6(x), want = (uint32_t)((uint64_t)x * (uint32_t)2147483648ull); checks++; if (got != want) { fails++; printf("mul_i32_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t x = (uint32_t)v, got = mul_i32_c(x), want = (uint32_t)((uint64_t)x * 16u); checks++; if (got != want) { fails++; printf("mul_i32_c x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotl_i64_0(x), want = (uint64_t)(x); checks++; if (got != want) { fails++; printf("rotl_i64_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotl_i64_1(x), want = (uint64_t)((uint64_t)(x << 1) | (x >> 63)); checks++; if (got != want) { fails++; printf("rotl_i64_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotl_i64_2(x), want = (uint64_t)((uint64_t)(x << 29) | (x >> 35)); checks++; if (got != want) { fails++; printf("rotl_i64_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotl_i64_3(x), want = (uint64_t)((uint64_t)(x << 63) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotl_i64_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotl_i64_4(x), want = (uint64_t)(x); checks++; if (got != want) { fails++; printf("rotl_i64_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotl_i64_5(x), want = (uint64_t)((uint64_t)(x << 5) | (x >> 59)); checks++; if (got != want) { fails++; printf("rotl_i64_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotl_i64_6(x), want = (uint64_t)((uint64_t)(x << 63) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotl_i64_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotr_i64_0(x), want = (uint64_t)(x); checks++; if (got != want) { fails++; printf("rotr_i64_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotr_i64_1(x), want = (uint64_t)((uint64_t)(x << 63) | (x >> 1)); checks++; if (got != want) { fails++; printf("rotr_i64_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotr_i64_2(x), want = (uint64_t)((uint64_t)(x << 35) | (x >> 29)); checks++; if (got != want) { fails++; printf("rotr_i64_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotr_i64_3(x), want = (uint64_t)((uint64_t)(x << 1) | (x >> 63)); checks++; if (got != want) { fails++; printf("rotr_i64_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotr_i64_4(x), want = (uint64_t)(x); checks++; if (got != want) { fails++; printf("rotr_i64_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotr_i64_5(x), want = (uint64_t)((uint64_t)(x << 59) | (x >> 5)); checks++; if (got != want) { fails++; printf("rotr_i64_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = rotr_i64_6(x), want = (uint64_t)((uint64_t)(x << 1) | (x >> 63)); checks++; if (got != want) { fails++; printf("rotr_i64_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = mul_i64_0(x), want = (uint64_t)((uint64_t)x * (uint64_t)0ull); checks++; if (got != want) { fails++; printf("mul_i64_0 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = mul_i64_1(x), want = (uint64_t)((uint64_t)x * (uint64_t)1ull); checks++; if (got != want) { fails++; printf("mul_i64_1 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = mul_i64_2(x), want = (uint64_t)((uint64_t)x * (uint64_t)2ull); checks++; if (got != want) { fails++; printf("mul_i64_2 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = mul_i64_3(x), want = (uint64_t)((uint64_t)x * (uint64_t)8ull); checks++; if (got != want) { fails++; printf("mul_i64_3 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = mul_i64_4(x), want = (uint64_t)((uint64_t)x * (uint64_t)6ull); checks++; if (got != want) { fails++; printf("mul_i64_4 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = mul_i64_5(x), want = (uint64_t)((uint64_t)x * (uint64_t)18446744073709551615ull); checks++; if (got != want) { fails++; printf("mul_i64_5 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = mul_i64_6(x), want = (uint64_t)((uint64_t)x * (uint64_t)9223372036854775808ull); checks++; if (got != want) { fails++; printf("mul_i64_6 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = (uint64_t)v, got = mul_i64_c(x), want = (uint64_t)((uint64_t)x * 16u); checks++; if (got != want) { fails++; printf("mul_i64_c x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
    }
    printf("rot_mul_imm: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
