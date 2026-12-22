/* Oracle for tests/fixtures/minmax_red.hir (M05P/P4.2 min/max reductions).
 *
 * Expected values are computed here as a strict left fold with HIR semantics (HIR.md §4, §5.2),
 * independently of Hadron: integer min/max on the signed or unsigned interpretation; fmin/fmax
 * return the canonical quiet NaN if either operand is NaN and order -0 below +0; fminnum picks the
 * numeric operand when exactly one is NaN; fadd is IEEE round-to-nearest. FP results are compared
 * bit-exactly (NaN payloads included). Inputs: pseudo-random data with NaN payloads, -0/+0 and
 * extreme integers at every position, every length 0..70 (vector bodies, tails and zero trips),
 * NaN-payload and ordinary initial values. Exit 0 = pass. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

static int failures, checks;

int32_t smin_i32(const int32_t *, intptr_t, int32_t);
int32_t smax_i32(const int32_t *, intptr_t, int32_t);
int8_t umin_i8(const int8_t *, intptr_t, int8_t);
int8_t smax_i8(const int8_t *, intptr_t, int8_t);
int16_t umax_i16(const int16_t *, intptr_t, int16_t);
int16_t smin_i16(const int16_t *, intptr_t, int16_t);
int64_t smin_i64(const int64_t *, intptr_t, int64_t);
int64_t umax_i64(const int64_t *, intptr_t, int64_t);
int32_t umin_u32(const int32_t *, intptr_t, int32_t);
float fmin_f32(const float *, intptr_t, float);
float fmax_f32(const float *, intptr_t, float);
double fmin_f64(const double *, intptr_t, double);
double fmax_f64(const double *, intptr_t, double);
float fminnum_f32(const float *, intptr_t, float);
float fsum_f32(const float *, intptr_t, float);
int32_t eqsel_i32(const int32_t *, intptr_t, int32_t);
int32_t mms_i32(const int32_t *, intptr_t, int32_t);

static uint64_t rs = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs; }
static uint32_t f2u(float f) { uint32_t u; memcpy(&u, &f, 4); return u; }
static float u2f(uint32_t u) { float f; memcpy(&f, &u, 4); return f; }
static uint64_t d2u(double f) { uint64_t u; memcpy(&u, &f, 8); return u; }
static double u2d(uint64_t u) { double f; memcpy(&f, &u, 8); return f; }
static int isnanf_(float x) { return (f2u(x) & 0x7fffffffu) > 0x7f800000u; }
static int isnand_(double x) { return (d2u(x) & 0x7fffffffffffffffull) > 0x7ff0000000000000ull; }
static float cnanf(void) { return u2f(0x7fc00000u); }
static double cnand(void) { return u2d(0x7ff8000000000000ull); }
static float hfminf(float a, float b) {
    if (isnanf_(a) || isnanf_(b)) return cnanf();
    if (a == b) return (f2u(a) & 0x80000000u) ? a : b; /* -0 below +0 */
    return a < b ? a : b;
}
static float hfmaxf(float a, float b) {
    if (isnanf_(a) || isnanf_(b)) return cnanf();
    if (a == b) return (f2u(a) & 0x80000000u) ? b : a;
    return a > b ? a : b;
}
static double hfmind(double a, double b) {
    if (isnand_(a) || isnand_(b)) return cnand();
    if (a == b) return (d2u(a) >> 63) ? a : b;
    return a < b ? a : b;
}
static double hfmaxd(double a, double b) {
    if (isnand_(a) || isnand_(b)) return cnand();
    if (a == b) return (d2u(a) >> 63) ? b : a;
    return a > b ? a : b;
}
static float hfminnumf(float a, float b) {
    if (isnanf_(a) && isnanf_(b)) return cnanf();
    if (isnanf_(a)) return b;
    if (isnanf_(b)) return a;
    return hfminf(a, b);
}
static float hfaddf(float a, float b) {
    volatile float r = a + b;
    return isnanf_(r) ? cnanf() : r;
}

