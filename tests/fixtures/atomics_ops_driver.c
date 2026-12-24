/* Oracle for tests/fixtures/atomics_ops.hir (P6.R9): values, not concurrency (see atomics_litmus). Generated; do not edit by hand. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static long checks, fails;
static uint64_t rs = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs; }
static void eq(const char *name, uint64_t got, uint64_t want) { checks++; if (got != want && fails++ < 20) printf("%s got %llx want %llx\n", name, (unsigned long long)got, (unsigned long long)want); }
uint8_t r_xchg_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_xchg_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_xchg_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_xchg_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_xchg_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_xchg_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_xchg_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_xchg_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_xchg_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_xchg_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_xchg_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_xchg_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_add_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_add_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_add_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_add_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_add_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_add_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_add_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_add_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_add_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_add_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_add_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_add_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_sub_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_sub_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_sub_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_sub_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_sub_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_sub_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_sub_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_sub_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_sub_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_sub_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_sub_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_sub_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_and_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_and_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_and_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_and_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_and_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_and_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_and_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_and_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_and_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_and_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_and_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_and_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_or_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_or_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_or_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_or_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_or_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_or_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_or_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_or_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_or_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_or_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_or_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_or_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_xor_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_xor_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_xor_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_xor_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_xor_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_xor_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_xor_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_xor_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_xor_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_xor_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_xor_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_xor_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_mins_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_mins_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_mins_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_mins_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_mins_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_mins_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_mins_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_mins_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_mins_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_mins_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_mins_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_mins_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_minu_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_minu_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_minu_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_minu_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_minu_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_minu_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_minu_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_minu_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_minu_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_minu_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_minu_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_minu_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_maxs_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_maxs_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_maxs_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_maxs_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_maxs_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_maxs_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_maxs_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_maxs_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_maxs_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_maxs_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_maxs_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_maxs_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t r_maxu_i8_relaxed(void *, uint8_t, uint64_t *);
uint8_t r_maxu_i8_seq_cst(void *, uint8_t, uint64_t *);
uint8_t r_maxu_i8_acq_rel_p(void *, uint8_t, uint64_t *);
uint16_t r_maxu_i16_relaxed(void *, uint16_t, uint64_t *);
uint16_t r_maxu_i16_seq_cst(void *, uint16_t, uint64_t *);
uint16_t r_maxu_i16_acq_rel_p(void *, uint16_t, uint64_t *);
uint32_t r_maxu_i32_relaxed(void *, uint32_t, uint64_t *);
uint32_t r_maxu_i32_seq_cst(void *, uint32_t, uint64_t *);
uint32_t r_maxu_i32_acq_rel_p(void *, uint32_t, uint64_t *);
uint64_t r_maxu_i64_relaxed(void *, uint64_t, uint64_t *);
uint64_t r_maxu_i64_seq_cst(void *, uint64_t, uint64_t *);
uint64_t r_maxu_i64_acq_rel_p(void *, uint64_t, uint64_t *);
uint8_t cs_i8_relaxed(void *, uint8_t, uint8_t, uint64_t *, uint32_t *);
uint8_t cs_i8_seq_cst(void *, uint8_t, uint8_t, uint64_t *, uint32_t *);
uint8_t cs_i8_acq_rel_p(void *, uint8_t, uint8_t, uint64_t *, uint32_t *);
uint8_t cw_i8_relaxed(void *, uint8_t, uint8_t, uint64_t *, uint32_t *);
uint8_t cw_i8_seq_cst(void *, uint8_t, uint8_t, uint64_t *, uint32_t *);
uint8_t cw_i8_acq_rel_p(void *, uint8_t, uint8_t, uint64_t *, uint32_t *);
uint16_t cs_i16_relaxed(void *, uint16_t, uint16_t, uint64_t *, uint32_t *);
uint16_t cs_i16_seq_cst(void *, uint16_t, uint16_t, uint64_t *, uint32_t *);
uint16_t cs_i16_acq_rel_p(void *, uint16_t, uint16_t, uint64_t *, uint32_t *);
uint16_t cw_i16_relaxed(void *, uint16_t, uint16_t, uint64_t *, uint32_t *);
uint16_t cw_i16_seq_cst(void *, uint16_t, uint16_t, uint64_t *, uint32_t *);
uint16_t cw_i16_acq_rel_p(void *, uint16_t, uint16_t, uint64_t *, uint32_t *);
uint32_t cs_i32_relaxed(void *, uint32_t, uint32_t, uint64_t *, uint32_t *);
uint32_t cs_i32_seq_cst(void *, uint32_t, uint32_t, uint64_t *, uint32_t *);
uint32_t cs_i32_acq_rel_p(void *, uint32_t, uint32_t, uint64_t *, uint32_t *);
uint32_t cw_i32_relaxed(void *, uint32_t, uint32_t, uint64_t *, uint32_t *);
uint32_t cw_i32_seq_cst(void *, uint32_t, uint32_t, uint64_t *, uint32_t *);
uint32_t cw_i32_acq_rel_p(void *, uint32_t, uint32_t, uint64_t *, uint32_t *);
uint64_t cs_i64_relaxed(void *, uint64_t, uint64_t, uint64_t *, uint32_t *);
uint64_t cs_i64_seq_cst(void *, uint64_t, uint64_t, uint64_t *, uint32_t *);
uint64_t cs_i64_acq_rel_p(void *, uint64_t, uint64_t, uint64_t *, uint32_t *);
uint64_t cw_i64_relaxed(void *, uint64_t, uint64_t, uint64_t *, uint32_t *);
uint64_t cw_i64_seq_cst(void *, uint64_t, uint64_t, uint64_t *, uint32_t *);
uint64_t cw_i64_acq_rel_p(void *, uint64_t, uint64_t, uint64_t *, uint32_t *);

static uint64_t apply(int op, int bits, uint64_t a, uint64_t b) {
    uint64_t mask = bits == 64 ? ~0ull : (1ull << bits) - 1, s = 1ull << (bits - 1);
    switch (op) {
        case 0: return b;
        case 1: return (a + b) & mask;
        case 2: return (a - b) & mask;
        case 3: return a & b;
        case 4: return a | b;
        case 5: return a ^ b;
        case 6: return (a ^ s) < (b ^ s) ? a : b;
        case 7: return a < b ? a : b;
        case 8: return (a ^ s) > (b ^ s) ? a : b;
        default: return a > b ? a : b;
    }
}

/* `w` holds the values kept live across the operation: w[i] += w[(i + 1) % 30] afterwards. */
static uint64_t w[30], w0[30];
static void live(const char *name, int p) { for (int i = 0; i < 30; i++) eq(name, w[i], p ? w0[i] + w0[(i + 1) % 30] : w0[i]); }

