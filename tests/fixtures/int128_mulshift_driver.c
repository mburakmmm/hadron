/* Oracle for tests/fixtures/int128_mulshift.hir (P6.0b native i128 mul / shl / lshr / ashr).
 *
 * Expected values are derived independently in portable C without __int128 (MSVC builds it too):
 * an i128 is two little-endian u64 words; the 64x64 -> 128 product is formed from 32-bit limbs;
 * multiplication wraps mod 2^128 (HIR.md section 4); shifts take the amount as an unsigned i128
 * below 128; an amount >= 128 (low word >= 128 or high word != 0) must trap (invalid_shift), which
 * is checked in a forked child on POSIX hosts (Windows evaluates non-trapping inputs only).
 * Build: cc -std=c11 -O0 int128_mulshift_driver.c obj. Exit 0 = all checks passed. */
#if !defined(_WIN32) && !defined(_POSIX_C_SOURCE)
#define _POSIX_C_SOURCE 200809L /* sigaction under -std=c11 with glibc */
#endif
#include <stdint.h>
#include <stdio.h>
#ifndef _WIN32
#include <signal.h>
#include <sys/wait.h>
#include <unistd.h>
#endif

typedef struct { uint64_t lo, hi; } u128w;
void m128(const u128w *pa, const u128w *pb, u128w *po);
void shl128(const u128w *pa, const u128w *pb, u128w *po);
void lshr128(const u128w *pa, const u128w *pb, u128w *po);
void ashr128(const u128w *pa, const u128w *pb, u128w *po);
void kshift128(const u128w *pa, u128w *po);
void macc128(const u128w *pa, int32_t n, int32_t s, u128w *po);

