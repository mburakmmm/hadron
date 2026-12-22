/* Integer edge-case oracle for tests/fixtures/int_edge.hir (H04 x86-64 MIR backend regressions).
 *
 * Expected values are derived independently in C from HIR.md §4 integer rules:
 * - op.checked.s/u: wrapping result plus the exact-width overflow flag for that interpretation;
 * - op.trap.s/u: exact result, or a trap when not representable;
 * - sdiv/udiv/srem/urem: trap on a zero divisor and on signed MIN / -1 and MIN % -1;
 * - shl/lshr/ashr: trap when the amount is >= the width; bitrev/bswap/neg/not within the width.
 * Overflow is computed with __builtin_*_overflow on the exact C type of each width. Traps are
 * checked in a forked child on POSIX hosts (the child must die); Windows evaluates non-trapping
 * inputs only. Exit status 0 = all checks passed; otherwise 1 (each failure is printed). */
#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L /* sigaction under -std=c11 with glibc */
#endif
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#ifndef _WIN32
#include <signal.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

int8_t add_s8_v(int8_t, int8_t); bool add_s8_f(int8_t, int8_t); int8_t add_ts8(int8_t, int8_t);
int8_t add_u8_v(int8_t, int8_t); bool add_u8_f(int8_t, int8_t); int8_t add_tu8(int8_t, int8_t);
int8_t sub_s8_v(int8_t, int8_t); bool sub_s8_f(int8_t, int8_t); int8_t sub_ts8(int8_t, int8_t);
int8_t sub_u8_v(int8_t, int8_t); bool sub_u8_f(int8_t, int8_t); int8_t sub_tu8(int8_t, int8_t);
int8_t mul_s8_v(int8_t, int8_t); bool mul_s8_f(int8_t, int8_t); int8_t mul_ts8(int8_t, int8_t);
int8_t mul_u8_v(int8_t, int8_t); bool mul_u8_f(int8_t, int8_t); int8_t mul_tu8(int8_t, int8_t);
int8_t sdiv8(int8_t, int8_t);
int8_t udiv8(int8_t, int8_t);
int8_t srem8(int8_t, int8_t);
int8_t urem8(int8_t, int8_t);
int8_t shl8(int8_t, int8_t);
int8_t lshr8(int8_t, int8_t);
int8_t ashr8(int8_t, int8_t);
int8_t neg8(int8_t);
int8_t bit_not8(int8_t);
int8_t bitrev8(int8_t);
int16_t add_s16_v(int16_t, int16_t); bool add_s16_f(int16_t, int16_t); int16_t add_ts16(int16_t, int16_t);
int16_t add_u16_v(int16_t, int16_t); bool add_u16_f(int16_t, int16_t); int16_t add_tu16(int16_t, int16_t);
int16_t sub_s16_v(int16_t, int16_t); bool sub_s16_f(int16_t, int16_t); int16_t sub_ts16(int16_t, int16_t);
int16_t sub_u16_v(int16_t, int16_t); bool sub_u16_f(int16_t, int16_t); int16_t sub_tu16(int16_t, int16_t);
int16_t mul_s16_v(int16_t, int16_t); bool mul_s16_f(int16_t, int16_t); int16_t mul_ts16(int16_t, int16_t);
int16_t mul_u16_v(int16_t, int16_t); bool mul_u16_f(int16_t, int16_t); int16_t mul_tu16(int16_t, int16_t);
int16_t sdiv16(int16_t, int16_t);
int16_t udiv16(int16_t, int16_t);
int16_t srem16(int16_t, int16_t);
int16_t urem16(int16_t, int16_t);
int16_t shl16(int16_t, int16_t);
int16_t lshr16(int16_t, int16_t);
int16_t ashr16(int16_t, int16_t);
int16_t neg16(int16_t);
int16_t bit_not16(int16_t);
int16_t bitrev16(int16_t);
int16_t bswap16(int16_t);
int32_t add_s32_v(int32_t, int32_t); bool add_s32_f(int32_t, int32_t); int32_t add_ts32(int32_t, int32_t);
int32_t add_u32_v(int32_t, int32_t); bool add_u32_f(int32_t, int32_t); int32_t add_tu32(int32_t, int32_t);
int32_t sub_s32_v(int32_t, int32_t); bool sub_s32_f(int32_t, int32_t); int32_t sub_ts32(int32_t, int32_t);
int32_t sub_u32_v(int32_t, int32_t); bool sub_u32_f(int32_t, int32_t); int32_t sub_tu32(int32_t, int32_t);
int32_t mul_s32_v(int32_t, int32_t); bool mul_s32_f(int32_t, int32_t); int32_t mul_ts32(int32_t, int32_t);
int32_t mul_u32_v(int32_t, int32_t); bool mul_u32_f(int32_t, int32_t); int32_t mul_tu32(int32_t, int32_t);
int32_t sdiv32(int32_t, int32_t);
int32_t udiv32(int32_t, int32_t);
int32_t srem32(int32_t, int32_t);
int32_t urem32(int32_t, int32_t);
int32_t shl32(int32_t, int32_t);
int32_t lshr32(int32_t, int32_t);
int32_t ashr32(int32_t, int32_t);
int32_t neg32(int32_t);
int32_t bit_not32(int32_t);
int32_t bitrev32(int32_t);
int32_t bswap32(int32_t);
int64_t add_s64_v(int64_t, int64_t); bool add_s64_f(int64_t, int64_t); int64_t add_ts64(int64_t, int64_t);
int64_t add_u64_v(int64_t, int64_t); bool add_u64_f(int64_t, int64_t); int64_t add_tu64(int64_t, int64_t);
int64_t sub_s64_v(int64_t, int64_t); bool sub_s64_f(int64_t, int64_t); int64_t sub_ts64(int64_t, int64_t);
int64_t sub_u64_v(int64_t, int64_t); bool sub_u64_f(int64_t, int64_t); int64_t sub_tu64(int64_t, int64_t);
int64_t mul_s64_v(int64_t, int64_t); bool mul_s64_f(int64_t, int64_t); int64_t mul_ts64(int64_t, int64_t);
int64_t mul_u64_v(int64_t, int64_t); bool mul_u64_f(int64_t, int64_t); int64_t mul_tu64(int64_t, int64_t);
int64_t sdiv64(int64_t, int64_t);
int64_t udiv64(int64_t, int64_t);
int64_t srem64(int64_t, int64_t);
int64_t urem64(int64_t, int64_t);
int64_t shl64(int64_t, int64_t);
int64_t lshr64(int64_t, int64_t);
int64_t ashr64(int64_t, int64_t);
int64_t neg64(int64_t);
int64_t bit_not64(int64_t);
int64_t bitrev64(int64_t);
int64_t bswap64(int64_t);
bool bnot(bool);