#define N 72

static void t_smin_i32(void) {
    static int32_t v[N];
    const int32_t inits[] = { (int32_t)(uint32_t)0, (int32_t)(uint32_t)1, (int32_t)(uint32_t)-1, (int32_t)((uint32_t)1 << 31), (int32_t)(((uint32_t)1 << 31) - 1), (int32_t)(uint32_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint32_t e[4] = { (uint32_t)0x7fffffff, (uint32_t)0x80000000, (uint32_t)0xffffffff, (uint32_t)0 };
            v[i] = (int32_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint32_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int32_t acc = inits[k];
                for (int i = 0; i < n; i++) { int32_t x = v[i]; acc = x < acc ? x : acc; }
                int32_t want = acc, got = smin_i32(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL smin_i32 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint32_t)got, (unsigned long long)(uint32_t)want);
                }
            }
        }
    }
}

static void t_smax_i32(void) {
    static int32_t v[N];
    const int32_t inits[] = { (int32_t)(uint32_t)0, (int32_t)(uint32_t)1, (int32_t)(uint32_t)-1, (int32_t)((uint32_t)1 << 31), (int32_t)(((uint32_t)1 << 31) - 1), (int32_t)(uint32_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint32_t e[4] = { (uint32_t)0x7fffffff, (uint32_t)0x80000000, (uint32_t)0xffffffff, (uint32_t)0 };
            v[i] = (int32_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint32_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int32_t acc = inits[k];
                for (int i = 0; i < n; i++) { int32_t x = v[i]; acc = x > acc ? x : acc; }
                int32_t want = acc, got = smax_i32(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL smax_i32 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint32_t)got, (unsigned long long)(uint32_t)want);
                }
            }
        }
    }
}

static void t_umin_i8(void) {
    static int8_t v[N];
    const int8_t inits[] = { (int8_t)(uint8_t)0, (int8_t)(uint8_t)1, (int8_t)(uint8_t)-1, (int8_t)((uint8_t)1 << 7), (int8_t)(((uint8_t)1 << 7) - 1), (int8_t)(uint8_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint8_t e[4] = { (uint8_t)0x7f, (uint8_t)0x80, (uint8_t)0xff, (uint8_t)0 };
            v[i] = (int8_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint8_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int8_t acc = inits[k];
                for (int i = 0; i < n; i++) { int8_t x = v[i]; acc = (uint8_t)x < (uint8_t)acc ? x : acc; }
                int8_t want = acc, got = umin_i8(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL umin_i8 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint8_t)got, (unsigned long long)(uint8_t)want);
                }
            }
        }
    }
}

static void t_smax_i8(void) {
    static int8_t v[N];
    const int8_t inits[] = { (int8_t)(uint8_t)0, (int8_t)(uint8_t)1, (int8_t)(uint8_t)-1, (int8_t)((uint8_t)1 << 7), (int8_t)(((uint8_t)1 << 7) - 1), (int8_t)(uint8_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint8_t e[4] = { (uint8_t)0x7f, (uint8_t)0x80, (uint8_t)0xff, (uint8_t)0 };
            v[i] = (int8_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint8_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int8_t acc = inits[k];
                for (int i = 0; i < n; i++) { int8_t x = v[i]; acc = x > acc ? x : acc; }
                int8_t want = acc, got = smax_i8(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL smax_i8 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint8_t)got, (unsigned long long)(uint8_t)want);
                }
            }
        }
    }
}

