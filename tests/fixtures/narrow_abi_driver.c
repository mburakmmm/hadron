// Independent bidirectional C oracle for tests/fixtures/narrow_abi.hir.
// Tests C -> Hadron -> C returns, Hadron -> C direct & indirect calls, narrow
// C returns consumed by zext/sext/lshr in Hadron, and 9+ stack arguments.
#include <stdint.h>
#include <stdio.h>

extern int8_t ret_s8(int8_t);
extern uint8_t ret_u8(uint8_t);
extern int16_t ret_s16(int16_t);
extern uint16_t ret_u16(uint16_t);

extern int8_t ret_s8_masked(int32_t);
extern uint8_t ret_u8_masked(int32_t);
extern int16_t ret_s16_masked(int32_t);
extern uint16_t ret_u16_masked(int32_t);

extern int32_t call_c_s8(int32_t);
extern int32_t call_c_u8(int32_t);
extern int32_t call_c_s16(int32_t);
extern int32_t call_c_u16(int32_t);
extern int32_t call_c_mixed(int32_t, int32_t, int32_t, int32_t);

extern uint64_t consume_c_s8_zext(int32_t);
extern int64_t consume_c_s8_sext(int32_t);
extern uint64_t consume_c_u8_lshr(int32_t);
extern uint64_t consume_c_s16_zext(int32_t);
extern int64_t consume_c_s16_sext(int32_t);
extern uint64_t consume_c_u16_lshr(int32_t);

extern int32_t ind_s8_i32(int32_t (*)(int8_t), int32_t);
extern int32_t ind_s16_i32(int32_t (*)(int16_t), int32_t);
extern uint64_t ind_s8_rt(int8_t (*)(int8_t), int32_t);
extern uint64_t ind_u16_rt(uint16_t (*)(uint16_t), int32_t);

extern int32_t call_c_stack(int32_t, int32_t, int32_t, int32_t);
extern int8_t h_stack_ret(int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int64_t, int8_t, uint16_t);

extern uint64_t entry_s8_zext(int8_t);
extern uint64_t entry_s16_zext(int16_t);
extern uint64_t call_and_reuse_s8(int32_t);
extern uint64_t call_and_reuse_s16(int32_t);
extern int8_t call_inlined_s8(int8_t);
extern uint16_t call_inlined_u16(uint16_t);

// Exported C callees invoked by Hadron. Under -O2, clang trusts incoming
// signext/zeroext invariants directly (no redundant entry extension).
__attribute__((noinline)) int32_t c_check_s8(int8_t x) {
    return (x < 0) ? 100 + (int32_t)x : 200 + (int32_t)x;
}
__attribute__((noinline)) int32_t c_check_u8(uint8_t x) {
    return (x >= 128) ? 300 + (int32_t)x : 400 + (int32_t)x;
}
__attribute__((noinline)) int32_t c_check_s16(int16_t x) {
    return (x < 0) ? 100000 + (int32_t)x : 200000 + (int32_t)x;
}
__attribute__((noinline)) int32_t c_check_u16(uint16_t x) {
    return (x >= 32768) ? 300000 + (int32_t)x : 400000 + (int32_t)x;
}
__attribute__((noinline)) int32_t c_check_mixed(int8_t a, uint8_t b, int16_t c, uint16_t d) {
    return ((int32_t)a * 17) ^ ((int32_t)b * 31) ^ ((int32_t)c * 7) ^ ((int32_t)d * 3);
}

__attribute__((noinline)) int8_t c_ret_s8(int32_t x) { return (int8_t)x; }
__attribute__((noinline)) uint8_t c_ret_u8(int32_t x) { return (uint8_t)x; }
__attribute__((noinline)) int16_t c_ret_s16(int32_t x) { return (int16_t)x; }
__attribute__((noinline)) uint16_t c_ret_u16(int32_t x) { return (uint16_t)x; }

__attribute__((noinline)) int8_t c_id_s8(int8_t x) { return x; }
__attribute__((noinline)) uint16_t c_id_u16(uint16_t x) { return x; }

__attribute__((noinline)) int32_t c_stack_args(
    int64_t d0, int64_t d1, int64_t d2, int64_t d3,
    int64_t d4, int64_t d5, int64_t d6, int64_t d7,
    int8_t a, uint16_t b, uint8_t c, int16_t d
) {
    (void)d0; (void)d1; (void)d2; (void)d3;
    (void)d4; (void)d5; (void)d6; (void)d7;
    int32_t r = 0;
    r += (a < 0) ? (int32_t)a * 3 : (int32_t)a;
    r += (int32_t)b * 5;
    r += (int32_t)c * 11;
    r += (d < 0) ? (int32_t)d * 13 : (int32_t)d;
    return r;
}

static long checks = 0;
static long fails = 0;

static void chk_i64(const char *name, int32_t in, int64_t got, int64_t want) {
    checks++;
    if (got != want) {
        fails++;
        printf("FAIL %s(in=%d): got=%lld (0x%llx) want=%lld (0x%llx)\n",
               name, in, (long long)got, (unsigned long long)got,
               (long long)want, (unsigned long long)want);
    }
}