static unsigned failures = 0, checks = 0;

static void check(const char *what, long long a, long long b, unsigned long long got, unsigned long long want) {
    checks++;
    if (got != want) {
        failures++;
        printf("int_edge mismatch: %s(%lld, %lld): got 0x%llx expected 0x%llx\n", what, a, b, got, want);
    }
}

#ifndef _WIN32
/* A trap is a hardware fault signal in the child. The child turns it into exit status TRAP_EXIT
 * instead of dying, so thousands of expected traps never reach the host's core-dump handler
 * (e.g. apport on Ubuntu CI runners, which made this driver exceed its time limit). */
#define TRAP_EXIT 86
static void trap_exit(int sig) { (void)sig; _exit(TRAP_EXIT); }
static void trap_child_setup(void) {
    static const int sigs[] = { SIGILL, SIGFPE, SIGSEGV, SIGBUS, SIGTRAP };
    struct sigaction sa;
    sa.sa_handler = trap_exit;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = 0;
    for (unsigned k = 0; k < sizeof sigs / sizeof sigs[0]; k++) sigaction(sigs[k], &sa, 0);
}
static bool child_trapped(pid_t pid) {
    int st = 0;
    if (pid < 0 || waitpid(pid, &st, 0) != pid) return false;
    return WIFSIGNALED(st) || (WIFEXITED(st) && WEXITSTATUS(st) == TRAP_EXIT);
}
#define EXPECT_TRAP(what, a, b, expr)                                                         \
    do {                                                                                     \
        checks++;                                                                            \
        fflush(stdout);                                                                      \
        pid_t pid_ = fork();                                                                 \
        if (pid_ == 0) {                                                                     \
            trap_child_setup();                                                              \
            (void)(expr);                                                                    \
            _exit(0);                                                                        \
        }                                                                                    \
        if (!child_trapped(pid_)) {                                                          \
            failures++;                                                                      \
            printf("int_edge mismatch: %s(%lld, %lld) did not trap\n", what, (long long)(a), (long long)(b)); \
        }                                                                                    \
    } while (0)
