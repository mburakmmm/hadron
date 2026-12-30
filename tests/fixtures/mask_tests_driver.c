/* Oracle for tests/fixtures/mask_tests.hir. Exit status 0 = passed. */
#include <stdint.h>
#include <stdio.h>

int64_t mt_v(const int8_t *, intptr_t);
static uint64_t r_v(const int8_t *a, intptr_t n) {
    uint64_t s = 7;
    for (intptr_t i = 0; i < n; i++) {
        s *= 31;
        switch ((int64_t)a[i]) {
        case 97:         case 101:         case 105:         case 111:         case 117: s += (uint64_t)i + 1; break;
        default: break;
        }
    }
    return s;
}
int64_t mt_w(const int32_t *, intptr_t);
static uint64_t r_w(const int32_t *a, intptr_t n) {
    uint64_t s = 7;
    for (intptr_t i = 0; i < n; i++) {
        s *= 31;
        switch ((int64_t)a[i]) {
        case 9:         case 10:         case 13:         case 32:         case 0: s += (uint64_t)i + 1; break;
        default: break;
        }
    }
    return s;
}
int64_t mt_x(const int64_t *, intptr_t);
static uint64_t r_x(const int64_t *a, intptr_t n) {
    uint64_t s = 7;
    for (intptr_t i = 0; i < n; i++) {
        s *= 31;
        switch ((int64_t)a[i]) {
        case -64:         case -1:         case -9:         case -33: s += (uint64_t)i + 1; break;
        default: break;
        }
    }
    return s;
}
int64_t mt_y(const int16_t *, intptr_t);
static uint64_t r_y(const int16_t *a, intptr_t n) {
    uint64_t s = 7;
    for (intptr_t i = 0; i < n; i++) {
        s *= 31;
        switch ((int64_t)a[i]) {
        case -32768:         case -32705:         case -32740: case -32720: s += (uint64_t)i + 1; break;
        default: break;
        }
    }
    return s;
}
int64_t mt_z(const int32_t *, intptr_t);
static uint64_t r_z(const int32_t *a, intptr_t n) {
    uint64_t s = 7;
    for (intptr_t i = 0; i < n; i++) {
        s *= 31;
        switch ((int64_t)a[i]) {
        case 2147483647:         case 2147483600:         case 2147483610: case 2147483630: s += (uint64_t)i + 1; break;
        default: break;
        }
    }
    return s;
}
int64_t mt_u(const int8_t *, intptr_t);
static uint64_t r_u(const int8_t *a, intptr_t n) {
    uint64_t s = 7;
    for (intptr_t i = 0; i < n; i++) {
        s *= 31;
        switch ((int64_t)a[i]) {
        case 63:         case 1:         case 30:         case 62: s += (uint64_t)i + 1; break;
        default: break;
        }
    }
    return s;
}

static unsigned checks, failures;
static void same(const char *what, intptr_t n, uint64_t got, uint64_t want) {
    checks++;
    if (got != want && failures++ < 8) printf("mask_tests mismatch: %s n=%d got 0x%llx expected 0x%llx\n", what, (int)n, (unsigned long long)got, (unsigned long long)want);
}

