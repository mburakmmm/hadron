/* Global data with `addr(@symbol, offset)` and function addresses as numbers, read from C
 * (E1 and E2 of the report of the Nox back end, 2026-12-31). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

struct slot { int32_t a; const void *p; int64_t b; const void *q; };
typedef int64_t (*fn)(int64_t);

int32_t c_table[16];
int64_t from_driver(int64_t x) { return x + 1000; }

extern int32_t words[8];
extern const char *text, *text_ro;
extern const int32_t *inside, *behind, *from_c;
extern const char *before, *far, *far_down, *itself;
extern const int64_t *into_zeros;
extern struct slot slots[2];
extern fn vtable[2];

const int64_t *zeros_addr(void);
int32_t read_text(intptr_t i);
int64_t twice_addr(void);
intptr_t driver_addr(void);
int64_t addr_of(fn f);
int32_t low_half(fn f);
int64_t call_number(int64_t n, int64_t x);
int64_t hidden(_Bool pick, int64_t x);
int64_t null_number(void);
int64_t by_value(int64_t a, int64_t b);
int64_t self_check(void);
int64_t raw_slot(int64_t n);
int64_t raw_param(int64_t *p, int64_t x);
int32_t raw_global(int64_t x);
int64_t raw_both(int64_t x, int64_t y);

static int bad;
#define CHECK(c) do { if (!(c)) { printf("line %d: %s\n", __LINE__, #c); bad = 1; } } while (0)
#define N(p) ((int64_t)(intptr_t)(p))

int main(void) {
    for (int i = 0; i < 16; i++) c_table[i] = 100 + i;
    CHECK(strcmp(text, "hello") == 0 && text == text_ro);
    CHECK(((const int64_t *)text)[-1] == 5 && ((const int64_t *)text)[-2] == -1);
    CHECK(inside == words + 3 && *inside == 13 && behind == words + 8);
    CHECK(N(before) == N(words) - 4 && N(far) == N(words) + INT32_MAX && N(far_down) == N(words) - 4096);
    CHECK(into_zeros == zeros_addr() + 3 && *into_zeros == 0);
    CHECK(from_c == c_table + 5 && *from_c == 105);
    CHECK(N(itself) == N(&itself) + 8);
    CHECK(slots[0].a == 7 && slots[0].b == 8 && slots[1].a == 9 && slots[1].b == 10);
    CHECK(slots[0].p == text + 1 && slots[0].q == words + 1);
    CHECK(slots[1].p == c_table + 15 && slots[1].q == &slots[1]);
    CHECK(read_text(4) == 'o');

    CHECK(vtable[0](4) == 8 && vtable[1](4) == 1004);
    CHECK(twice_addr() == N(vtable[0]) && addr_of(vtable[0]) == twice_addr());
    CHECK(driver_addr() == (intptr_t)vtable[1] && ((fn)driver_addr())(1) == 1001);
    CHECK(low_half(vtable[0]) == (int32_t)twice_addr());
    CHECK(call_number(twice_addr(), 21) == 42 && call_number(N(from_driver), 21) == 1021);
    CHECK(hidden(1, 50) == 100 && hidden(0, 50) == 1050);
    CHECK(null_number() == 1 && by_value(3, 10) == 7);
    CHECK(self_check() == 42 + 100 + 1 + 7 + 'e' + 13);
    int64_t z = 0;
    CHECK(raw_slot(3) == 7 && raw_param(&z, N(&z)) == 7 && raw_both(N(&z), N(&z)) == 7);
    CHECK(raw_global(N(words)) == 7);
    if (!bad) puts("address_data ok");
    return bad;
}
