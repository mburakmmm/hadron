/* M05P/P1.3 runtime suite driver. Links runtime_suite.o (Hadron, h_*) with runtime_suite_ref.o
 * (C reference, r_*). For every case: reset the output buffer, run the Hadron kernel and the
 * reference once and compare the return value and the output bytes exactly (any mismatch is
 * reported and the run fails with exit status 2); then time each side separately, calibrating its
 * repetition count to about TARGET_NS. A kernel that changes its own input (an in-place sort, a
 * simulation step) gets the input back before every timed call, outside the timed region (P6.0d):
 * repeated calls used to sort sorted data. Output, one line per case:
 *     case <name> <group> <hadron_reps> <hadron_ns> <ref_reps> <ref_ns> <reused|refreshed>      */
#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L /* clock_gettime under -std=c11 */
#endif
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef uint64_t (*kern_fn)(const void *, void *, intptr_t);

#define TARGET_NS 20000000LL

typedef struct {
    const char *name, *group;
    kern_fn h, r;
    const void *a;
    int bkind;
    intptr_t n;
    size_t check_bytes;
} Case;

static uint64_t sm_state = 0x4844524e50313033ULL;
static uint64_t splitmix(void) {
    uint64_t z = (sm_state += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    return z ^ (z >> 31);
}

#define C(nm, grp, inp, bk, nn, cb) { #nm, grp, h_##nm, r_##nm, inp, bk, nn, cb }
#define DECL(name) uint64_t h_##name(const void *, void *, intptr_t); uint64_t r_##name(const void *, void *, intptr_t);
/* The suite: kernel declarations, BBYTES, inputs, init_inputs(), reset_b() and suite_cases(). */
#include "cases.h"
#ifndef HB_SUITE_BUFFERS
static uint8_t BUF_H[BBYTES], BUF_R[BBYTES];
#endif

#ifdef _WIN32
/* P6.0a Windows-native path: QueryPerformanceCounter (monotonic, sub-microsecond). */
__declspec(dllimport) int __stdcall QueryPerformanceCounter(long long *count);
__declspec(dllimport) int __stdcall QueryPerformanceFrequency(long long *freq);
static long long now_ns(void) {
    static long long freq = 0;
    long long c;
    if (freq == 0) QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&c);
    return (long long)((c / freq) * 1000000000LL + (c % freq) * 1000000000LL / freq);
}
/* Windows 11 puts processes started from a non-interactive session (e.g. over SSH) under EcoQoS
 * power throttling: E-cores and reduced frequency. Opt this process out (ProcessPowerThrottling,
 * EXECUTION_SPEED control with state 0) so both sides run at full speed. */
typedef struct { unsigned long Version, ControlMask, StateMask; } hb_power_throttling;
__declspec(dllimport) void *__stdcall GetCurrentProcess(void);
__declspec(dllimport) int __stdcall SetProcessInformation(void *process, int info_class, void *info, unsigned long size);
static void bench_platform_init(void) {
    hb_power_throttling st = { 1, 1, 0 }; /* PROCESS_POWER_THROTTLING_CURRENT_VERSION, EXECUTION_SPEED, off */
    SetProcessInformation(GetCurrentProcess(), 4 /* ProcessPowerThrottling */, &st, sizeof st);
}
#else
static void bench_platform_init(void) {}
#ifdef __APPLE__
/* CLOCK_MONOTONIC ticks in microseconds on macOS, too coarse to time single calls. Declared here
 * because _POSIX_C_SOURCE hides it. */
extern uint64_t clock_gettime_nsec_np(clockid_t clock_id);
#define HB_CLOCK_UPTIME_RAW ((clockid_t)8)
static long long now_ns(void) { return (long long)clock_gettime_nsec_np(HB_CLOCK_UPTIME_RAW); }
#else
static long long now_ns(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (long long)t.tv_sec * 1000000000LL + t.tv_nsec;
}
#endif
#endif



/* Calibrates by doubling a batch until it takes at least TARGET_NS / 16 (robust to coarse clocks:
 * Windows' performance counter ticks every 100 ns), scales it to about TARGET_NS, then times it. */
static long long time_side(kern_fn f, const void *a, void *b, intptr_t n, long long *reps_out) {
    volatile uint64_t sink = f(a, b, n); /* warm-up */
    long long reps = 1, t = 0;
    for (;;) {
        long long t0 = now_ns();
        for (long long r = 0; r < reps; r++) sink += f(a, b, n);
        t = now_ns() - t0;
        if (t >= TARGET_NS / 16 || reps >= (1LL << 24)) break;
        reps *= 2;
    }
    if (t < 1) t = 1;
    long long scaled = (long long)((double)reps * (double)TARGET_NS / (double)t);
    if (scaled < 1) scaled = 1;
    if (scaled > (1LL << 26)) scaled = 1LL << 26;
    long long t0 = now_ns();
    for (long long r = 0; r < scaled; r++) sink += f(a, b, n);
    t = now_ns() - t0;
    (void)sink;
    *reps_out = scaled;
    return t;
}

/* P6.0d. The buffer as reset_b leaves it, and the byte range one call changes. */
static uint8_t *fresh_b;
static size_t dirty_lo, dirty_hi;