static void t_umax_i16(void) {
    static int16_t v[N];
    const int16_t inits[] = { (int16_t)(uint16_t)0, (int16_t)(uint16_t)1, (int16_t)(uint16_t)-1, (int16_t)((uint16_t)1 << 15), (int16_t)(((uint16_t)1 << 15) - 1), (int16_t)(uint16_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint16_t e[4] = { (uint16_t)0x7fff, (uint16_t)0x8000, (uint16_t)0xffff, (uint16_t)0 };
            v[i] = (int16_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint16_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int16_t acc = inits[k];
                for (int i = 0; i < n; i++) { int16_t x = v[i]; acc = (uint16_t)x > (uint16_t)acc ? x : acc; }
                int16_t want = acc, got = umax_i16(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL umax_i16 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint16_t)got, (unsigned long long)(uint16_t)want);
                }
            }
        }
    }
}

static void t_smin_i16(void) {
    static int16_t v[N];
    const int16_t inits[] = { (int16_t)(uint16_t)0, (int16_t)(uint16_t)1, (int16_t)(uint16_t)-1, (int16_t)((uint16_t)1 << 15), (int16_t)(((uint16_t)1 << 15) - 1), (int16_t)(uint16_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint16_t e[4] = { (uint16_t)0x7fff, (uint16_t)0x8000, (uint16_t)0xffff, (uint16_t)0 };
            v[i] = (int16_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint16_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int16_t acc = inits[k];
                for (int i = 0; i < n; i++) { int16_t x = v[i]; acc = x < acc ? x : acc; }
                int16_t want = acc, got = smin_i16(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL smin_i16 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint16_t)got, (unsigned long long)(uint16_t)want);
                }
            }
        }
    }
}

static void t_smin_i64(void) {
    static int64_t v[N];
    const int64_t inits[] = { (int64_t)(uint64_t)0, (int64_t)(uint64_t)1, (int64_t)(uint64_t)-1, (int64_t)((uint64_t)1 << 63), (int64_t)(((uint64_t)1 << 63) - 1), (int64_t)(uint64_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint64_t e[4] = { (uint64_t)0x7fffffffffffffffull, (uint64_t)0x8000000000000000ull, (uint64_t)0xffffffffffffffffull, (uint64_t)0 };
            v[i] = (int64_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint64_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int64_t acc = inits[k];
                for (int i = 0; i < n; i++) { int64_t x = v[i]; acc = x < acc ? x : acc; }
                int64_t want = acc, got = smin_i64(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL smin_i64 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint64_t)got, (unsigned long long)(uint64_t)want);
                }
            }
        }
    }
}

static void t_umax_i64(void) {
    static int64_t v[N];
    const int64_t inits[] = { (int64_t)(uint64_t)0, (int64_t)(uint64_t)1, (int64_t)(uint64_t)-1, (int64_t)((uint64_t)1 << 63), (int64_t)(((uint64_t)1 << 63) - 1), (int64_t)(uint64_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint64_t e[4] = { (uint64_t)0x7fffffffffffffffull, (uint64_t)0x8000000000000000ull, (uint64_t)0xffffffffffffffffull, (uint64_t)0 };
            v[i] = (int64_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint64_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int64_t acc = inits[k];
                for (int i = 0; i < n; i++) { int64_t x = v[i]; acc = (uint64_t)x > (uint64_t)acc ? x : acc; }
                int64_t want = acc, got = umax_i64(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL umax_i64 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint64_t)got, (unsigned long long)(uint64_t)want);
                }
            }
        }
    }
}

static void t_umin_u32(void) {
    static int32_t v[N];
    const int32_t inits[] = { (int32_t)(uint32_t)0, (int32_t)(uint32_t)1, (int32_t)(uint32_t)-1, (int32_t)((uint32_t)1 << 31), (int32_t)(((uint32_t)1 << 31) - 1), (int32_t)(uint32_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint32_t e[4] = { (uint32_t)0x7fffffff, (uint32_t)0x80000000, (uint32_t)0xffffffff, (uint32_t)0 };
            v[i] = (int32_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint32_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int32_t acc = inits[k];
                for (int i = 0; i < n; i++) { int32_t x = v[i]; acc = (uint32_t)x < (uint32_t)acc ? x : acc; }
                int32_t want = acc, got = umin_u32(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL umin_u32 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint32_t)got, (unsigned long long)(uint32_t)want);
                }
            }
        }
    }
}

