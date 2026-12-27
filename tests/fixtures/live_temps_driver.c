/* P5.3: driver of live_temps.hir (generated file): every value kept over the operation must come out unchanged, and the result
   must be the one of the same operation with nothing else live. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef int64_t fn(const void *, const void *, const uint64_t *, uint64_t *);
fn lt_one_0, lt_one_13, lt_one_15, lt_one_16, lt_one_18;
fn lt_ueq_0, lt_ueq_13, lt_ueq_15, lt_ueq_16, lt_ueq_18;
fn lt_one32_0, lt_one32_13, lt_one32_15, lt_one32_16, lt_one32_18;
fn lt_signbit_0, lt_signbit_13, lt_signbit_15, lt_signbit_16, lt_signbit_18;
fn lt_isinf_0, lt_isinf_13, lt_isinf_15, lt_isinf_16, lt_isinf_18;
fn lt_isfinite32_0, lt_isfinite32_13, lt_isfinite32_15, lt_isfinite32_16, lt_isfinite32_18;
fn lt_sat64_0, lt_sat64_13, lt_sat64_15, lt_sat64_16, lt_sat64_18;
fn lt_satu64_0, lt_satu64_13, lt_satu64_15, lt_satu64_16, lt_satu64_18;
fn lt_sat8_0, lt_sat8_13, lt_sat8_15, lt_sat8_16, lt_sat8_18;
fn lt_satu16_0, lt_satu16_13, lt_satu16_15, lt_satu16_16, lt_satu16_18;
fn lt_tosi_0, lt_tosi_13, lt_tosi_15, lt_tosi_16, lt_tosi_18;
fn lt_sdiv_0, lt_sdiv_13, lt_sdiv_15, lt_sdiv_16, lt_sdiv_18;
fn lt_srem32_0, lt_srem32_13, lt_srem32_15, lt_srem32_16, lt_srem32_18;
fn lt_canon_0, lt_canon_13, lt_canon_15, lt_canon_16, lt_canon_18;
fn lt_canon32_0, lt_canon32_13, lt_canon32_15, lt_canon32_16, lt_canon32_18;
fn lt_h2s_0, lt_h2s_13, lt_h2s_15, lt_h2s_16, lt_h2s_18;
fn lt_s2h_0, lt_s2h_13, lt_s2h_15, lt_s2h_16, lt_s2h_18;
fn lt_b2s_0, lt_b2s_13, lt_b2s_15, lt_b2s_16, lt_b2s_18;
fn lt_s2b_0, lt_s2b_13, lt_s2b_15, lt_s2b_16, lt_s2b_18;
fn lt_mulsat_0, lt_mulsat_13, lt_mulsat_15, lt_mulsat_16, lt_mulsat_18;
fn lt_mulsatu_0, lt_mulsatu_13, lt_mulsatu_15, lt_mulsatu_16, lt_mulsatu_18;
fn lt_addsat8_0, lt_addsat8_13, lt_addsat8_15, lt_addsat8_16, lt_addsat8_18;
fn lt_chk_0, lt_chk_13, lt_chk_15, lt_chk_16, lt_chk_18;
fn lt_chk16_0, lt_chk16_13, lt_chk16_15, lt_chk16_16, lt_chk16_18;
fn lt_popcnt_0, lt_popcnt_13, lt_popcnt_15, lt_popcnt_16, lt_popcnt_18;
fn lt_vmul64_0, lt_vmul64_13, lt_vmul64_15, lt_vmul64_16, lt_vmul64_18;
fn lt_vdyn_0, lt_vdyn_13, lt_vdyn_15, lt_vdyn_16, lt_vdyn_18;
fn lt_vins_0, lt_vins_13, lt_vins_15, lt_vins_16, lt_vins_18;
fn lt_vany_0, lt_vany_13, lt_vany_15, lt_vany_16, lt_vany_18;
fn lt_vall_0, lt_vall_13, lt_vall_15, lt_vall_16, lt_vall_18;
fn lt_vred_0, lt_vred_13, lt_vred_15, lt_vred_16, lt_vred_18;
fn lt_vredmul_0, lt_vredmul_13, lt_vredmul_15, lt_vredmul_16, lt_vredmul_18;
fn lt_vcanon_0, lt_vcanon_13, lt_vcanon_15, lt_vcanon_16, lt_vcanon_18;
fn lt_frame_0, lt_frame_13, lt_frame_15, lt_frame_16, lt_frame_18;
static const int ks[] = {0, 13, 15, 16, 18};
#define NK (sizeof ks / sizeof *ks)
static const struct { const char *name; fn *f[NK]; } ops[] = {
    {"one", {lt_one_0, lt_one_13, lt_one_15, lt_one_16, lt_one_18}},
    {"ueq", {lt_ueq_0, lt_ueq_13, lt_ueq_15, lt_ueq_16, lt_ueq_18}},
    {"one32", {lt_one32_0, lt_one32_13, lt_one32_15, lt_one32_16, lt_one32_18}},
    {"signbit", {lt_signbit_0, lt_signbit_13, lt_signbit_15, lt_signbit_16, lt_signbit_18}},
    {"isinf", {lt_isinf_0, lt_isinf_13, lt_isinf_15, lt_isinf_16, lt_isinf_18}},
    {"isfinite32", {lt_isfinite32_0, lt_isfinite32_13, lt_isfinite32_15, lt_isfinite32_16, lt_isfinite32_18}},
    {"sat64", {lt_sat64_0, lt_sat64_13, lt_sat64_15, lt_sat64_16, lt_sat64_18}},
    {"satu64", {lt_satu64_0, lt_satu64_13, lt_satu64_15, lt_satu64_16, lt_satu64_18}},
    {"sat8", {lt_sat8_0, lt_sat8_13, lt_sat8_15, lt_sat8_16, lt_sat8_18}},
    {"satu16", {lt_satu16_0, lt_satu16_13, lt_satu16_15, lt_satu16_16, lt_satu16_18}},
    {"tosi", {lt_tosi_0, lt_tosi_13, lt_tosi_15, lt_tosi_16, lt_tosi_18}},
    {"sdiv", {lt_sdiv_0, lt_sdiv_13, lt_sdiv_15, lt_sdiv_16, lt_sdiv_18}},
    {"srem32", {lt_srem32_0, lt_srem32_13, lt_srem32_15, lt_srem32_16, lt_srem32_18}},
    {"canon", {lt_canon_0, lt_canon_13, lt_canon_15, lt_canon_16, lt_canon_18}},
    {"canon32", {lt_canon32_0, lt_canon32_13, lt_canon32_15, lt_canon32_16, lt_canon32_18}},
    {"h2s", {lt_h2s_0, lt_h2s_13, lt_h2s_15, lt_h2s_16, lt_h2s_18}},
    {"s2h", {lt_s2h_0, lt_s2h_13, lt_s2h_15, lt_s2h_16, lt_s2h_18}},
    {"b2s", {lt_b2s_0, lt_b2s_13, lt_b2s_15, lt_b2s_16, lt_b2s_18}},
    {"s2b", {lt_s2b_0, lt_s2b_13, lt_s2b_15, lt_s2b_16, lt_s2b_18}},
    {"mulsat", {lt_mulsat_0, lt_mulsat_13, lt_mulsat_15, lt_mulsat_16, lt_mulsat_18}},
    {"mulsatu", {lt_mulsatu_0, lt_mulsatu_13, lt_mulsatu_15, lt_mulsatu_16, lt_mulsatu_18}},
    {"addsat8", {lt_addsat8_0, lt_addsat8_13, lt_addsat8_15, lt_addsat8_16, lt_addsat8_18}},
    {"chk", {lt_chk_0, lt_chk_13, lt_chk_15, lt_chk_16, lt_chk_18}},
    {"chk16", {lt_chk16_0, lt_chk16_13, lt_chk16_15, lt_chk16_16, lt_chk16_18}},
    {"popcnt", {lt_popcnt_0, lt_popcnt_13, lt_popcnt_15, lt_popcnt_16, lt_popcnt_18}},
    {"vmul64", {lt_vmul64_0, lt_vmul64_13, lt_vmul64_15, lt_vmul64_16, lt_vmul64_18}},
    {"vdyn", {lt_vdyn_0, lt_vdyn_13, lt_vdyn_15, lt_vdyn_16, lt_vdyn_18}},
    {"vins", {lt_vins_0, lt_vins_13, lt_vins_15, lt_vins_16, lt_vins_18}},
    {"vany", {lt_vany_0, lt_vany_13, lt_vany_15, lt_vany_16, lt_vany_18}},
    {"vall", {lt_vall_0, lt_vall_13, lt_vall_15, lt_vall_16, lt_vall_18}},
    {"vred", {lt_vred_0, lt_vred_13, lt_vred_15, lt_vred_16, lt_vred_18}},
    {"vredmul", {lt_vredmul_0, lt_vredmul_13, lt_vredmul_15, lt_vredmul_16, lt_vredmul_18}},
    {"vcanon", {lt_vcanon_0, lt_vcanon_13, lt_vcanon_15, lt_vcanon_16, lt_vcanon_18}},
    {"frame", {lt_frame_0, lt_frame_13, lt_frame_15, lt_frame_16, lt_frame_18}},
};
int main(void) {
    static const uint64_t sp[] = {0, 1, ~0ull, 0x8000000000000000ull, 0x7ff0000000000000ull, 0xfff0000000000000ull, 0x7ff8000000000000ull, 0x7ff0000000000001ull, 0x3ff0000000000000ull, 0xc059000000000000ull, 0x7f8000007fc00000ull, 0x7fc000017f800001ull, 0x3f80000040490fdbull, 0x7fffffffffffffffull, 0x43e0000000000000ull, 0x00007c0000007e01ull};
    uint64_t p[32], q[32], x = 0x9e3779b97f4a7c15ull;
    int bad = 0; long checks = 0;
    for (int t = 0; t < 1024; t++) {
        uint64_t a[2], b[2];
        for (int i = 0; i < 32; i++) { x ^= x << 13; x ^= x >> 7; x ^= x << 17; p[i] = x; }
        for (int i = 0; i < 2; i++) { a[i] = t < 256 ? sp[(t + i * 5) & 15] : p[i]; b[i] = t < 256 ? sp[(t >> 4) ^ i * 3] : p[i + 2]; }
        for (unsigned o = 0; o < sizeof ops / sizeof *ops; o++) {
            int64_t want = 0;
            for (unsigned k = 0; k < NK; k++) {
                memset(q, 0xa5, sizeof q);
                int64_t got = ops[o].f[k](a, b, p, q);
                if (k == 0) want = got;
                checks++;
                int ok = got == want && !memcmp(p, q, 8 * ks[k]);
                for (int i = ks[k]; i < 32; i++) ok &= q[i] == 0xa5a5a5a5a5a5a5a5ull;
                if (!ok && bad++ < 10) printf("FAIL %s with %d live values, input %d: %llx, want %llx\n", ops[o].name, ks[k], t, (unsigned long long)got, (unsigned long long)want);
            }
        }
    }
    printf("live_temps: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