#define RMW(f, bits, op, p) for (int r = 0; r < 80; r++) { \
    struct { uint64_t before; uint##bits##_t v[8 / sizeof(uint##bits##_t)]; uint64_t after; } m; memset(&m, 0x5a, sizeof m); \
    uint##bits##_t a = (uint##bits##_t)rnd(), b = r % 8 == 0 ? a : (uint##bits##_t)rnd(); if (r % 5 == 0) a = (uint##bits##_t)(1ull << (bits - 1)); m.v[0] = a; \
    for (int i = 0; i < 30; i++) w[i] = w0[i] = rnd(); \
    eq(#f " old", f(&m.v[0], b, w), a); eq(#f " new", m.v[0], apply(op, bits, a, b)); eq(#f " guard", m.before ^ m.after, 0); \
    for (size_t i = 1; i < 8 / sizeof(uint##bits##_t); i++) eq(#f " neighbour", (uint8_t)m.v[i], 0x5a); live(#f, p); }
#define CAS(f, bits, weak, p) for (int r = 0; r < 80; r++) { \
    struct { uint##bits##_t v[8 / sizeof(uint##bits##_t)]; uint64_t after; } m; memset(&m, 0x5a, sizeof m); \
    uint##bits##_t a = (uint##bits##_t)rnd(), e = r % 2 ? a : (uint##bits##_t)(a ^ (1ull << (r % bits))), d = (uint##bits##_t)rnd(); m.v[0] = a; \
    for (int i = 0; i < 30; i++) w[i] = w0[i] = rnd(); \
    uint32_t ok = 7; eq(#f " obs", f(&m.v[0], e, d, w, &ok), a); \
    if (weak && e == a && !ok) eq(#f " spurious", m.v[0], a); else { eq(#f " ok", ok, e == a); eq(#f " mem", m.v[0], e == a ? d : a); } \
    for (size_t i = 1; i < 8 / sizeof(uint##bits##_t); i++) eq(#f " neighbour", (uint8_t)m.v[i], 0x5a); live(#f, p); }

int main(void) {
    RMW(r_xchg_i8_relaxed, 8, 0, 0)
    RMW(r_xchg_i8_seq_cst, 8, 0, 0)
    RMW(r_xchg_i8_acq_rel_p, 8, 0, 1)
    RMW(r_xchg_i16_relaxed, 16, 0, 0)
    RMW(r_xchg_i16_seq_cst, 16, 0, 0)
    RMW(r_xchg_i16_acq_rel_p, 16, 0, 1)
    RMW(r_xchg_i32_relaxed, 32, 0, 0)
    RMW(r_xchg_i32_seq_cst, 32, 0, 0)
    RMW(r_xchg_i32_acq_rel_p, 32, 0, 1)
    RMW(r_xchg_i64_relaxed, 64, 0, 0)
    RMW(r_xchg_i64_seq_cst, 64, 0, 0)
    RMW(r_xchg_i64_acq_rel_p, 64, 0, 1)
    RMW(r_add_i8_relaxed, 8, 1, 0)
    RMW(r_add_i8_seq_cst, 8, 1, 0)
    RMW(r_add_i8_acq_rel_p, 8, 1, 1)
    RMW(r_add_i16_relaxed, 16, 1, 0)
    RMW(r_add_i16_seq_cst, 16, 1, 0)
    RMW(r_add_i16_acq_rel_p, 16, 1, 1)
    RMW(r_add_i32_relaxed, 32, 1, 0)
    RMW(r_add_i32_seq_cst, 32, 1, 0)
    RMW(r_add_i32_acq_rel_p, 32, 1, 1)
    RMW(r_add_i64_relaxed, 64, 1, 0)
    RMW(r_add_i64_seq_cst, 64, 1, 0)
    RMW(r_add_i64_acq_rel_p, 64, 1, 1)
    RMW(r_sub_i8_relaxed, 8, 2, 0)
    RMW(r_sub_i8_seq_cst, 8, 2, 0)
    RMW(r_sub_i8_acq_rel_p, 8, 2, 1)
    RMW(r_sub_i16_relaxed, 16, 2, 0)
    RMW(r_sub_i16_seq_cst, 16, 2, 0)
    RMW(r_sub_i16_acq_rel_p, 16, 2, 1)
    RMW(r_sub_i32_relaxed, 32, 2, 0)
    RMW(r_sub_i32_seq_cst, 32, 2, 0)
    RMW(r_sub_i32_acq_rel_p, 32, 2, 1)
    RMW(r_sub_i64_relaxed, 64, 2, 0)
    RMW(r_sub_i64_seq_cst, 64, 2, 0)
    RMW(r_sub_i64_acq_rel_p, 64, 2, 1)
    RMW(r_and_i8_relaxed, 8, 3, 0)
    RMW(r_and_i8_seq_cst, 8, 3, 0)
    RMW(r_and_i8_acq_rel_p, 8, 3, 1)
    RMW(r_and_i16_relaxed, 16, 3, 0)
    RMW(r_and_i16_seq_cst, 16, 3, 0)
    RMW(r_and_i16_acq_rel_p, 16, 3, 1)
    RMW(r_and_i32_relaxed, 32, 3, 0)
    RMW(r_and_i32_seq_cst, 32, 3, 0)
    RMW(r_and_i32_acq_rel_p, 32, 3, 1)
    RMW(r_and_i64_relaxed, 64, 3, 0)
    RMW(r_and_i64_seq_cst, 64, 3, 0)
    RMW(r_and_i64_acq_rel_p, 64, 3, 1)
    RMW(r_or_i8_relaxed, 8, 4, 0)
    RMW(r_or_i8_seq_cst, 8, 4, 0)
    RMW(r_or_i8_acq_rel_p, 8, 4, 1)
    RMW(r_or_i16_relaxed, 16, 4, 0)
    RMW(r_or_i16_seq_cst, 16, 4, 0)
    RMW(r_or_i16_acq_rel_p, 16, 4, 1)
    RMW(r_or_i32_relaxed, 32, 4, 0)
    RMW(r_or_i32_seq_cst, 32, 4, 0)
    RMW(r_or_i32_acq_rel_p, 32, 4, 1)
    RMW(r_or_i64_relaxed, 64, 4, 0)
    RMW(r_or_i64_seq_cst, 64, 4, 0)
    RMW(r_or_i64_acq_rel_p, 64, 4, 1)
    RMW(r_xor_i8_relaxed, 8, 5, 0)
    RMW(r_xor_i8_seq_cst, 8, 5, 0)
    RMW(r_xor_i8_acq_rel_p, 8, 5, 1)
    RMW(r_xor_i16_relaxed, 16, 5, 0)
    RMW(r_xor_i16_seq_cst, 16, 5, 0)
    RMW(r_xor_i16_acq_rel_p, 16, 5, 1)
    RMW(r_xor_i32_relaxed, 32, 5, 0)
    RMW(r_xor_i32_seq_cst, 32, 5, 0)
    RMW(r_xor_i32_acq_rel_p, 32, 5, 1)
    RMW(r_xor_i64_relaxed, 64, 5, 0)
    RMW(r_xor_i64_seq_cst, 64, 5, 0)
    RMW(r_xor_i64_acq_rel_p, 64, 5, 1)
    RMW(r_mins_i8_relaxed, 8, 6, 0)
    RMW(r_mins_i8_seq_cst, 8, 6, 0)
    RMW(r_mins_i8_acq_rel_p, 8, 6, 1)
    RMW(r_mins_i16_relaxed, 16, 6, 0)
    RMW(r_mins_i16_seq_cst, 16, 6, 0)
    RMW(r_mins_i16_acq_rel_p, 16, 6, 1)
    RMW(r_mins_i32_relaxed, 32, 6, 0)
    RMW(r_mins_i32_seq_cst, 32, 6, 0)
    RMW(r_mins_i32_acq_rel_p, 32, 6, 1)
    RMW(r_mins_i64_relaxed, 64, 6, 0)
    RMW(r_mins_i64_seq_cst, 64, 6, 0)
    RMW(r_mins_i64_acq_rel_p, 64, 6, 1)
    RMW(r_minu_i8_relaxed, 8, 7, 0)
    RMW(r_minu_i8_seq_cst, 8, 7, 0)
    RMW(r_minu_i8_acq_rel_p, 8, 7, 1)
    RMW(r_minu_i16_relaxed, 16, 7, 0)
    RMW(r_minu_i16_seq_cst, 16, 7, 0)
    RMW(r_minu_i16_acq_rel_p, 16, 7, 1)
    RMW(r_minu_i32_relaxed, 32, 7, 0)
    RMW(r_minu_i32_seq_cst, 32, 7, 0)
    RMW(r_minu_i32_acq_rel_p, 32, 7, 1)
    RMW(r_minu_i64_relaxed, 64, 7, 0)
    RMW(r_minu_i64_seq_cst, 64, 7, 0)
    RMW(r_minu_i64_acq_rel_p, 64, 7, 1)
    RMW(r_maxs_i8_relaxed, 8, 8, 0)
    RMW(r_maxs_i8_seq_cst, 8, 8, 0)
    RMW(r_maxs_i8_acq_rel_p, 8, 8, 1)
    RMW(r_maxs_i16_relaxed, 16, 8, 0)
    RMW(r_maxs_i16_seq_cst, 16, 8, 0)
    RMW(r_maxs_i16_acq_rel_p, 16, 8, 1)
    RMW(r_maxs_i32_relaxed, 32, 8, 0)
    RMW(r_maxs_i32_seq_cst, 32, 8, 0)
    RMW(r_maxs_i32_acq_rel_p, 32, 8, 1)
    RMW(r_maxs_i64_relaxed, 64, 8, 0)
    RMW(r_maxs_i64_seq_cst, 64, 8, 0)
    RMW(r_maxs_i64_acq_rel_p, 64, 8, 1)
    RMW(r_maxu_i8_relaxed, 8, 9, 0)
    RMW(r_maxu_i8_seq_cst, 8, 9, 0)
    RMW(r_maxu_i8_acq_rel_p, 8, 9, 1)
    RMW(r_maxu_i16_relaxed, 16, 9, 0)
    RMW(r_maxu_i16_seq_cst, 16, 9, 0)
    RMW(r_maxu_i16_acq_rel_p, 16, 9, 1)
    RMW(r_maxu_i32_relaxed, 32, 9, 0)
    RMW(r_maxu_i32_seq_cst, 32, 9, 0)
    RMW(r_maxu_i32_acq_rel_p, 32, 9, 1)
    RMW(r_maxu_i64_relaxed, 64, 9, 0)
    RMW(r_maxu_i64_seq_cst, 64, 9, 0)
    RMW(r_maxu_i64_acq_rel_p, 64, 9, 1)
    CAS(cs_i8_relaxed, 8, 0, 0)
    CAS(cs_i8_seq_cst, 8, 0, 0)
    CAS(cs_i8_acq_rel_p, 8, 0, 1)
    CAS(cw_i8_relaxed, 8, 1, 0)
    CAS(cw_i8_seq_cst, 8, 1, 0)
    CAS(cw_i8_acq_rel_p, 8, 1, 1)
    CAS(cs_i16_relaxed, 16, 0, 0)
    CAS(cs_i16_seq_cst, 16, 0, 0)
    CAS(cs_i16_acq_rel_p, 16, 0, 1)
    CAS(cw_i16_relaxed, 16, 1, 0)
    CAS(cw_i16_seq_cst, 16, 1, 0)
    CAS(cw_i16_acq_rel_p, 16, 1, 1)
    CAS(cs_i32_relaxed, 32, 0, 0)
    CAS(cs_i32_seq_cst, 32, 0, 0)
    CAS(cs_i32_acq_rel_p, 32, 0, 1)
    CAS(cw_i32_relaxed, 32, 1, 0)
    CAS(cw_i32_seq_cst, 32, 1, 0)
    CAS(cw_i32_acq_rel_p, 32, 1, 1)
    CAS(cs_i64_relaxed, 64, 0, 0)
    CAS(cs_i64_seq_cst, 64, 0, 0)
    CAS(cs_i64_acq_rel_p, 64, 0, 1)
    CAS(cw_i64_relaxed, 64, 1, 0)
    CAS(cw_i64_seq_cst, 64, 1, 0)
    CAS(cw_i64_acq_rel_p, 64, 1, 1)
    printf("atomics_ops: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
