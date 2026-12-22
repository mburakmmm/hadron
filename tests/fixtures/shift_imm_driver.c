// Independent C oracle for tests/fixtures/shift_imm.hir (generated). HIR §5: shift amounts are
// unsigned; an amount >= the width traps. `./bin` checks every in-range function on 64 inputs
// per width; `./bin trap K` calls the K-th out-of-range function, which must trap.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

extern int8_t shl_i8_0(int8_t);
extern int8_t shl_i8_1(int8_t);
extern int8_t shl_i8_3(int8_t);
extern int8_t shl_i8_7(int8_t);
extern int8_t shl_i8_cv(int8_t);
extern int8_t lshr_i8_0(int8_t);
extern int8_t lshr_i8_1(int8_t);
extern int8_t lshr_i8_3(int8_t);
extern int8_t lshr_i8_7(int8_t);
extern int8_t lshr_i8_cv(int8_t);
extern int8_t ashr_i8_0(int8_t);
extern int8_t ashr_i8_1(int8_t);
extern int8_t ashr_i8_3(int8_t);
extern int8_t ashr_i8_7(int8_t);
extern int8_t ashr_i8_cv(int8_t);
extern int16_t shl_i16_0(int16_t);
extern int16_t shl_i16_1(int16_t);
extern int16_t shl_i16_3(int16_t);
extern int16_t shl_i16_15(int16_t);
extern int16_t shl_i16_cv(int16_t);
extern int16_t lshr_i16_0(int16_t);
extern int16_t lshr_i16_1(int16_t);
extern int16_t lshr_i16_3(int16_t);
extern int16_t lshr_i16_15(int16_t);
extern int16_t lshr_i16_cv(int16_t);
extern int16_t ashr_i16_0(int16_t);
extern int16_t ashr_i16_1(int16_t);
extern int16_t ashr_i16_3(int16_t);
extern int16_t ashr_i16_15(int16_t);
extern int16_t ashr_i16_cv(int16_t);
extern int32_t shl_i32_0(int32_t);
extern int32_t shl_i32_1(int32_t);
extern int32_t shl_i32_3(int32_t);
extern int32_t shl_i32_31(int32_t);
extern int32_t shl_i32_cv(int32_t);
extern int32_t lshr_i32_0(int32_t);
extern int32_t lshr_i32_1(int32_t);
extern int32_t lshr_i32_3(int32_t);
extern int32_t lshr_i32_31(int32_t);
extern int32_t lshr_i32_cv(int32_t);
extern int32_t ashr_i32_0(int32_t);
extern int32_t ashr_i32_1(int32_t);
extern int32_t ashr_i32_3(int32_t);
extern int32_t ashr_i32_31(int32_t);
extern int32_t ashr_i32_cv(int32_t);
extern int64_t shl_i64_0(int64_t);
extern int64_t shl_i64_1(int64_t);
extern int64_t shl_i64_3(int64_t);
extern int64_t shl_i64_63(int64_t);
extern int64_t shl_i64_cv(int64_t);
extern int64_t lshr_i64_0(int64_t);
extern int64_t lshr_i64_1(int64_t);
extern int64_t lshr_i64_3(int64_t);
extern int64_t lshr_i64_63(int64_t);
extern int64_t lshr_i64_cv(int64_t);
extern int64_t ashr_i64_0(int64_t);
extern int64_t ashr_i64_1(int64_t);
extern int64_t ashr_i64_3(int64_t);
extern int64_t ashr_i64_63(int64_t);
extern int64_t ashr_i64_cv(int64_t);
extern int64_t xs64(int64_t);
extern uint8_t shlshr_i8(int8_t);
extern int64_t shlzext_i8(int8_t);
extern uint16_t shlshr_i16(int16_t);
extern int64_t shlzext_i16(int16_t);
extern uint8_t oob_shl_i8(uint8_t);
extern uint8_t oob_lshr_i8(uint8_t);
extern uint8_t oob_ashr_i8(uint8_t);
extern uint16_t oob_shl_i16(uint16_t);
extern uint16_t oob_lshr_i16(uint16_t);
extern uint16_t oob_ashr_i16(uint16_t);
extern uint32_t oob_shl_i32(uint32_t);
extern uint32_t oob_lshr_i32(uint32_t);
extern uint32_t oob_ashr_i32(uint32_t);
extern uint64_t oob_shl_i64(uint64_t);
extern uint64_t oob_lshr_i64(uint64_t);
extern uint64_t oob_ashr_i64(uint64_t);
static uint64_t st = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { st ^= st << 13; st ^= st >> 7; st ^= st << 17; return st; }
int main(int argc, char **argv) {
    if (argc == 3) {
        int k = atoi(argv[2]);
        volatile uint64_t sink = 0;
        switch (k) {
        case 0: sink = oob_shl_i8((uint8_t)0x5a); break;
        case 1: sink = oob_lshr_i8((uint8_t)0x5a); break;
        case 2: sink = oob_ashr_i8((uint8_t)0x5a); break;
        case 3: sink = oob_shl_i16((uint16_t)0x5a); break;
        case 4: sink = oob_lshr_i16((uint16_t)0x5a); break;
        case 5: sink = oob_ashr_i16((uint16_t)0x5a); break;
        case 6: sink = oob_shl_i32((uint32_t)0x5a); break;
        case 7: sink = oob_lshr_i32((uint32_t)0x5a); break;
        case 8: sink = oob_ashr_i32((uint32_t)0x5a); break;
        case 9: sink = oob_shl_i64((uint64_t)0x5a); break;
        case 10: sink = oob_lshr_i64((uint64_t)0x5a); break;
        case 11: sink = oob_ashr_i64((uint64_t)0x5a); break;
        default: return 2;
        }
        printf("no trap %d %llu\n", k, (unsigned long long)sink);
        return 3;
    }
    long checks = 0, fails = 0;
    for (int it = 0; it < 64; it++) {
        uint64_t v = rnd();
        if (it == 0) v = 0; if (it == 1) v = ~0ull; if (it == 2) v = 0x8000000000000000ull; if (it == 3) v = 0x80808080u;
        { uint8_t got = (uint8_t)shl_i8_0((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v << 0); checks++; if (got != want) { fails++; printf("shl_i8_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)shl_i8_1((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v << 1); checks++; if (got != want) { fails++; printf("shl_i8_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)shl_i8_3((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v << 3); checks++; if (got != want) { fails++; printf("shl_i8_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)shl_i8_7((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v << 7); checks++; if (got != want) { fails++; printf("shl_i8_7 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)shl_i8_cv((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v << 5); checks++; if (got != want) { fails++; printf("shl_i8_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)lshr_i8_0((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v >> 0); checks++; if (got != want) { fails++; printf("lshr_i8_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)lshr_i8_1((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v >> 1); checks++; if (got != want) { fails++; printf("lshr_i8_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)lshr_i8_3((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v >> 3); checks++; if (got != want) { fails++; printf("lshr_i8_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)lshr_i8_7((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v >> 7); checks++; if (got != want) { fails++; printf("lshr_i8_7 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)lshr_i8_cv((int8_t)(uint8_t)v), want = (uint8_t)((uint8_t)v >> 5); checks++; if (got != want) { fails++; printf("lshr_i8_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)ashr_i8_0((int8_t)(uint8_t)v), want = (uint8_t)((int8_t)(uint8_t)v >> 0); checks++; if (got != want) { fails++; printf("ashr_i8_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)ashr_i8_1((int8_t)(uint8_t)v), want = (uint8_t)((int8_t)(uint8_t)v >> 1); checks++; if (got != want) { fails++; printf("ashr_i8_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)ashr_i8_3((int8_t)(uint8_t)v), want = (uint8_t)((int8_t)(uint8_t)v >> 3); checks++; if (got != want) { fails++; printf("ashr_i8_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)ashr_i8_7((int8_t)(uint8_t)v), want = (uint8_t)((int8_t)(uint8_t)v >> 7); checks++; if (got != want) { fails++; printf("ashr_i8_7 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t got = (uint8_t)ashr_i8_cv((int8_t)(uint8_t)v), want = (uint8_t)((int8_t)(uint8_t)v >> 5); checks++; if (got != want) { fails++; printf("ashr_i8_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint8_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)shl_i16_0((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v << 0); checks++; if (got != want) { fails++; printf("shl_i16_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)shl_i16_1((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v << 1); checks++; if (got != want) { fails++; printf("shl_i16_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)shl_i16_3((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v << 3); checks++; if (got != want) { fails++; printf("shl_i16_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)shl_i16_15((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v << 15); checks++; if (got != want) { fails++; printf("shl_i16_15 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)shl_i16_cv((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v << 9); checks++; if (got != want) { fails++; printf("shl_i16_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)lshr_i16_0((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v >> 0); checks++; if (got != want) { fails++; printf("lshr_i16_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)lshr_i16_1((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v >> 1); checks++; if (got != want) { fails++; printf("lshr_i16_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)lshr_i16_3((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v >> 3); checks++; if (got != want) { fails++; printf("lshr_i16_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)lshr_i16_15((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v >> 15); checks++; if (got != want) { fails++; printf("lshr_i16_15 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)lshr_i16_cv((int16_t)(uint16_t)v), want = (uint16_t)((uint16_t)v >> 9); checks++; if (got != want) { fails++; printf("lshr_i16_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)ashr_i16_0((int16_t)(uint16_t)v), want = (uint16_t)((int16_t)(uint16_t)v >> 0); checks++; if (got != want) { fails++; printf("ashr_i16_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)ashr_i16_1((int16_t)(uint16_t)v), want = (uint16_t)((int16_t)(uint16_t)v >> 1); checks++; if (got != want) { fails++; printf("ashr_i16_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)ashr_i16_3((int16_t)(uint16_t)v), want = (uint16_t)((int16_t)(uint16_t)v >> 3); checks++; if (got != want) { fails++; printf("ashr_i16_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)ashr_i16_15((int16_t)(uint16_t)v), want = (uint16_t)((int16_t)(uint16_t)v >> 15); checks++; if (got != want) { fails++; printf("ashr_i16_15 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t got = (uint16_t)ashr_i16_cv((int16_t)(uint16_t)v), want = (uint16_t)((int16_t)(uint16_t)v >> 9); checks++; if (got != want) { fails++; printf("ashr_i16_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint16_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)shl_i32_0((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v << 0); checks++; if (got != want) { fails++; printf("shl_i32_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)shl_i32_1((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v << 1); checks++; if (got != want) { fails++; printf("shl_i32_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)shl_i32_3((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v << 3); checks++; if (got != want) { fails++; printf("shl_i32_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)shl_i32_31((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v << 31); checks++; if (got != want) { fails++; printf("shl_i32_31 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)shl_i32_cv((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v << 17); checks++; if (got != want) { fails++; printf("shl_i32_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)lshr_i32_0((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v >> 0); checks++; if (got != want) { fails++; printf("lshr_i32_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)lshr_i32_1((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v >> 1); checks++; if (got != want) { fails++; printf("lshr_i32_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)lshr_i32_3((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v >> 3); checks++; if (got != want) { fails++; printf("lshr_i32_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)lshr_i32_31((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v >> 31); checks++; if (got != want) { fails++; printf("lshr_i32_31 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)lshr_i32_cv((int32_t)(uint32_t)v), want = (uint32_t)((uint32_t)v >> 17); checks++; if (got != want) { fails++; printf("lshr_i32_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)ashr_i32_0((int32_t)(uint32_t)v), want = (uint32_t)((int32_t)(uint32_t)v >> 0); checks++; if (got != want) { fails++; printf("ashr_i32_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)ashr_i32_1((int32_t)(uint32_t)v), want = (uint32_t)((int32_t)(uint32_t)v >> 1); checks++; if (got != want) { fails++; printf("ashr_i32_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)ashr_i32_3((int32_t)(uint32_t)v), want = (uint32_t)((int32_t)(uint32_t)v >> 3); checks++; if (got != want) { fails++; printf("ashr_i32_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)ashr_i32_31((int32_t)(uint32_t)v), want = (uint32_t)((int32_t)(uint32_t)v >> 31); checks++; if (got != want) { fails++; printf("ashr_i32_31 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint32_t got = (uint32_t)ashr_i32_cv((int32_t)(uint32_t)v), want = (uint32_t)((int32_t)(uint32_t)v >> 17); checks++; if (got != want) { fails++; printf("ashr_i32_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint32_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)shl_i64_0((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v << 0); checks++; if (got != want) { fails++; printf("shl_i64_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)shl_i64_1((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v << 1); checks++; if (got != want) { fails++; printf("shl_i64_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)shl_i64_3((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v << 3); checks++; if (got != want) { fails++; printf("shl_i64_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)shl_i64_63((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v << 63); checks++; if (got != want) { fails++; printf("shl_i64_63 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)shl_i64_cv((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v << 33); checks++; if (got != want) { fails++; printf("shl_i64_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)lshr_i64_0((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v >> 0); checks++; if (got != want) { fails++; printf("lshr_i64_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)lshr_i64_1((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v >> 1); checks++; if (got != want) { fails++; printf("lshr_i64_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)lshr_i64_3((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v >> 3); checks++; if (got != want) { fails++; printf("lshr_i64_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)lshr_i64_63((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v >> 63); checks++; if (got != want) { fails++; printf("lshr_i64_63 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)lshr_i64_cv((int64_t)(uint64_t)v), want = (uint64_t)((uint64_t)v >> 33); checks++; if (got != want) { fails++; printf("lshr_i64_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)ashr_i64_0((int64_t)(uint64_t)v), want = (uint64_t)((int64_t)(uint64_t)v >> 0); checks++; if (got != want) { fails++; printf("ashr_i64_0 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)ashr_i64_1((int64_t)(uint64_t)v), want = (uint64_t)((int64_t)(uint64_t)v >> 1); checks++; if (got != want) { fails++; printf("ashr_i64_1 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)ashr_i64_3((int64_t)(uint64_t)v), want = (uint64_t)((int64_t)(uint64_t)v >> 3); checks++; if (got != want) { fails++; printf("ashr_i64_3 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)ashr_i64_63((int64_t)(uint64_t)v), want = (uint64_t)((int64_t)(uint64_t)v >> 63); checks++; if (got != want) { fails++; printf("ashr_i64_63 x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t got = (uint64_t)ashr_i64_cv((int64_t)(uint64_t)v), want = (uint64_t)((int64_t)(uint64_t)v >> 33); checks++; if (got != want) { fails++; printf("ashr_i64_cv x=%llx got=%llx want=%llx\n", (unsigned long long)(uint64_t)v, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v; uint64_t got = (uint64_t)(uint8_t)shlshr_i8((int8_t)x), want = (uint64_t)(uint8_t)((uint8_t)((uint8_t)((uint8_t)x << 3) >> 3)); checks++; if (got != want) { fails++; printf("shlshr_i8 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint8_t x = (uint8_t)v; uint64_t got = (uint64_t)(int64_t)shlzext_i8((int8_t)x), want = (uint64_t)(int64_t)((uint64_t)(uint8_t)((uint8_t)x << 5)); checks++; if (got != want) { fails++; printf("shlzext_i8 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v; uint64_t got = (uint64_t)(uint16_t)shlshr_i16((int16_t)x), want = (uint64_t)(uint16_t)((uint16_t)((uint16_t)((uint16_t)x << 3) >> 3)); checks++; if (got != want) { fails++; printf("shlshr_i16 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint16_t x = (uint16_t)v; uint64_t got = (uint64_t)(int64_t)shlzext_i16((int16_t)x), want = (uint64_t)(int64_t)((uint64_t)(uint16_t)((uint16_t)x << 5)); checks++; if (got != want) { fails++; printf("shlzext_i16 x=%llx got=%llx want=%llx\n", (unsigned long long)x, (unsigned long long)got, (unsigned long long)want); } }
        { uint64_t x = v, y = x ^ (x >> 12); y ^= y << 25; y ^= y >> 27; checks++; if ((uint64_t)xs64((int64_t)v) != y) { fails++; printf("xs64\n"); } }
    }
    printf("shift_imm: %ld checks, %ld failures, %d trap cases\n", checks, fails, 12);
    return fails != 0;
}
