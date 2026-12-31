/* M06/N01 variables in stack slots, as a front end without SSA writes them: loops, fields, results by address,
 * an address that escapes, a slot written on one path only. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int64_t ss_loop(const int64_t *a, int64_t n);
int64_t ss_fields(int64_t n);
int64_t ss_escape(int64_t n);
int64_t ss_switch(int32_t k, int64_t n);

void ss_touch(int64_t *p) {
    p[0] += 11;
    p[1] ^= 0x5555555500000001;
}

static int bad;
static void eq(const char *what, int64_t n, int64_t got, int64_t want) {
    if (got != want && bad++ < 10) printf("%s(%lld): got %lld, want %lld\n", what, (long long)n, (long long)got, (long long)want);
}

int main(void) {
    int64_t a[40];
    uint64_t s = 88172645463325252u;
    for (int i = 0; i < 40; i++) {
        s ^= s << 13, s ^= s >> 7, s ^= s << 17;
        a[i] = (int64_t)(s % 2000001) - 1000000;
    }
    for (int n = 0; n <= 40; n++) {
        int64_t sum = 0, best = 0;
        for (int i = 0; i < n; i++) {
            int64_t v = a[i] < 0 ? -a[i] : a[i];
            sum += v;
            if (v > best) best = v;
        }
        eq("ss_loop", n, ss_loop(a, n), sum ^ best * 1000003);
    }
    for (int i = 0; i < 40; i++) {
        int64_t n = a[i], p[2] = {n, n}, o = n;
        eq("ss_fields", n, ss_fields(n), ((int64_t)((double)(n % 7) * 2.5) + (int32_t)(n / 7)) * 31 + (int8_t)n);
        ss_touch(p);
        uint32_t h;
        memcpy(&h, (char *)p + 4, 4);
        eq("ss_escape", n, ss_escape(n), ((p[0] * 3 + p[1]) ^ o) + (int64_t)h);
        for (int k = -1; k < 4; k++) eq("ss_switch", n * 10 + k, ss_switch(k, n), k == 0 ? 5 : k == 2 ? n + (int32_t)(n * 4) : n);
    }
    if (bad) return 1;
    puts("stack_slots ok");
    return 0;
}