static void t_fmin_f32(void) {
    static float v[N];
    const float inits[] = { u2f(0x7fa00042u), 0.0f, u2f(0x80000000u), u2f(0x7f800000u), u2f(0xff800000u), 3.5f, -7.0f };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            switch (r & 15) {
            case 0: { uint32_t pl = (uint32_t)(r >> 20) | 1; v[i] = u2f(0x7f800000u | (pl & (uint32_t)~(0x7f800000u | (uint32_t)1 << 31))) ; if (!(r & 16)) v[i] = u2f((uint32_t)(0xffc00000u) | 5); break; }
            case 1: v[i] = u2f((uint32_t)1 << 31); break;
            case 2: v[i] = 0; break;
            case 3: v[i] = u2f(0x7f800000u); break;
            case 4: v[i] = -u2f(0x7f800000u); break;
            default: v[i] = (float)((int64_t)r >> 50);
            }
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                float acc = inits[k];
                for (int i = 0; i < n; i++) { float x = v[i]; acc = hfminf(acc, x); }
                float want = acc, got = fmin_f32(v, n, inits[k]);
                checks++;
                if (f2u(got) != f2u(want)) {
                    failures++;
                    if (failures < 20) printf("FAIL fmin_f32 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)f2u(got), (unsigned long long)f2u(want));
                }
            }
        }
    }
}

static void t_fmax_f32(void) {
    static float v[N];
    const float inits[] = { u2f(0x7fa00042u), 0.0f, u2f(0x80000000u), u2f(0x7f800000u), u2f(0xff800000u), 3.5f, -7.0f };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            switch (r & 15) {
            case 0: { uint32_t pl = (uint32_t)(r >> 20) | 1; v[i] = u2f(0x7f800000u | (pl & (uint32_t)~(0x7f800000u | (uint32_t)1 << 31))) ; if (!(r & 16)) v[i] = u2f((uint32_t)(0xffc00000u) | 5); break; }
            case 1: v[i] = u2f((uint32_t)1 << 31); break;
            case 2: v[i] = 0; break;
            case 3: v[i] = u2f(0x7f800000u); break;
            case 4: v[i] = -u2f(0x7f800000u); break;
            default: v[i] = (float)((int64_t)r >> 50);
            }
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                float acc = inits[k];
                for (int i = 0; i < n; i++) { float x = v[i]; acc = hfmaxf(acc, x); }
                float want = acc, got = fmax_f32(v, n, inits[k]);
                checks++;
                if (f2u(got) != f2u(want)) {
                    failures++;
                    if (failures < 20) printf("FAIL fmax_f32 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)f2u(got), (unsigned long long)f2u(want));
                }
            }
        }
    }
}

static void t_fmin_f64(void) {
    static double v[N];
    const double inits[] = { u2d(0x7ff4000000000042ull), 0.0, u2d(0x8000000000000000ull), u2d(0x7ff0000000000000ull), u2d(0xfff0000000000000ull), 3.5, -7.0 };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            switch (r & 15) {
            case 0: { uint64_t pl = (uint64_t)(r >> 20) | 1; v[i] = u2d(0x7ff0000000000000ull | (pl & (uint64_t)~(0x7ff0000000000000ull | (uint64_t)1 << 63))) ; if (!(r & 16)) v[i] = u2d((uint64_t)(0xfff8000000000000ull) | 5); break; }
            case 1: v[i] = u2d((uint64_t)1 << 63); break;
            case 2: v[i] = 0; break;
            case 3: v[i] = u2d(0x7ff0000000000000ull); break;
            case 4: v[i] = -u2d(0x7ff0000000000000ull); break;
            default: v[i] = (double)((int64_t)r >> 50);
            }
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                double acc = inits[k];
                for (int i = 0; i < n; i++) { double x = v[i]; acc = hfmind(acc, x); }
                double want = acc, got = fmin_f64(v, n, inits[k]);
                checks++;
                if (d2u(got) != d2u(want)) {
                    failures++;
                    if (failures < 20) printf("FAIL fmin_f64 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)d2u(got), (unsigned long long)d2u(want));
                }
            }
        }
    }
}

