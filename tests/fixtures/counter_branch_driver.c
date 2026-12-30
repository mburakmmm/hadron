/* Oracle for tests/fixtures/counter_branch.hir. Exit status 0 = passed. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int64_t cb_phases(const int64_t *, int64_t);
int64_t cb_down(const int64_t *, int64_t *, int64_t);
int64_t cb_narrow(int64_t, int64_t);

static unsigned checks, failures;
static void same(const char *what, int k, uint64_t got, uint64_t want) {
    checks++;
    if (got != want && failures++ < 8) printf("counter_branch mismatch: %s case %d got 0x%llx expected 0x%llx\n", what, k, (unsigned long long)got, (unsigned long long)want);
}
static uint64_t rotl(uint64_t x, int n) { return x << n | x >> (64 - n); }
static uint64_t mix(uint64_t s, uint64_t k) {
    uint64_t a = s + k, d = (rotl(a, 13) ^ k) * 1099511628211u;
    return rotl((d ^ d >> 29) + 77, 32) ^ a;
}
static uint64_t phases(const int64_t *p, uint64_t seed) {
    volatile int trips = 13;
    uint64_t s = seed;
    for (int i = 0; i < trips; i++) {
        uint64_t w = i < 8 ? (uint64_t)p[i] : i == 9 ? seed ^ 238 : 255;
        s = mix(s, w);
        for (int r = 0; r < (i < 8 ? 2 : 1); r++) s = mix(s, w);
    }
    return s;
}
static uint64_t down(const int64_t *p, int64_t *out, int64_t stop) {
    volatile int first = 28;
    uint64_t s = 1;
    for (int i = first; i >= 0; i -= 2) {
        if (p[i] == stop) return s;
        uint64_t z = mix(mix(s, (uint64_t)p[i]), (uint64_t)p[i]);
        if (i % 6 != 0) out[i] = (int64_t)z;
        else z = mix(z, s);
        s = z;
    }
    return s;
}
static uint64_t narrow(uint64_t x, uint64_t d) {
    volatile int first = -6;
    uint64_t s = x;
    for (int i = first; i < 7; i++) {
        s = mix(mix(s, (uint64_t)(int64_t)i), x);
        if (i < 0) s *= 9;
        else if (i == 5) s /= d;
    }
    return s;
}

int main(void) {
    static int64_t p[32], a[32], b[32];
    uint64_t r = 88172645463325252u;
    for (int k = 0; k < 400; k++) {
        for (int i = 0; i < 32; i++) { r ^= r << 13; r ^= r >> 7; r ^= r << 17; p[i] = (int64_t)(k % 5 ? r : r % 3); }
        same("phases", k, (uint64_t)cb_phases(p, (int64_t)r), phases(p, r));
        memset(a, 0, sizeof a); memset(b, 0, sizeof b);
        int64_t stop = k % 4 ? p[k % 32] : 12345;
        same("down", k, (uint64_t)cb_down(p, a, stop), down(p, b, stop));
        for (int i = 0; i < 32; i++) same("down store", k, (uint64_t)a[i], (uint64_t)b[i]);
        uint64_t d = (r >> (k % 60)) | 1;
        same("narrow", k, (uint64_t)cb_narrow((int64_t)r, (int64_t)d), narrow(r, d));
    }
    printf("counter_branch: %u checks, %u failures\n", checks, failures);
    return failures != 0;
}