int main(void) {
    static const int32_t vals[] = {
        0, 1, -1, 127, -128, 128, 255, 256, -256,
        32767, -32768, 32768, 65535, 65536, -65536,
        0x123456ab, -0x0f0e0d0c
    };
    const size_t n = sizeof(vals) / sizeof(vals[0]);

    for (size_t i = 0; i < n; i++) {
        int32_t v = vals[i];
        int8_t s8 = (int8_t)v;
        uint8_t u8 = (uint8_t)v;
        int16_t s16 = (int16_t)v;
        uint16_t u16 = (uint16_t)v;

        // 1. C -> Hadron -> C returns (check widened 32-bit sign/zero extension!)
        chk_i64("ret_s8", v, (int32_t)ret_s8(s8), (int32_t)s8);
        chk_i64("ret_u8", v, (int32_t)ret_u8(u8), (int32_t)u8);
        chk_i64("ret_s16", v, (int32_t)ret_s16(s16), (int32_t)s16);
        chk_i64("ret_u16", v, (int32_t)ret_u16(u16), (int32_t)u16);

        chk_i64("ret_s8_masked", v, (int32_t)ret_s8_masked(v), (int32_t)s8);
        chk_i64("ret_u8_masked", v, (int32_t)ret_u8_masked(v), (int32_t)u8);
        chk_i64("ret_s16_masked", v, (int32_t)ret_s16_masked(v), (int32_t)s16);
        chk_i64("ret_u16_masked", v, (int32_t)ret_u16_masked(v), (int32_t)u16);

        // 2. Hadron -> C direct calls (args)
        chk_i64("call_c_s8", v, call_c_s8(v), c_check_s8(s8));
        chk_i64("call_c_u8", v, call_c_u8(v), c_check_u8(u8));
        chk_i64("call_c_s16", v, call_c_s16(v), c_check_s16(s16));
        chk_i64("call_c_u16", v, call_c_u16(v), c_check_u16(u16));
        chk_i64("call_c_mixed", v, call_c_mixed(v, v ^ 0xff, v + 3, v ^ 0xffff),
                c_check_mixed(s8, (uint8_t)(v ^ 0xff), (int16_t)(v + 3), (uint16_t)(v ^ 0xffff)));

        // 3. Hadron -> C direct calls (returns consumed by zext/sext/lshr)
        chk_i64("consume_c_s8_zext", v, (int64_t)consume_c_s8_zext(v), (int64_t)(uint64_t)u8);
        chk_i64("consume_c_s8_sext", v, consume_c_s8_sext(v), (int64_t)s8);
        chk_i64("consume_c_u8_lshr", v, (int64_t)consume_c_u8_lshr(v), (int64_t)(u8 >> 1));
        chk_i64("consume_c_s16_zext", v, (int64_t)consume_c_s16_zext(v), (int64_t)(uint64_t)u16);
        chk_i64("consume_c_s16_sext", v, consume_c_s16_sext(v), (int64_t)s16);
        chk_i64("consume_c_u16_lshr", v, (int64_t)consume_c_u16_lshr(v), (int64_t)(u16 >> 1));

        // 4. Hadron -> C indirect calls
        chk_i64("ind_s8_i32", v, ind_s8_i32(c_check_s8, v), c_check_s8(s8));
        chk_i64("ind_s16_i32", v, ind_s16_i32(c_check_s16, v), c_check_s16(s16));
        chk_i64("ind_s8_rt", v, (int64_t)ind_s8_rt(c_id_s8, v), (int64_t)(uint64_t)u8);
        chk_i64("ind_u16_rt", v, (int64_t)ind_u16_rt(c_id_u16, v), (int64_t)(uint64_t)u16);

        // 5. Stack arguments (9+ params) both directions
        chk_i64("call_c_stack", v, call_c_stack(v, v + 1, v ^ 0x55, v - 7),
                c_stack_args(0,0,0,0,0,0,0,0, s8, (uint16_t)(v + 1), (uint8_t)(v ^ 0x55), (int16_t)(v - 7)));
        chk_i64("h_stack_ret", v, (int32_t)h_stack_ret(0,0,0,0,0,0,0,0, s8, u16),
                (int32_t)(int8_t)(s8 ^ (int8_t)u16));

        // 6. Entry param re-zero-extension, call arg fresh-vreg preservation, inlined calls
        chk_i64("entry_s8_zext", v, (int64_t)entry_s8_zext(s8), (int64_t)(uint64_t)u8);
        chk_i64("entry_s16_zext", v, (int64_t)entry_s16_zext(s16), (int64_t)(uint64_t)u16);
        chk_i64("call_and_reuse_s8", v, (int64_t)call_and_reuse_s8(v),
                (int64_t)(((uint64_t)(uint32_t)c_check_s8(s8) << 20) | (uint64_t)u8));
        chk_i64("call_and_reuse_s16", v, (int64_t)call_and_reuse_s16(v),
                (int64_t)(((uint64_t)(uint32_t)c_check_s16(s16) << 20) | (uint64_t)u16));
        chk_i64("call_inlined_s8", v, (int32_t)call_inlined_s8(s8), (int32_t)(int8_t)(u8 + 1));
        chk_i64("call_inlined_u16", v, (int32_t)call_inlined_u16(u16), (int32_t)(uint16_t)(u16 + 3));
    }

    printf("narrow_abi: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