static void t_fmax_f64(void) {
    static double v[N];
    const double inits[] = { u2d(0x7ff4000000000042ull), 0.0, u2d(0x8000000000000000ull), u2d(0x7ff0000000000000ull), u2d(0xfff0000000000000ull), 3.5, -7.0 };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            switch (r & 15) {
            case 0: { uint64_t pl = (uint64_t)(r >> 20) | 1; v[i] = u2d(0x7ff0000000000000ull | (pl & (uint64_t)~(0x7ff0000000000000ull | (uint64_t)1 << 63))) ; if (!(r & 16)) v[i] = u2d((uint64_t)(0xfff8000000000000ull) | 5); break; }
            case 1: v[i] = u2d((uint64_t)1 << 63); break;
            case 2: v[i] = 0; break;
            case 3: v[i] = u2d(0x7ff0000000000000ull); break;
            case 4: v[i] = -u2d(0x7ff0000000000000ull); break;
            default: v[i] = (double)((int64_t)r >> 50);
            }
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                double acc = inits[k];
                for (int i = 0; i < n; i++) { double x = v[i]; acc = hfmaxd(acc, x); }
                double want = acc, got = fmax_f64(v, n, inits[k]);
                checks++;
                if (d2u(got) != d2u(want)) {
                    failures++;
                    if (failures < 20) printf("FAIL fmax_f64 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)d2u(got), (unsigned long long)d2u(want));
                }
            }
        }
    }
}

static void t_fminnum_f32(void) {
    static float v[N];
    const float inits[] = { u2f(0x7fa00042u), 0.0f, u2f(0x80000000u), u2f(0x7f800000u), u2f(0xff800000u), 3.5f, -7.0f };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            switch (r & 15) {
            case 0: { uint32_t pl = (uint32_t)(r >> 20) | 1; v[i] = u2f(0x7f800000u | (pl & (uint32_t)~(0x7f800000u | (uint32_t)1 << 31))) ; if (!(r & 16)) v[i] = u2f((uint32_t)(0xffc00000u) | 5); break; }
            case 1: v[i] = u2f((uint32_t)1 << 31); break;
            case 2: v[i] = 0; break;
            case 3: v[i] = u2f(0x7f800000u); break;
            case 4: v[i] = -u2f(0x7f800000u); break;
            default: v[i] = (float)((int64_t)r >> 50);
            }
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                float acc = inits[k];
                for (int i = 0; i < n; i++) { float x = v[i]; acc = hfminnumf(acc, x); }
                float want = acc, got = fminnum_f32(v, n, inits[k]);
                checks++;
                if (f2u(got) != f2u(want)) {
                    failures++;
                    if (failures < 20) printf("FAIL fminnum_f32 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)f2u(got), (unsigned long long)f2u(want));
                }
            }
        }
    }
}