int main(void) {
    uint64_t r = 88172645463325252u;
    {
        static int8_t a[1024];
        static const int64_t v[] = {97, 101, 105, 111, 117};
        for (int round = 0; round < 64; round++) {
            for (int i = 0; i < 1024; i++) {
                r ^= r << 13; r ^= r >> 7; r ^= r << 17;
                uint64_t near = (uint64_t)v[r % (sizeof v / sizeof *v)] + (r >> 8) % 5 - 2;
                a[i] = (int8_t)(round < 2 ? (uint64_t)(round * 1024 + i) - 1024 : r >> 60 == 0 ? r >> 7 : r >> 60 < 5 ? near + (r >> 20) % 200 - 100 : near);
            }
            for (intptr_t n = 0; n <= 1024; n = n * 3 + 1) same("v", n, (uint64_t)mt_v(a, n), r_v(a, n));
        }
    }
    {
        static int32_t a[1024];
        static const int64_t v[] = {9, 10, 13, 32, 0};
        for (int round = 0; round < 64; round++) {
            for (int i = 0; i < 1024; i++) {
                r ^= r << 13; r ^= r >> 7; r ^= r << 17;
                uint64_t near = (uint64_t)v[r % (sizeof v / sizeof *v)] + (r >> 8) % 5 - 2;
                a[i] = (int32_t)(round < 2 ? (uint64_t)(round * 1024 + i) - 1024 : r >> 60 == 0 ? r >> 7 : r >> 60 < 5 ? near + (r >> 20) % 200 - 100 : near);
            }
            for (intptr_t n = 0; n <= 1024; n = n * 3 + 1) same("w", n, (uint64_t)mt_w(a, n), r_w(a, n));
        }
    }
    {
        static int64_t a[1024];
        static const int64_t v[] = {-64, -1, -9, -33};
        for (int round = 0; round < 64; round++) {
            for (int i = 0; i < 1024; i++) {
                r ^= r << 13; r ^= r >> 7; r ^= r << 17;
                uint64_t near = (uint64_t)v[r % (sizeof v / sizeof *v)] + (r >> 8) % 5 - 2;
                a[i] = (int64_t)(round < 2 ? (uint64_t)(round * 1024 + i) - 1024 : r >> 60 == 0 ? r >> 7 : r >> 60 < 5 ? near + (r >> 20) % 200 - 100 : near);
            }
            for (intptr_t n = 0; n <= 1024; n = n * 3 + 1) same("x", n, (uint64_t)mt_x(a, n), r_x(a, n));
        }
    }
    {
        static int16_t a[1024];
        static const int64_t v[] = {-32768, -32705, -32740, -32720};
        for (int round = 0; round < 64; round++) {
            for (int i = 0; i < 1024; i++) {
                r ^= r << 13; r ^= r >> 7; r ^= r << 17;
                uint64_t near = (uint64_t)v[r % (sizeof v / sizeof *v)] + (r >> 8) % 5 - 2;
                a[i] = (int16_t)(round < 2 ? (uint64_t)(round * 1024 + i) - 1024 : r >> 60 == 0 ? r >> 7 : r >> 60 < 5 ? near + (r >> 20) % 200 - 100 : near);
            }
            for (intptr_t n = 0; n <= 1024; n = n * 3 + 1) same("y", n, (uint64_t)mt_y(a, n), r_y(a, n));
        }
    }
    {
        static int32_t a[1024];
        static const int64_t v[] = {2147483647, 2147483600, 2147483610, 2147483630};
        for (int round = 0; round < 64; round++) {
            for (int i = 0; i < 1024; i++) {
                r ^= r << 13; r ^= r >> 7; r ^= r << 17;
                uint64_t near = (uint64_t)v[r % (sizeof v / sizeof *v)] + (r >> 8) % 5 - 2;
                a[i] = (int32_t)(round < 2 ? (uint64_t)(round * 1024 + i) - 1024 : r >> 60 == 0 ? r >> 7 : r >> 60 < 5 ? near + (r >> 20) % 200 - 100 : near);
            }
            for (intptr_t n = 0; n <= 1024; n = n * 3 + 1) same("z", n, (uint64_t)mt_z(a, n), r_z(a, n));
        }
    }
    {
        static int8_t a[1024];
        static const int64_t v[] = {63, 1, 30, 62};
        for (int round = 0; round < 64; round++) {
            for (int i = 0; i < 1024; i++) {
                r ^= r << 13; r ^= r >> 7; r ^= r << 17;
                uint64_t near = (uint64_t)v[r % (sizeof v / sizeof *v)] + (r >> 8) % 5 - 2;
                a[i] = (int8_t)(round < 2 ? (uint64_t)(round * 1024 + i) - 1024 : r >> 60 == 0 ? r >> 7 : r >> 60 < 5 ? near + (r >> 20) % 200 - 100 : near);
            }
            for (intptr_t n = 0; n <= 1024; n = n * 3 + 1) same("u", n, (uint64_t)mt_u(a, n), r_u(a, n));
        }
    }
    printf("mask_tests: %u checks, %u failures\n", checks, failures);
    return failures != 0;
}