/* Does the kernel consume input that it changes? True when a second call without a reset returns or
 * leaves something else, or when a call overwrites initial (nonzero) contents: sorting twice gives
 * the same bytes, but the second sort sees sorted data. For every kernel of both suites this is the
 * same answer as MemorySanitizer's to "does it read a byte of the buffer that it later changes?"
 * (ROADMAP P6.0d). Decided on the reference, so both sides are timed the same way. */
static int consumes_input(const Case *k) {
    uint8_t *after = malloc(BBYTES);
    if (!fresh_b) fresh_b = malloc(BBYTES);
    if (!after || !fresh_b) { fprintf(stderr, "out of memory\n"); exit(2); }
    reset_b(BUF_R, k->bkind);
    memcpy(fresh_b, BUF_R, BBYTES);
    const uint64_t v1 = k->r(k->a, BUF_R, k->n);
    memcpy(after, BUF_R, BBYTES);
    const uint64_t v2 = k->r(k->a, BUF_R, k->n);
    int consumes = v1 != v2 || memcmp(after, BUF_R, BBYTES) != 0;
    dirty_lo = BBYTES;
    dirty_hi = 0;
    for (size_t i = 0; i < BBYTES; i++) {
        if (fresh_b[i] == after[i]) continue;
        if (i < dirty_lo) dirty_lo = i;
        dirty_hi = i + 1;
        if (fresh_b[i] != 0) consumes = 1;
    }
    free(after);
    return consumes;
}

/* Like time_side, for a kernel that consumes its input: every call is timed alone, on a restored
 * buffer, until the calls add up to TARGET_NS. The cost of reading the clock is subtracted. */
static long long time_side_fresh(kern_fn f, const Case *k, uint8_t *b, long long *reps_out) {
    long long clock_cost = 1LL << 40;
    for (int i = 0; i < 1000; i++) {
        const long long t0 = now_ns(), t1 = now_ns(), t2 = now_ns();
        if (t2 - t0 < 2 * clock_cost) clock_cost = (t2 - t0) / 2;
        (void)t1;
    }
    uint64_t want = 0;
    long long reps = 0, total = 0, warm = 0;
    for (int timed = 0; timed < 2; timed++) {
        while (timed ? total < TARGET_NS && reps < (1LL << 26) : warm < TARGET_NS / 16 && reps < (1LL << 20)) {
            memcpy(b + dirty_lo, fresh_b + dirty_lo, dirty_hi - dirty_lo);
            const long long t0 = now_ns();
            const uint64_t v = f(k->a, b, k->n);
            const long long t = now_ns() - t0 - clock_cost;
            if (reps == 0 && !timed) want = v;
            if (v != want) {
                fprintf(stderr, "STALE INPUT %s: a restored call returned %016llx, the first %016llx\n", k->name,
                        (unsigned long long)v, (unsigned long long)want);
                exit(3);
            }
            if (timed) total += t > 0 ? t : 0; else warm += t > 0 ? t : 1;
            reps++;
        }
        if (!timed) reps = 0;
    }
    *reps_out = reps;
    return total;
}

/* Cases named on the command line are skipped (reported as `skip`): an external reference
 * backend that cannot express a kernel links an aborting placeholder for it instead. */
static int skipped(const char *name, int argc, char **argv) {
    for (int i = 1; i < argc; i++)
        if (strcmp(argv[i], name) == 0) return 1;
    return 0;
}

int main(int argc, char **argv) {
    bench_platform_init();
    init_inputs();
    const Case *cases;
    const int ncases = suite_cases(&cases);

    int bad = 0;
    for (int c = 0; c < ncases; c++) {
        const Case *k = &cases[c];
        if (skipped(k->name, argc, argv)) continue;
        reset_b(BUF_H, k->bkind);
        reset_b(BUF_R, k->bkind);
        uint64_t hv = k->h(k->a, BUF_H, k->n);
        uint64_t rv = k->r(k->a, BUF_R, k->n);
        if (hv != rv || memcmp(BUF_H, BUF_R, k->check_bytes) != 0) {
            fprintf(stderr, "MISMATCH %s: hadron=%016llx ref=%016llx buffer=%s\n", k->name,
                    (unsigned long long)hv, (unsigned long long)rv,
                    memcmp(BUF_H, BUF_R, k->check_bytes) == 0 ? "equal" : "differs");
            bad = 1;
        }
    }
    if (bad) return 2;
#ifdef HB_CHECK_ONLY
    /* xcheck (P6.0b): correctness only, no timing. */
    printf("checked %d cases\n", ncases);
    return 0;
#endif

    for (int c = 0; c < ncases; c++) {
        const Case *k = &cases[c];
        if (skipped(k->name, argc, argv)) {
            printf("skip %s %s\n", k->name, k->group);
            continue;
        }
        long long hr, rr, ht, rt;
        const int refresh = consumes_input(k);
        reset_b(BUF_H, k->bkind);
        reset_b(BUF_R, k->bkind);
        if (refresh) {
            ht = time_side_fresh(k->h, k, BUF_H, &hr);
            rt = time_side_fresh(k->r, k, BUF_R, &rr);
        } else {
            ht = time_side(k->h, k->a, BUF_H, k->n, &hr);
            rt = time_side(k->r, k->a, BUF_R, k->n, &rr);
        }
        printf("case %s %s %lld %lld %lld %lld %s\n", k->name, k->group, hr, ht, rr, rt, refresh ? "refreshed" : "reused");
    }
    return 0;
}
