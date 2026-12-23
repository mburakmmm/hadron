/* M05P/P1.3 runtime suite driver. Links runtime_suite.o (Hadron, h_*) with runtime_suite_ref.o
 * (C reference, r_*). For every case: reset the output buffer, run the Hadron kernel and the
 * reference once and compare the return value and the output bytes exactly (any mismatch is
 * reported and the run fails with exit status 2); then time each side separately, calibrating its
 * repetition count to about TARGET_NS. Output, one line per case:
 *     case <name> <group> <hadron_reps> <hadron_ns> <ref_reps> <ref_ns>                         */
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
static long long now_ns(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (long long)t.tv_sec * 1000000000LL + t.tv_nsec;
}
#endif



/* Calibrates by doubling a batch until it takes at least TARGET_NS / 16 (robust to coarse clocks:
 * macOS CLOCK_MONOTONIC ticks in microseconds), scales it to about TARGET_NS, then times it. */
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
        long long hr, rr;
        reset_b(BUF_H, k->bkind);
        reset_b(BUF_R, k->bkind);
        long long ht = time_side(k->h, k->a, BUF_H, k->n, &hr);
        long long rt = time_side(k->r, k->a, BUF_R, k->n, &rr);
        printf("case %s %s %lld %lld %lld %lld\n", k->name, k->group, hr, ht, rr, rt);
    }
    return 0;
}