static void t_fsum_f32(void) {
    static float v[N];
    const float inits[] = { u2f(0x7fa00042u), 0.0f, u2f(0x80000000u), u2f(0x7f800000u), u2f(0xff800000u), 3.5f, -7.0f };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            switch (r & 15) {
            case 0: { uint32_t pl = (uint32_t)(r >> 20) | 1; v[i] = u2f(0x7f800000u | (pl & (uint32_t)~(0x7f800000u | (uint32_t)1 << 31))) ; if (!(r & 16)) v[i] = u2f((uint32_t)(0xffc00000u) | 5); break; }
            case 1: v[i] = u2f((uint32_t)1 << 31); break;
            case 2: v[i] = 0; break;
            case 3: v[i] = u2f(0x7f800000u); break;
            case 4: v[i] = -u2f(0x7f800000u); break;
            default: v[i] = (float)((int64_t)r >> 50);
            }
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                float acc = inits[k];
                for (int i = 0; i < n; i++) { float x = v[i]; acc = hfaddf(acc, x); }
                float want = acc, got = fsum_f32(v, n, inits[k]);
                checks++;
                if (f2u(got) != f2u(want)) {
                    failures++;
                    if (failures < 20) printf("FAIL fsum_f32 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)f2u(got), (unsigned long long)f2u(want));
                }
            }
        }
    }
}

static void t_eqsel_i32(void) {
    static int32_t v[N];
    const int32_t inits[] = { (int32_t)(uint32_t)0, (int32_t)(uint32_t)1, (int32_t)(uint32_t)-1, (int32_t)((uint32_t)1 << 31), (int32_t)(((uint32_t)1 << 31) - 1), (int32_t)(uint32_t)0x5a5a5a5a5a5a5a5aull };
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) {
            uint64_t r = rnd();
            uint32_t e[4] = { (uint32_t)0x7fffffff, (uint32_t)0x80000000, (uint32_t)0xffffffff, (uint32_t)0 };
            v[i] = (int32_t)((r & 7) == 0 ? e[(r >> 3) & 3] : (uint32_t)(r >> 11));
        }
        for (int n = 0; n <= 70; n++) {
            for (unsigned k = 0; k < sizeof inits / sizeof inits[0]; k++) {
                int32_t acc = inits[k];
                for (int i = 0; i < n; i++) { int32_t x = v[i]; acc = acc == x ? acc : x; }
                int32_t want = acc, got = eqsel_i32(v, n, inits[k]);
                checks++;
                if (got != want) {
                    failures++;
                    if (failures < 20) printf("FAIL eqsel_i32 round %d n %d init %u: got 0x%llx want 0x%llx\n", round, n, k, (unsigned long long)(uint32_t)got, (unsigned long long)(uint32_t)want);
                }
            }
        }
    }
}

static void t_mms_i32(void) {
    static int32_t v[N];
    for (int round = 0; round < 24; round++) {
        for (int i = 0; i < N; i++) { uint64_t r = rnd(); v[i] = (r & 7) == 0 ? (int32_t)(uint32_t)((r >> 3) & 1 ? 0x80000000u : 0x7fffffffu) : (int32_t)(r >> 13); }
        for (int n = 0; n <= 70; n++) {
            int32_t init = (int32_t)(uint32_t)rnd();
            int32_t mn = init, s = 0; uint32_t mx = (uint32_t)init;
            for (int i = 0; i < n; i++) { if (v[i] < mn) mn = v[i]; if (mx < (uint32_t)v[i]) mx = (uint32_t)v[i]; s = (int32_t)((uint32_t)s + (uint32_t)v[i]); }
            int32_t want = (int32_t)(((uint32_t)mn ^ (mx * 31u)) + (uint32_t)s);
            int32_t got = mms_i32(v, n, init);
            checks++;
            if (got != want) { failures++; if (failures < 20) printf("FAIL mms_i32 round %d n %d: got %d want %d\n", round, n, got, want); }
        }
    }
}

int main(void) {
    t_smin_i32();
    t_smax_i32();
    t_umin_i8();
    t_smax_i8();
    t_umax_i16();
    t_smin_i16();
    t_smin_i64();
    t_umax_i64();
    t_umin_u32();
    t_fmin_f32();
    t_fmax_f32();
    t_fmin_f64();
    t_fmax_f64();
    t_fminnum_f32();
    t_fsum_f32();
    t_eqsel_i32();
    t_mms_i32();
    printf("minmax_red: %d checks, %d failures\n", checks, failures);
    return failures != 0;
}