#else
#define EXPECT_TRAP(what, a, b, expr) ((void)0)
#endif

static const long long seeds[] = { 0, 1, 2, 3, 7, -1, -2, -3, 100, -100, 0x55, 0x7f, 0x80, 0xff,
    0x7fff, 0x8000, 0xffff, 0x12345678LL, 0x7fffffffLL, 0x80000000LL, 0xffffffffLL, -0x7fffffffLL - 1,
    0x7fffffffffffffffLL, -0x7fffffffffffffffLL - 1, 0x0123456789abcdefLL, 63, 64, 31, 32, 15, 16 };
#define NS (sizeof seeds / sizeof seeds[0])

#define WIDTH_TESTS(W, S, U)                                                                          \
    for (unsigned i = 0; i < NS; i++) {                                                               \
        const S a = (S)seeds[i];                                                                      \
        { S r = neg##W(a); check("neg" #W, a, 0, (U)r, (U)(S)(0 - (U)a)); }                          \
        { S r = bit_not##W(a); check("not" #W, a, 0, (U)r, (U)~(U)a); }                              \
        { U x = (U)a, rv = 0; for (int k = 0; k < W; k++) rv = (U)((rv << 1) | ((x >> k) & 1));       \
          check("bitrev" #W, a, 0, (U)bitrev##W(a), rv); }                                            \
        BSWAP_##W(a)                                                                                  \
        for (unsigned j = 0; j < NS; j++) {                                                           \
            const S b = (S)seeds[j];                                                                  \
            S rs; U ru; bool o;                                                                       \
            o = __builtin_add_overflow(a, b, &rs);                                                     \
            check("add_s" #W "_v", a, b, (U)add_s##W##_v(a, b), (U)rs);                               \
            check("add_s" #W "_f", a, b, add_s##W##_f(a, b), o);                                       \
            if (o) EXPECT_TRAP("add_ts" #W, a, b, add_ts##W(a, b)); else check("add_ts" #W, a, b, (U)add_ts##W(a, b), (U)rs); \
            o = __builtin_sub_overflow(a, b, &rs);                                                     \
            check("sub_s" #W "_v", a, b, (U)sub_s##W##_v(a, b), (U)rs);                               \
            check("sub_s" #W "_f", a, b, sub_s##W##_f(a, b), o);                                       \
            if (o) EXPECT_TRAP("sub_ts" #W, a, b, sub_ts##W(a, b)); else check("sub_ts" #W, a, b, (U)sub_ts##W(a, b), (U)rs); \
            o = __builtin_mul_overflow(a, b, &rs);                                                     \
            check("mul_s" #W "_v", a, b, (U)mul_s##W##_v(a, b), (U)rs);                               \
            check("mul_s" #W "_f", a, b, mul_s##W##_f(a, b), o);                                       \
            if (o) EXPECT_TRAP("mul_ts" #W, a, b, mul_ts##W(a, b)); else check("mul_ts" #W, a, b, (U)mul_ts##W(a, b), (U)rs); \
            o = __builtin_add_overflow((U)a, (U)b, &ru);                                               \
            check("add_u" #W "_v", a, b, (U)add_u##W##_v(a, b), ru);                                  \
            check("add_u" #W "_f", a, b, add_u##W##_f(a, b), o);                                       \
            if (o) EXPECT_TRAP("add_tu" #W, a, b, add_tu##W(a, b)); else check("add_tu" #W, a, b, (U)add_tu##W(a, b), ru); \
            o = __builtin_sub_overflow((U)a, (U)b, &ru);                                               \
            check("sub_u" #W "_v", a, b, (U)sub_u##W##_v(a, b), ru);                                  \
            check("sub_u" #W "_f", a, b, sub_u##W##_f(a, b), o);                                       \
            if (o) EXPECT_TRAP("sub_tu" #W, a, b, sub_tu##W(a, b)); else check("sub_tu" #W, a, b, (U)sub_tu##W(a, b), ru); \
            o = __builtin_mul_overflow((U)a, (U)b, &ru);                                               \
            check("mul_u" #W "_v", a, b, (U)mul_u##W##_v(a, b), ru);                                  \
            check("mul_u" #W "_f", a, b, mul_u##W##_f(a, b), o);                                       \
            if (o) EXPECT_TRAP("mul_tu" #W, a, b, mul_tu##W(a, b)); else check("mul_tu" #W, a, b, (U)mul_tu##W(a, b), ru); \
            if (b == 0) {                                                                             \
                EXPECT_TRAP("sdiv" #W, a, b, sdiv##W(a, b)); EXPECT_TRAP("udiv" #W, a, b, udiv##W(a, b)); \
                EXPECT_TRAP("srem" #W, a, b, srem##W(a, b)); EXPECT_TRAP("urem" #W, a, b, urem##W(a, b)); \
            } else {                                                                                  \
                if (b == -1 && (U)a == ((U)1 << (W - 1))) {                                            \
                    EXPECT_TRAP("sdiv" #W, a, b, sdiv##W(a, b)); EXPECT_TRAP("srem" #W, a, b, srem##W(a, b)); \
                } else {                                                                              \
                    check("sdiv" #W, a, b, (U)sdiv##W(a, b), (U)(S)(a / b));                          \
                    check("srem" #W, a, b, (U)srem##W(a, b), (U)(S)(a % b));                          \
                }                                                                                     \
                check("udiv" #W, a, b, (U)udiv##W(a, b), (U)((U)a / (U)b));                           \
                check("urem" #W, a, b, (U)urem##W(a, b), (U)((U)a % (U)b));                           \
            }                                                                                         \
            if ((U)b >= W) {                                                                          \
                EXPECT_TRAP("shl" #W, a, b, shl##W(a, b)); EXPECT_TRAP("lshr" #W, a, b, lshr##W(a, b)); \
                EXPECT_TRAP("ashr" #W, a, b, ashr##W(a, b));                                          \
            } else {                                                                                  \
                check("shl" #W, a, b, (U)shl##W(a, b), (U)((U)a << (U)b));                            \
                check("lshr" #W, a, b, (U)lshr##W(a, b), (U)((U)a >> (U)b));                          \
                check("ashr" #W, a, b, (U)ashr##W(a, b), (U)(S)(a >> (U)b));                          \
            }                                                                                         \
        }                                                                                             \
    }

#define BSWAP_8(a)
#define BSWAP_16(a) check("bswap16", a, 0, (uint16_t)bswap16(a), (uint16_t)__builtin_bswap16((uint16_t)a));
#define BSWAP_32(a) check("bswap32", a, 0, (uint32_t)bswap32(a), __builtin_bswap32((uint32_t)a));
#define BSWAP_64(a) check("bswap64", a, 0, (uint64_t)bswap64(a), __builtin_bswap64((uint64_t)a));

/* bitrev over every 8/16-bit value and, for 32/64 bits, every single set bit, every single clear
 * bit and 4096 pseudo-random values (xorshift64, fixed seed). */
static unsigned long long rev_ref(unsigned long long x, int w) {
    unsigned long long r = 0;
    for (int k = 0; k < w; k++) r = (r << 1) | ((x >> k) & 1);
    return r;
}
static void bitrev_sweep(void) {
    for (unsigned v = 0; v < 256; v++) check("bitrev8_all", (int8_t)v, 0, (uint8_t)bitrev8((int8_t)v), rev_ref(v, 8));
    for (unsigned v = 0; v < 65536; v++) check("bitrev16_all", (int16_t)v, 0, (uint16_t)bitrev16((int16_t)v), rev_ref(v, 16));
    unsigned long long s = 0x9e3779b97f4a7c15ULL;
    for (int i = 0; i < 64 + 64 + 4096; i++) {
        unsigned long long x;
        if (i < 64) x = 1ULL << i;
        else if (i < 128) x = ~(1ULL << (i - 64));
        else { s ^= s << 13; s ^= s >> 7; s ^= s << 17; x = s; }
        check("bitrev32_sweep", (int32_t)x, 0, (uint32_t)bitrev32((int32_t)x), rev_ref((uint32_t)x, 32));
        check("bitrev64_sweep", (long long)x, 0, (uint64_t)bitrev64((int64_t)x), rev_ref(x, 64));
    }
}

int main(void) {
    bitrev_sweep();
    WIDTH_TESTS(8, int8_t, uint8_t)
    WIDTH_TESTS(16, int16_t, uint16_t)
    WIDTH_TESTS(32, int32_t, uint32_t)
    WIDTH_TESTS(64, int64_t, uint64_t)
    check("bnot", 0, 0, bnot(false), 1);
    check("bnot", 1, 0, bnot(true), 0);
    if (failures) {
        printf("int_edge: %u/%u checks failed\n", failures, checks);
        return 1;
    }
    printf("int_edge: %u checks ok\n", checks);
    return 0;
}