static u128w mul64w(uint64_t a, uint64_t b) {
    uint64_t a0 = a & 0xffffffffu, a1 = a >> 32, b0 = b & 0xffffffffu, b1 = b >> 32;
    uint64_t p00 = a0 * b0, p01 = a0 * b1, p10 = a1 * b0, p11 = a1 * b1;
    uint64_t mid = (p00 >> 32) + (p01 & 0xffffffffu) + (p10 & 0xffffffffu);
    u128w r;
    r.lo = (mid << 32) | (p00 & 0xffffffffu);
    r.hi = p11 + (p01 >> 32) + (p10 >> 32) + (mid >> 32);
    return r;
}
static u128w mulw(u128w a, u128w b) {
    u128w r = mul64w(a.lo, b.lo);
    r.hi += a.lo * b.hi + a.hi * b.lo;
    return r;
}
static u128w addw(u128w a, u128w b) {
    u128w r;
    r.lo = a.lo + b.lo;
    r.hi = a.hi + b.hi + (r.lo < a.lo);
    return r;
}
/* kind 0 shl, 1 lshr, 2 ashr; s in [0, 127]. Bit-by-bit reference (no shift >= 64 in C). */
static u128w shiftw(u128w a, unsigned s, int kind) {
    u128w r = { 0, 0 };
    int sign = (int)(a.hi >> 63);
    for (unsigned bit = 0; bit < 128; bit++) {
        int src = kind == 0 ? (int)bit - (int)s : (int)bit + (int)s;
        int v;
        if (src < 0) v = 0;
        else if (src > 127) v = kind == 2 ? sign : 0;
        else v = (int)((src < 64 ? a.lo >> src : a.hi >> (src - 64)) & 1u);
        if (v) {
            if (bit < 64) r.lo |= (uint64_t)1 << bit;
            else r.hi |= (uint64_t)1 << (bit - 64);
        }
    }
    return r;
}
static uint64_t st = 0x123456789abcdef1ull;
static uint64_t rnd(void) {
    st ^= st << 13;
    st ^= st >> 7;
    st ^= st << 17;
    return st;
}
static int bad = 0;
static long checks = 0;
static void expect(const char *what, int i, u128w got, u128w want) {
    checks++;
    if (got.lo != want.lo || got.hi != want.hi) {
        if (bad < 10) printf("MISMATCH %s #%d: got %016llx%016llx want %016llx%016llx\n", what, i, (unsigned long long)got.hi, (unsigned long long)got.lo, (unsigned long long)want.hi, (unsigned long long)want.lo);
        bad++;
    }
}
static u128w pick(int i) {
    u128w a = { rnd(), rnd() };
    switch (i % 6) {
    case 0: a.hi = 0; break;                                          /* zero-extended 64-bit */
    case 1: a.hi = (a.lo >> 63) ? ~(uint64_t)0 : 0; break;            /* sign-extended */
    case 2: a.lo = ~(uint64_t)0; a.hi = ~(uint64_t)0 >> (rnd() % 64); break;
    case 3: a.hi |= (uint64_t)1 << 63; break;                         /* negative */
    default: break;
    }
    return a;
}
#ifndef _WIN32
/* The child turns the hardware trap into exit status 86 (no core-dump handler involvement). */
static void trap_exit(int sig) { (void)sig; _exit(86); }
static void trap_checks(void) {
    static const u128w amounts[4] = { { 128, 0 }, { 129, 0 }, { 0, 1 }, { ~(uint64_t)0, ~(uint64_t)0 } };
    for (int f = 0; f < 3; f++) {
        for (int i = 0; i < 4; i++) {
            checks++;
            fflush(stdout);
            pid_t pid = fork();
            if (pid == 0) {
                static const int sigs[] = { SIGILL, SIGFPE, SIGSEGV, SIGBUS, SIGTRAP };
                struct sigaction sa;
                sa.sa_handler = trap_exit;
                sigemptyset(&sa.sa_mask);
                sa.sa_flags = 0;
                for (unsigned k = 0; k < sizeof sigs / sizeof sigs[0]; k++) sigaction(sigs[k], &sa, 0);
                u128w a = { 5, 0 }, o;
                if (f == 0) shl128(&a, &amounts[i], &o);
                else if (f == 1) lshr128(&a, &amounts[i], &o);
                else ashr128(&a, &amounts[i], &o);
                _exit(0);
            }
            int st = 0;
            if (pid < 0 || waitpid(pid, &st, 0) != pid || !(WIFSIGNALED(st) || (WIFEXITED(st) && WEXITSTATUS(st) == 86))) {
                bad++;
                printf("MISMATCH shift kind %d amount #%d did not trap\n", f, i);
            }
        }
    }
}
#endif
int main(void) {
    u128w a, b, o, s;
#ifndef _WIN32
    trap_checks();
#endif
    for (int i = 0; i < 20000; i++) {
        a = pick(i);
        b = pick(i / 6 + i);
        m128(&a, &b, &o);
        expect("mul", i, o, mulw(a, b));
        s.lo = rnd() % 128;
        s.hi = 0;
        shl128(&a, &s, &o);
        expect("shl", i, o, shiftw(a, (unsigned)s.lo, 0));
        lshr128(&a, &s, &o);
        expect("lshr", i, o, shiftw(a, (unsigned)s.lo, 1));
        ashr128(&a, &s, &o);
        expect("ashr", i, o, shiftw(a, (unsigned)s.lo, 2));
    }
    for (unsigned k = 0; k < 128; k++) {
        a.lo = 0xfedcba9876543210ull;
        a.hi = 0x8123456789abcdefull;
        s.lo = k;
        s.hi = 0;
        shl128(&a, &s, &o);
        expect("shl-all", (int)k, o, shiftw(a, k, 0));
        lshr128(&a, &s, &o);
        expect("lshr-all", (int)k, o, shiftw(a, k, 1));
        ashr128(&a, &s, &o);
        expect("ashr-all", (int)k, o, shiftw(a, k, 2));
    }
    static const int kk[13] = { 1, 63, 64, 65, 127, 1, 63, 64, 100, 1, 64, 127, 0 };
    static const int kind[13] = { 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2 };
    u128w ko[13];
    for (int i = 0; i < 2000; i++) {
        a = pick(i);
        kshift128(&a, ko);
        for (int j = 0; j < 13; j++) expect("kshift", i * 13 + j, ko[j], shiftw(a, (unsigned)kk[j], kind[j]));
    }
    u128w arr[64];
    for (int i = 0; i < 64; i++) arr[i] = pick(i);
    for (int sh = 0; sh < 128; sh += 9) {
        u128w acc = { 1, 0 };
        for (int i = 0; i < 64; i++) acc = addw(mulw(acc, arr[i]), shiftw(arr[i], (unsigned)sh, 2));
        macc128(arr, 64, sh, &o);
        expect("macc", sh, o, acc);
    }
    printf("int128_mulshift: %ld checks, %d mismatches\n", checks, bad);
    return bad != 0;
}
