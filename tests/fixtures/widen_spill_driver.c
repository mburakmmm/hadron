/* 32-bit values extended to 64 bits and spilled over calls that dirty the stack: a spill slot is written whole.
 * `ws_load` comes from the report of the Nox back end (2026-12-31), `ws_mix` from gen/widen.py of the dev kit,
 * which also computed its result. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int64_t ws_load(const int32_t *p, const int64_t *q);
int64_t ws_mix(int64_t *m);

void ws_dirty(int64_t v) {
    volatile char b[4096];
    memset((void *)b, 0xff, sizeof b);
    (void)v;
}

int main(void) {
    int32_t p = 5;
    int64_t q = 0, got = ws_load(&p, &q);
    uint64_t r = 0;
    int bad = got != 5;
    if (bad) printf("ws_load: got %llx, want 5\n", (unsigned long long)got);
    for (uint64_t t = 0; t < 6; t++) {
        int64_t m[16];
        for (uint64_t i = 0; i < 16; i++) m[i] = (int64_t)(t * 0x9E3779B97F4A7C15u + i * 0xD1B54A32D192ED03u + (i << 61));
        ws_dirty(0);
        r = r * 1000003 + (uint64_t)ws_mix(m);
    }
    if (r != 0xc1b969770cffb3d9u) {
        printf("ws_mix: got %016llx, want c1b969770cffb3d9\n", (unsigned long long)r);
        bad = 1;
    }
    if (bad) return 1;
    puts("widen_spill ok");
    return 0;
}
