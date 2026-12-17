/* Prints the xcheck CPU profiles the executing host can run ("baseline", "v2", "v3"), so
 * tools/xcheck_run.sh never executes objects whose instructions the hardware or OS lacks.
 * Reads CPUID/XGETBV directly: `__builtin_cpu_supports` needs a compiler-rt symbol that some
 * toolchains (e.g. zig cc for Windows) do not link. */
#include <stdio.h>

#if defined(__x86_64__)
#include <cpuid.h>

static unsigned long long xcr0(void) {
    unsigned lo, hi;
    __asm__ volatile("xgetbv" : "=a"(lo), "=d"(hi) : "c"(0));
    return ((unsigned long long)hi << 32) | lo;
}
#endif

int main(void) {
#if defined(__x86_64__)
    unsigned a, b, c, d;
    if (!__get_cpuid(1, &a, &b, &c, &d)) {
        printf("baseline\n");
        return 0;
    }
    int ssse3 = (c >> 9) & 1, sse41 = (c >> 19) & 1, sse42 = (c >> 20) & 1, popcnt = (c >> 23) & 1;
    int fma = (c >> 12) & 1, osxsave = (c >> 27) & 1, avx = (c >> 28) & 1, f16c = (c >> 29) & 1;
    int avx_os = osxsave && avx && (xcr0() & 6) == 6; /* OS saves XMM and YMM state */
    int avx2 = 0, bmi1 = 0, bmi2 = 0;
    if (__get_cpuid_max(0, 0) >= 7) {
        __cpuid_count(7, 0, a, b, c, d);
        bmi1 = (b >> 3) & 1;
        avx2 = (b >> 5) & 1;
        bmi2 = (b >> 8) & 1;
    }
    int v2 = ssse3 && sse41 && sse42 && popcnt;
    int v3 = v2 && avx_os && avx2 && fma && bmi1 && bmi2 && f16c;
    printf("baseline%s%s\n", v2 ? " v2" : "", v3 ? " v3" : "");
#else
    printf("baseline\n");
#endif
    return 0;
}
