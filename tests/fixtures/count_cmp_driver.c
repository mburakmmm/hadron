/* Oracle for tests/fixtures/count_cmp.hir: C computes the same sums and counts. Exit 0 = pass. */
#include <math.h>
#include <stdint.h>
#include <stdio.h>

static long checks, fails;
static void eq(const char *f, int64_t got, int64_t want) { checks++; if (got != want && fails++ < 20) printf("%s: %lld, expected %lld\n", f, (long long)got, (long long)want); }
static const int64_t V[] = {0, 1, 2, 7, 31, 32, 127, 128, 255, 256, 4095, 65535, 65536, 2147483647LL, 2147483648LL, 4294967295LL, 4294967296LL, INT64_MAX, INT64_MIN, -1, -2, -128, -32768, -2147483648LL};
#define NV (int)(sizeof V / sizeof *V)
static double D[8];

int64_t c_reg_eq_i8(int8_t, int8_t, int64_t);
int64_t c_imm_eq_i8(int8_t, int8_t, int64_t);
int32_t c_w32_eq_i8(int8_t, int8_t, int32_t);
int64_t c_two_eq_i8(int8_t, int8_t, int64_t);
int64_t c_const_eq_i8(int8_t, int8_t, int64_t);
int64_t c_reg_ne_i8(int8_t, int8_t, int64_t);
int64_t c_imm_ne_i8(int8_t, int8_t, int64_t);
int32_t c_w32_ne_i8(int8_t, int8_t, int32_t);
int64_t c_two_ne_i8(int8_t, int8_t, int64_t);
int64_t c_const_ne_i8(int8_t, int8_t, int64_t);
int64_t c_reg_slt_i8(int8_t, int8_t, int64_t);
int64_t c_imm_slt_i8(int8_t, int8_t, int64_t);
int32_t c_w32_slt_i8(int8_t, int8_t, int32_t);
int64_t c_two_slt_i8(int8_t, int8_t, int64_t);
int64_t c_const_slt_i8(int8_t, int8_t, int64_t);
int64_t c_reg_ult_i8(int8_t, int8_t, int64_t);
int64_t c_imm_ult_i8(int8_t, int8_t, int64_t);
int32_t c_w32_ult_i8(int8_t, int8_t, int32_t);
int64_t c_const_ult_i8(int8_t, int8_t, int64_t);
int64_t c_reg_sle_i8(int8_t, int8_t, int64_t);
int64_t c_imm_sle_i8(int8_t, int8_t, int64_t);
int32_t c_w32_sle_i8(int8_t, int8_t, int32_t);
int64_t c_const_sle_i8(int8_t, int8_t, int64_t);
int64_t c_reg_ule_i8(int8_t, int8_t, int64_t);
int64_t c_imm_ule_i8(int8_t, int8_t, int64_t);
int32_t c_w32_ule_i8(int8_t, int8_t, int32_t);
int64_t c_two_ule_i8(int8_t, int8_t, int64_t);
int64_t c_const_ule_i8(int8_t, int8_t, int64_t);
int64_t c_reg_sgt_i8(int8_t, int8_t, int64_t);
int64_t c_imm_sgt_i8(int8_t, int8_t, int64_t);
int32_t c_w32_sgt_i8(int8_t, int8_t, int32_t);
int64_t c_const_sgt_i8(int8_t, int8_t, int64_t);
int64_t c_reg_ugt_i8(int8_t, int8_t, int64_t);
int64_t c_imm_ugt_i8(int8_t, int8_t, int64_t);
int32_t c_w32_ugt_i8(int8_t, int8_t, int32_t);
int64_t c_const_ugt_i8(int8_t, int8_t, int64_t);
int64_t c_reg_sge_i8(int8_t, int8_t, int64_t);
int64_t c_imm_sge_i8(int8_t, int8_t, int64_t);
int32_t c_w32_sge_i8(int8_t, int8_t, int32_t);
int64_t c_const_sge_i8(int8_t, int8_t, int64_t);
int64_t c_reg_uge_i8(int8_t, int8_t, int64_t);
int64_t c_imm_uge_i8(int8_t, int8_t, int64_t);
int32_t c_w32_uge_i8(int8_t, int8_t, int32_t);
int64_t c_const_uge_i8(int8_t, int8_t, int64_t);
int64_t c_reg_eq_i16(int16_t, int16_t, int64_t);
int64_t c_imm_eq_i16(int16_t, int16_t, int64_t);
int32_t c_w32_eq_i16(int16_t, int16_t, int32_t);
int64_t c_two_eq_i16(int16_t, int16_t, int64_t);
int64_t c_const_eq_i16(int16_t, int16_t, int64_t);
int64_t c_reg_ne_i16(int16_t, int16_t, int64_t);
int64_t c_imm_ne_i16(int16_t, int16_t, int64_t);
int32_t c_w32_ne_i16(int16_t, int16_t, int32_t);
int64_t c_two_ne_i16(int16_t, int16_t, int64_t);
int64_t c_const_ne_i16(int16_t, int16_t, int64_t);
int64_t c_reg_slt_i16(int16_t, int16_t, int64_t);
int64_t c_imm_slt_i16(int16_t, int16_t, int64_t);
int32_t c_w32_slt_i16(int16_t, int16_t, int32_t);
int64_t c_two_slt_i16(int16_t, int16_t, int64_t);
int64_t c_const_slt_i16(int16_t, int16_t, int64_t);
int64_t c_reg_ult_i16(int16_t, int16_t, int64_t);
int64_t c_imm_ult_i16(int16_t, int16_t, int64_t);
int32_t c_w32_ult_i16(int16_t, int16_t, int32_t);
int64_t c_const_ult_i16(int16_t, int16_t, int64_t);
int64_t c_reg_sle_i16(int16_t, int16_t, int64_t);
int64_t c_imm_sle_i16(int16_t, int16_t, int64_t);
int32_t c_w32_sle_i16(int16_t, int16_t, int32_t);
int64_t c_const_sle_i16(int16_t, int16_t, int64_t);
int64_t c_reg_ule_i16(int16_t, int16_t, int64_t);
int64_t c_imm_ule_i16(int16_t, int16_t, int64_t);
int32_t c_w32_ule_i16(int16_t, int16_t, int32_t);
int64_t c_two_ule_i16(int16_t, int16_t, int64_t);
int64_t c_const_ule_i16(int16_t, int16_t, int64_t);
int64_t c_reg_sgt_i16(int16_t, int16_t, int64_t);
int64_t c_imm_sgt_i16(int16_t, int16_t, int64_t);
int32_t c_w32_sgt_i16(int16_t, int16_t, int32_t);
int64_t c_const_sgt_i16(int16_t, int16_t, int64_t);
int64_t c_reg_ugt_i16(int16_t, int16_t, int64_t);
int64_t c_imm_ugt_i16(int16_t, int16_t, int64_t);
int32_t c_w32_ugt_i16(int16_t, int16_t, int32_t);
int64_t c_const_ugt_i16(int16_t, int16_t, int64_t);
int64_t c_reg_sge_i16(int16_t, int16_t, int64_t);
int64_t c_imm_sge_i16(int16_t, int16_t, int64_t);
int32_t c_w32_sge_i16(int16_t, int16_t, int32_t);
int64_t c_const_sge_i16(int16_t, int16_t, int64_t);
int64_t c_reg_uge_i16(int16_t, int16_t, int64_t);
int64_t c_imm_uge_i16(int16_t, int16_t, int64_t);
int32_t c_w32_uge_i16(int16_t, int16_t, int32_t);
int64_t c_const_uge_i16(int16_t, int16_t, int64_t);
int64_t c_reg_eq_i32(int32_t, int32_t, int64_t);
int64_t c_imm_eq_i32(int32_t, int32_t, int64_t);
int32_t c_w32_eq_i32(int32_t, int32_t, int32_t);
int64_t c_two_eq_i32(int32_t, int32_t, int64_t);
int64_t c_const_eq_i32(int32_t, int32_t, int64_t);
int64_t c_reg_ne_i32(int32_t, int32_t, int64_t);
int64_t c_imm_ne_i32(int32_t, int32_t, int64_t);
int32_t c_w32_ne_i32(int32_t, int32_t, int32_t);
int64_t c_two_ne_i32(int32_t, int32_t, int64_t);
int64_t c_const_ne_i32(int32_t, int32_t, int64_t);
int64_t c_reg_slt_i32(int32_t, int32_t, int64_t);
int64_t c_imm_slt_i32(int32_t, int32_t, int64_t);
int32_t c_w32_slt_i32(int32_t, int32_t, int32_t);
int64_t c_two_slt_i32(int32_t, int32_t, int64_t);
int64_t c_const_slt_i32(int32_t, int32_t, int64_t);
int64_t c_reg_ult_i32(int32_t, int32_t, int64_t);
int64_t c_imm_ult_i32(int32_t, int32_t, int64_t);
int32_t c_w32_ult_i32(int32_t, int32_t, int32_t);
int64_t c_const_ult_i32(int32_t, int32_t, int64_t);
int64_t c_reg_sle_i32(int32_t, int32_t, int64_t);
int64_t c_imm_sle_i32(int32_t, int32_t, int64_t);
int32_t c_w32_sle_i32(int32_t, int32_t, int32_t);
int64_t c_const_sle_i32(int32_t, int32_t, int64_t);
int64_t c_reg_ule_i32(int32_t, int32_t, int64_t);
int64_t c_imm_ule_i32(int32_t, int32_t, int64_t);
int32_t c_w32_ule_i32(int32_t, int32_t, int32_t);
int64_t c_two_ule_i32(int32_t, int32_t, int64_t);
int64_t c_const_ule_i32(int32_t, int32_t, int64_t);
int64_t c_reg_sgt_i32(int32_t, int32_t, int64_t);
int64_t c_imm_sgt_i32(int32_t, int32_t, int64_t);
int32_t c_w32_sgt_i32(int32_t, int32_t, int32_t);
int64_t c_const_sgt_i32(int32_t, int32_t, int64_t);
int64_t c_reg_ugt_i32(int32_t, int32_t, int64_t);
int64_t c_imm_ugt_i32(int32_t, int32_t, int64_t);
int32_t c_w32_ugt_i32(int32_t, int32_t, int32_t);
int64_t c_const_ugt_i32(int32_t, int32_t, int64_t);
int64_t c_reg_sge_i32(int32_t, int32_t, int64_t);
int64_t c_imm_sge_i32(int32_t, int32_t, int64_t);
int32_t c_w32_sge_i32(int32_t, int32_t, int32_t);
int64_t c_const_sge_i32(int32_t, int32_t, int64_t);
int64_t c_reg_uge_i32(int32_t, int32_t, int64_t);
int64_t c_imm_uge_i32(int32_t, int32_t, int64_t);
int32_t c_w32_uge_i32(int32_t, int32_t, int32_t);
int64_t c_const_uge_i32(int32_t, int32_t, int64_t);
int64_t c_reg_eq_i64(int64_t, int64_t, int64_t);
int64_t c_imm_eq_i64(int64_t, int64_t, int64_t);
int32_t c_w32_eq_i64(int64_t, int64_t, int32_t);
int64_t c_two_eq_i64(int64_t, int64_t, int64_t);
int64_t c_const_eq_i64(int64_t, int64_t, int64_t);
int64_t c_reg_ne_i64(int64_t, int64_t, int64_t);
int64_t c_imm_ne_i64(int64_t, int64_t, int64_t);
int32_t c_w32_ne_i64(int64_t, int64_t, int32_t);
int64_t c_two_ne_i64(int64_t, int64_t, int64_t);
int64_t c_const_ne_i64(int64_t, int64_t, int64_t);
int64_t c_reg_slt_i64(int64_t, int64_t, int64_t);
int64_t c_imm_slt_i64(int64_t, int64_t, int64_t);
int32_t c_w32_slt_i64(int64_t, int64_t, int32_t);
int64_t c_two_slt_i64(int64_t, int64_t, int64_t);
int64_t c_const_slt_i64(int64_t, int64_t, int64_t);
int64_t c_reg_ult_i64(int64_t, int64_t, int64_t);
int64_t c_imm_ult_i64(int64_t, int64_t, int64_t);
int32_t c_w32_ult_i64(int64_t, int64_t, int32_t);
int64_t c_const_ult_i64(int64_t, int64_t, int64_t);
int64_t c_reg_sle_i64(int64_t, int64_t, int64_t);
int64_t c_imm_sle_i64(int64_t, int64_t, int64_t);
int32_t c_w32_sle_i64(int64_t, int64_t, int32_t);
int64_t c_const_sle_i64(int64_t, int64_t, int64_t);
int64_t c_reg_ule_i64(int64_t, int64_t, int64_t);
int64_t c_imm_ule_i64(int64_t, int64_t, int64_t);
int32_t c_w32_ule_i64(int64_t, int64_t, int32_t);
int64_t c_two_ule_i64(int64_t, int64_t, int64_t);
int64_t c_const_ule_i64(int64_t, int64_t, int64_t);
int64_t c_reg_sgt_i64(int64_t, int64_t, int64_t);
int64_t c_imm_sgt_i64(int64_t, int64_t, int64_t);
int32_t c_w32_sgt_i64(int64_t, int64_t, int32_t);
int64_t c_const_sgt_i64(int64_t, int64_t, int64_t);
int64_t c_reg_ugt_i64(int64_t, int64_t, int64_t);
int64_t c_imm_ugt_i64(int64_t, int64_t, int64_t);
int32_t c_w32_ugt_i64(int64_t, int64_t, int32_t);
int64_t c_const_ugt_i64(int64_t, int64_t, int64_t);
int64_t c_reg_sge_i64(int64_t, int64_t, int64_t);
int64_t c_imm_sge_i64(int64_t, int64_t, int64_t);
int32_t c_w32_sge_i64(int64_t, int64_t, int32_t);
int64_t c_const_sge_i64(int64_t, int64_t, int64_t);
int64_t c_reg_uge_i64(int64_t, int64_t, int64_t);
int64_t c_imm_uge_i64(int64_t, int64_t, int64_t);
int32_t c_w32_uge_i64(int64_t, int64_t, int32_t);
int64_t c_const_uge_i64(int64_t, int64_t, int64_t);
int64_t c_reg_ord_f32(float, float, int64_t);
int64_t c_imm_ord_f32(float, float, int64_t);
int64_t c_reg_uno_f32(float, float, int64_t);
int64_t c_imm_uno_f32(float, float, int64_t);
int64_t c_reg_oeq_f32(float, float, int64_t);
int64_t c_imm_oeq_f32(float, float, int64_t);
int64_t c_reg_ueq_f32(float, float, int64_t);
int64_t c_imm_ueq_f32(float, float, int64_t);
int64_t c_reg_one_f32(float, float, int64_t);
int64_t c_imm_one_f32(float, float, int64_t);
int64_t c_reg_une_f32(float, float, int64_t);
int64_t c_imm_une_f32(float, float, int64_t);
int64_t c_reg_olt_f32(float, float, int64_t);
int64_t c_imm_olt_f32(float, float, int64_t);
int64_t c_reg_ult_f32(float, float, int64_t);
int64_t c_imm_ult_f32(float, float, int64_t);
int64_t c_reg_ole_f32(float, float, int64_t);
int64_t c_imm_ole_f32(float, float, int64_t);
int64_t c_reg_ule_f32(float, float, int64_t);
int64_t c_imm_ule_f32(float, float, int64_t);
int64_t c_reg_ogt_f32(float, float, int64_t);
int64_t c_imm_ogt_f32(float, float, int64_t);
int64_t c_reg_ugt_f32(float, float, int64_t);
int64_t c_imm_ugt_f32(float, float, int64_t);
int64_t c_reg_oge_f32(float, float, int64_t);
int64_t c_imm_oge_f32(float, float, int64_t);
int64_t c_reg_uge_f32(float, float, int64_t);
int64_t c_imm_uge_f32(float, float, int64_t);
int64_t c_reg_ord_f64(double, double, int64_t);
int64_t c_imm_ord_f64(double, double, int64_t);
int64_t c_reg_uno_f64(double, double, int64_t);
int64_t c_imm_uno_f64(double, double, int64_t);
int64_t c_reg_oeq_f64(double, double, int64_t);
int64_t c_imm_oeq_f64(double, double, int64_t);
int64_t c_reg_ueq_f64(double, double, int64_t);
int64_t c_imm_ueq_f64(double, double, int64_t);
int64_t c_reg_one_f64(double, double, int64_t);
int64_t c_imm_one_f64(double, double, int64_t);
int64_t c_reg_une_f64(double, double, int64_t);
int64_t c_imm_une_f64(double, double, int64_t);
int64_t c_reg_olt_f64(double, double, int64_t);
int64_t c_imm_olt_f64(double, double, int64_t);
int64_t c_reg_ult_f64(double, double, int64_t);
int64_t c_imm_ult_f64(double, double, int64_t);
int64_t c_reg_ole_f64(double, double, int64_t);
int64_t c_imm_ole_f64(double, double, int64_t);
int64_t c_reg_ule_f64(double, double, int64_t);
int64_t c_imm_ule_f64(double, double, int64_t);
int64_t c_reg_ogt_f64(double, double, int64_t);
int64_t c_imm_ogt_f64(double, double, int64_t);
int64_t c_reg_ugt_f64(double, double, int64_t);
int64_t c_imm_ugt_f64(double, double, int64_t);
int64_t c_reg_oge_f64(double, double, int64_t);
int64_t c_imm_oge_f64(double, double, int64_t);
int64_t c_reg_uge_f64(double, double, int64_t);
int64_t c_imm_uge_f64(double, double, int64_t);
int64_t range_b(const uint8_t *, intptr_t);
int64_t range_w(const int32_t *, intptr_t);
int64_t range_h(const uint16_t *, intptr_t);
int64_t range_q(const int64_t *, intptr_t);

#define I(T, X, f, want) for (int i = 0; i < NV; i++) for (int j = 0; j < NV; j++) for (int m = 0; m < NV; m += 5) { T a = (T)V[i], b = (T)V[j]; X x = (X)V[m]; (void)b; (void)x; eq(#f, f(a, b, x), want); }
#define F(T, f, want) for (int i = 0; i < 8; i++) for (int j = 0; j < 8; j++) for (int m = 0; m < NV; m += 5) { T a = (T)D[i], b = (T)D[j]; int64_t x = V[m]; (void)x; eq(#f, f(a, b, x), want); }

int main(void) {
    uint64_t rs = 1;
    D[0] = 0.0; D[1] = -0.0; D[2] = 1.0; D[3] = -1.0; D[4] = INFINITY; D[5] = -INFINITY; D[6] = NAN; D[7] = 1.5;
    I(int8_t, int64_t, c_reg_eq_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a == (uint8_t)b)))
    I(int8_t, int64_t, c_imm_eq_i8, ((uint8_t)a == (uint8_t)b) + 1)
    I(int8_t, int32_t, c_w32_eq_i8, (int32_t)((uint32_t)x + (uint32_t)((uint8_t)a == (uint8_t)b)))
    I(int8_t, int64_t, c_two_eq_i8, (int64_t)((uint64_t)x + (uint64_t)(((uint8_t)a == (uint8_t)b) && (int8_t)b > 3)))
    I(int8_t, int64_t, c_const_eq_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a == (uint8_t)10)))
    I(int8_t, int64_t, c_reg_ne_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a != (uint8_t)b)))
    I(int8_t, int64_t, c_imm_ne_i8, ((uint8_t)a != (uint8_t)b) + 7)
    I(int8_t, int32_t, c_w32_ne_i8, (int32_t)((uint32_t)x + (uint32_t)((uint8_t)a != (uint8_t)b)))
    I(int8_t, int64_t, c_two_ne_i8, (int64_t)((uint64_t)x + (uint64_t)(((uint8_t)a != (uint8_t)b) && (int8_t)b > 3)))
    I(int8_t, int64_t, c_const_ne_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a != (uint8_t)10)))
    I(int8_t, int64_t, c_reg_slt_i8, (int64_t)((uint64_t)x + (uint64_t)((int8_t)a < (int8_t)b)))
    I(int8_t, int64_t, c_imm_slt_i8, ((int8_t)a < (int8_t)b) + 4095)
    I(int8_t, int32_t, c_w32_slt_i8, (int32_t)((uint32_t)x + (uint32_t)((int8_t)a < (int8_t)b)))
    I(int8_t, int64_t, c_two_slt_i8, (int64_t)((uint64_t)x + (uint64_t)(((int8_t)a < (int8_t)b) && (int8_t)b > 3)))
    I(int8_t, int64_t, c_const_slt_i8, (int64_t)((uint64_t)x + (uint64_t)((int8_t)a < (int8_t)10)))
    I(int8_t, int64_t, c_reg_ult_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a < (uint8_t)b)))
    I(int8_t, int64_t, c_imm_ult_i8, ((uint8_t)a < (uint8_t)b) + 4095)
    I(int8_t, int32_t, c_w32_ult_i8, (int32_t)((uint32_t)x + (uint32_t)((uint8_t)a < (uint8_t)b)))
    I(int8_t, int64_t, c_const_ult_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a < (uint8_t)10)))
    I(int8_t, int64_t, c_reg_sle_i8, (int64_t)((uint64_t)x + (uint64_t)((int8_t)a <= (int8_t)b)))
    I(int8_t, int64_t, c_imm_sle_i8, ((int8_t)a <= (int8_t)b) + 4095)
    I(int8_t, int32_t, c_w32_sle_i8, (int32_t)((uint32_t)x + (uint32_t)((int8_t)a <= (int8_t)b)))
    I(int8_t, int64_t, c_const_sle_i8, (int64_t)((uint64_t)x + (uint64_t)((int8_t)a <= (int8_t)10)))
    I(int8_t, int64_t, c_reg_ule_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a <= (uint8_t)b)))
    I(int8_t, int64_t, c_imm_ule_i8, ((uint8_t)a <= (uint8_t)b) + 4095)
    I(int8_t, int32_t, c_w32_ule_i8, (int32_t)((uint32_t)x + (uint32_t)((uint8_t)a <= (uint8_t)b)))
    I(int8_t, int64_t, c_two_ule_i8, (int64_t)((uint64_t)x + (uint64_t)(((uint8_t)a <= (uint8_t)b) && (int8_t)b > 3)))
    I(int8_t, int64_t, c_const_ule_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a <= (uint8_t)10)))
    I(int8_t, int64_t, c_reg_sgt_i8, (int64_t)((uint64_t)x + (uint64_t)((int8_t)a > (int8_t)b)))
    I(int8_t, int64_t, c_imm_sgt_i8, ((int8_t)a > (int8_t)b) + 4095)
    I(int8_t, int32_t, c_w32_sgt_i8, (int32_t)((uint32_t)x + (uint32_t)((int8_t)a > (int8_t)b)))
    I(int8_t, int64_t, c_const_sgt_i8, (int64_t)((uint64_t)x + (uint64_t)((int8_t)a > (int8_t)10)))
    I(int8_t, int64_t, c_reg_ugt_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a > (uint8_t)b)))
    I(int8_t, int64_t, c_imm_ugt_i8, ((uint8_t)a > (uint8_t)b) + 4095)
    I(int8_t, int32_t, c_w32_ugt_i8, (int32_t)((uint32_t)x + (uint32_t)((uint8_t)a > (uint8_t)b)))
    I(int8_t, int64_t, c_const_ugt_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a > (uint8_t)10)))
    I(int8_t, int64_t, c_reg_sge_i8, (int64_t)((uint64_t)x + (uint64_t)((int8_t)a >= (int8_t)b)))
    I(int8_t, int64_t, c_imm_sge_i8, ((int8_t)a >= (int8_t)b) + 4095)
    I(int8_t, int32_t, c_w32_sge_i8, (int32_t)((uint32_t)x + (uint32_t)((int8_t)a >= (int8_t)b)))
    I(int8_t, int64_t, c_const_sge_i8, (int64_t)((uint64_t)x + (uint64_t)((int8_t)a >= (int8_t)10)))
    I(int8_t, int64_t, c_reg_uge_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a >= (uint8_t)b)))
    I(int8_t, int64_t, c_imm_uge_i8, ((uint8_t)a >= (uint8_t)b) + 4095)
    I(int8_t, int32_t, c_w32_uge_i8, (int32_t)((uint32_t)x + (uint32_t)((uint8_t)a >= (uint8_t)b)))
    I(int8_t, int64_t, c_const_uge_i8, (int64_t)((uint64_t)x + (uint64_t)((uint8_t)a >= (uint8_t)10)))
    I(int16_t, int64_t, c_reg_eq_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a == (uint16_t)b)))
    I(int16_t, int64_t, c_imm_eq_i16, ((uint16_t)a == (uint16_t)b) + 1)
    I(int16_t, int32_t, c_w32_eq_i16, (int32_t)((uint32_t)x + (uint32_t)((uint16_t)a == (uint16_t)b)))
    I(int16_t, int64_t, c_two_eq_i16, (int64_t)((uint64_t)x + (uint64_t)(((uint16_t)a == (uint16_t)b) && (int16_t)b > 3)))
    I(int16_t, int64_t, c_const_eq_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a == (uint16_t)10)))
    I(int16_t, int64_t, c_reg_ne_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a != (uint16_t)b)))
    I(int16_t, int64_t, c_imm_ne_i16, ((uint16_t)a != (uint16_t)b) + 7)
    I(int16_t, int32_t, c_w32_ne_i16, (int32_t)((uint32_t)x + (uint32_t)((uint16_t)a != (uint16_t)b)))
    I(int16_t, int64_t, c_two_ne_i16, (int64_t)((uint64_t)x + (uint64_t)(((uint16_t)a != (uint16_t)b) && (int16_t)b > 3)))
    I(int16_t, int64_t, c_const_ne_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a != (uint16_t)10)))
    I(int16_t, int64_t, c_reg_slt_i16, (int64_t)((uint64_t)x + (uint64_t)((int16_t)a < (int16_t)b)))
    I(int16_t, int64_t, c_imm_slt_i16, ((int16_t)a < (int16_t)b) + 4095)
    I(int16_t, int32_t, c_w32_slt_i16, (int32_t)((uint32_t)x + (uint32_t)((int16_t)a < (int16_t)b)))
    I(int16_t, int64_t, c_two_slt_i16, (int64_t)((uint64_t)x + (uint64_t)(((int16_t)a < (int16_t)b) && (int16_t)b > 3)))
    I(int16_t, int64_t, c_const_slt_i16, (int64_t)((uint64_t)x + (uint64_t)((int16_t)a < (int16_t)10)))
    I(int16_t, int64_t, c_reg_ult_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a < (uint16_t)b)))
    I(int16_t, int64_t, c_imm_ult_i16, ((uint16_t)a < (uint16_t)b) + 4095)
    I(int16_t, int32_t, c_w32_ult_i16, (int32_t)((uint32_t)x + (uint32_t)((uint16_t)a < (uint16_t)b)))
    I(int16_t, int64_t, c_const_ult_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a < (uint16_t)10)))
    I(int16_t, int64_t, c_reg_sle_i16, (int64_t)((uint64_t)x + (uint64_t)((int16_t)a <= (int16_t)b)))
    I(int16_t, int64_t, c_imm_sle_i16, ((int16_t)a <= (int16_t)b) + 4095)
    I(int16_t, int32_t, c_w32_sle_i16, (int32_t)((uint32_t)x + (uint32_t)((int16_t)a <= (int16_t)b)))
    I(int16_t, int64_t, c_const_sle_i16, (int64_t)((uint64_t)x + (uint64_t)((int16_t)a <= (int16_t)10)))
    I(int16_t, int64_t, c_reg_ule_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a <= (uint16_t)b)))
    I(int16_t, int64_t, c_imm_ule_i16, ((uint16_t)a <= (uint16_t)b) + 4095)
    I(int16_t, int32_t, c_w32_ule_i16, (int32_t)((uint32_t)x + (uint32_t)((uint16_t)a <= (uint16_t)b)))
    I(int16_t, int64_t, c_two_ule_i16, (int64_t)((uint64_t)x + (uint64_t)(((uint16_t)a <= (uint16_t)b) && (int16_t)b > 3)))
    I(int16_t, int64_t, c_const_ule_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a <= (uint16_t)10)))
    I(int16_t, int64_t, c_reg_sgt_i16, (int64_t)((uint64_t)x + (uint64_t)((int16_t)a > (int16_t)b)))
    I(int16_t, int64_t, c_imm_sgt_i16, ((int16_t)a > (int16_t)b) + 4095)
    I(int16_t, int32_t, c_w32_sgt_i16, (int32_t)((uint32_t)x + (uint32_t)((int16_t)a > (int16_t)b)))
    I(int16_t, int64_t, c_const_sgt_i16, (int64_t)((uint64_t)x + (uint64_t)((int16_t)a > (int16_t)10)))
    I(int16_t, int64_t, c_reg_ugt_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a > (uint16_t)b)))
    I(int16_t, int64_t, c_imm_ugt_i16, ((uint16_t)a > (uint16_t)b) + 4095)
    I(int16_t, int32_t, c_w32_ugt_i16, (int32_t)((uint32_t)x + (uint32_t)((uint16_t)a > (uint16_t)b)))
    I(int16_t, int64_t, c_const_ugt_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a > (uint16_t)10)))
    I(int16_t, int64_t, c_reg_sge_i16, (int64_t)((uint64_t)x + (uint64_t)((int16_t)a >= (int16_t)b)))
    I(int16_t, int64_t, c_imm_sge_i16, ((int16_t)a >= (int16_t)b) + 4095)
    I(int16_t, int32_t, c_w32_sge_i16, (int32_t)((uint32_t)x + (uint32_t)((int16_t)a >= (int16_t)b)))
    I(int16_t, int64_t, c_const_sge_i16, (int64_t)((uint64_t)x + (uint64_t)((int16_t)a >= (int16_t)10)))
    I(int16_t, int64_t, c_reg_uge_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a >= (uint16_t)b)))
    I(int16_t, int64_t, c_imm_uge_i16, ((uint16_t)a >= (uint16_t)b) + 4095)
    I(int16_t, int32_t, c_w32_uge_i16, (int32_t)((uint32_t)x + (uint32_t)((uint16_t)a >= (uint16_t)b)))
    I(int16_t, int64_t, c_const_uge_i16, (int64_t)((uint64_t)x + (uint64_t)((uint16_t)a >= (uint16_t)10)))
    I(int32_t, int64_t, c_reg_eq_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a == (uint32_t)b)))
    I(int32_t, int64_t, c_imm_eq_i32, ((uint32_t)a == (uint32_t)b) + 1)
    I(int32_t, int32_t, c_w32_eq_i32, (int32_t)((uint32_t)x + (uint32_t)((uint32_t)a == (uint32_t)b)))
    I(int32_t, int64_t, c_two_eq_i32, (int64_t)((uint64_t)x + (uint64_t)(((uint32_t)a == (uint32_t)b) && (int32_t)b > 3)))
    I(int32_t, int64_t, c_const_eq_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a == (uint32_t)10)))
    I(int32_t, int64_t, c_reg_ne_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a != (uint32_t)b)))
    I(int32_t, int64_t, c_imm_ne_i32, ((uint32_t)a != (uint32_t)b) + 7)
    I(int32_t, int32_t, c_w32_ne_i32, (int32_t)((uint32_t)x + (uint32_t)((uint32_t)a != (uint32_t)b)))
    I(int32_t, int64_t, c_two_ne_i32, (int64_t)((uint64_t)x + (uint64_t)(((uint32_t)a != (uint32_t)b) && (int32_t)b > 3)))
    I(int32_t, int64_t, c_const_ne_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a != (uint32_t)10)))
    I(int32_t, int64_t, c_reg_slt_i32, (int64_t)((uint64_t)x + (uint64_t)((int32_t)a < (int32_t)b)))
    I(int32_t, int64_t, c_imm_slt_i32, ((int32_t)a < (int32_t)b) + 4095)
    I(int32_t, int32_t, c_w32_slt_i32, (int32_t)((uint32_t)x + (uint32_t)((int32_t)a < (int32_t)b)))
    I(int32_t, int64_t, c_two_slt_i32, (int64_t)((uint64_t)x + (uint64_t)(((int32_t)a < (int32_t)b) && (int32_t)b > 3)))
    I(int32_t, int64_t, c_const_slt_i32, (int64_t)((uint64_t)x + (uint64_t)((int32_t)a < (int32_t)10)))
    I(int32_t, int64_t, c_reg_ult_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a < (uint32_t)b)))
    I(int32_t, int64_t, c_imm_ult_i32, ((uint32_t)a < (uint32_t)b) + 4095)
    I(int32_t, int32_t, c_w32_ult_i32, (int32_t)((uint32_t)x + (uint32_t)((uint32_t)a < (uint32_t)b)))
    I(int32_t, int64_t, c_const_ult_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a < (uint32_t)10)))
    I(int32_t, int64_t, c_reg_sle_i32, (int64_t)((uint64_t)x + (uint64_t)((int32_t)a <= (int32_t)b)))
    I(int32_t, int64_t, c_imm_sle_i32, ((int32_t)a <= (int32_t)b) + 4095)
    I(int32_t, int32_t, c_w32_sle_i32, (int32_t)((uint32_t)x + (uint32_t)((int32_t)a <= (int32_t)b)))
    I(int32_t, int64_t, c_const_sle_i32, (int64_t)((uint64_t)x + (uint64_t)((int32_t)a <= (int32_t)10)))
    I(int32_t, int64_t, c_reg_ule_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a <= (uint32_t)b)))
    I(int32_t, int64_t, c_imm_ule_i32, ((uint32_t)a <= (uint32_t)b) + 4095)
    I(int32_t, int32_t, c_w32_ule_i32, (int32_t)((uint32_t)x + (uint32_t)((uint32_t)a <= (uint32_t)b)))
    I(int32_t, int64_t, c_two_ule_i32, (int64_t)((uint64_t)x + (uint64_t)(((uint32_t)a <= (uint32_t)b) && (int32_t)b > 3)))
    I(int32_t, int64_t, c_const_ule_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a <= (uint32_t)10)))
    I(int32_t, int64_t, c_reg_sgt_i32, (int64_t)((uint64_t)x + (uint64_t)((int32_t)a > (int32_t)b)))
    I(int32_t, int64_t, c_imm_sgt_i32, ((int32_t)a > (int32_t)b) + 4095)
    I(int32_t, int32_t, c_w32_sgt_i32, (int32_t)((uint32_t)x + (uint32_t)((int32_t)a > (int32_t)b)))
    I(int32_t, int64_t, c_const_sgt_i32, (int64_t)((uint64_t)x + (uint64_t)((int32_t)a > (int32_t)10)))
    I(int32_t, int64_t, c_reg_ugt_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a > (uint32_t)b)))
    I(int32_t, int64_t, c_imm_ugt_i32, ((uint32_t)a > (uint32_t)b) + 4095)
    I(int32_t, int32_t, c_w32_ugt_i32, (int32_t)((uint32_t)x + (uint32_t)((uint32_t)a > (uint32_t)b)))
    I(int32_t, int64_t, c_const_ugt_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a > (uint32_t)10)))
    I(int32_t, int64_t, c_reg_sge_i32, (int64_t)((uint64_t)x + (uint64_t)((int32_t)a >= (int32_t)b)))
    I(int32_t, int64_t, c_imm_sge_i32, ((int32_t)a >= (int32_t)b) + 4095)
    I(int32_t, int32_t, c_w32_sge_i32, (int32_t)((uint32_t)x + (uint32_t)((int32_t)a >= (int32_t)b)))
    I(int32_t, int64_t, c_const_sge_i32, (int64_t)((uint64_t)x + (uint64_t)((int32_t)a >= (int32_t)10)))
    I(int32_t, int64_t, c_reg_uge_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a >= (uint32_t)b)))
    I(int32_t, int64_t, c_imm_uge_i32, ((uint32_t)a >= (uint32_t)b) + 4095)
    I(int32_t, int32_t, c_w32_uge_i32, (int32_t)((uint32_t)x + (uint32_t)((uint32_t)a >= (uint32_t)b)))
    I(int32_t, int64_t, c_const_uge_i32, (int64_t)((uint64_t)x + (uint64_t)((uint32_t)a >= (uint32_t)10)))
    I(int64_t, int64_t, c_reg_eq_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a == (uint64_t)b)))
    I(int64_t, int64_t, c_imm_eq_i64, ((uint64_t)a == (uint64_t)b) + 1)
    I(int64_t, int32_t, c_w32_eq_i64, (int32_t)((uint32_t)x + (uint32_t)((uint64_t)a == (uint64_t)b)))
    I(int64_t, int64_t, c_two_eq_i64, (int64_t)((uint64_t)x + (uint64_t)(((uint64_t)a == (uint64_t)b) && (int64_t)b > 3)))
    I(int64_t, int64_t, c_const_eq_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a == (uint64_t)10)))
    I(int64_t, int64_t, c_reg_ne_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a != (uint64_t)b)))
    I(int64_t, int64_t, c_imm_ne_i64, ((uint64_t)a != (uint64_t)b) + 7)
    I(int64_t, int32_t, c_w32_ne_i64, (int32_t)((uint32_t)x + (uint32_t)((uint64_t)a != (uint64_t)b)))
    I(int64_t, int64_t, c_two_ne_i64, (int64_t)((uint64_t)x + (uint64_t)(((uint64_t)a != (uint64_t)b) && (int64_t)b > 3)))
    I(int64_t, int64_t, c_const_ne_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a != (uint64_t)10)))
    I(int64_t, int64_t, c_reg_slt_i64, (int64_t)((uint64_t)x + (uint64_t)((int64_t)a < (int64_t)b)))
    I(int64_t, int64_t, c_imm_slt_i64, ((int64_t)a < (int64_t)b) + 4095)
    I(int64_t, int32_t, c_w32_slt_i64, (int32_t)((uint32_t)x + (uint32_t)((int64_t)a < (int64_t)b)))
    I(int64_t, int64_t, c_two_slt_i64, (int64_t)((uint64_t)x + (uint64_t)(((int64_t)a < (int64_t)b) && (int64_t)b > 3)))
    I(int64_t, int64_t, c_const_slt_i64, (int64_t)((uint64_t)x + (uint64_t)((int64_t)a < (int64_t)10)))
    I(int64_t, int64_t, c_reg_ult_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a < (uint64_t)b)))
    I(int64_t, int64_t, c_imm_ult_i64, ((uint64_t)a < (uint64_t)b) + 4095)
    I(int64_t, int32_t, c_w32_ult_i64, (int32_t)((uint32_t)x + (uint32_t)((uint64_t)a < (uint64_t)b)))
    I(int64_t, int64_t, c_const_ult_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a < (uint64_t)10)))
    I(int64_t, int64_t, c_reg_sle_i64, (int64_t)((uint64_t)x + (uint64_t)((int64_t)a <= (int64_t)b)))
    I(int64_t, int64_t, c_imm_sle_i64, ((int64_t)a <= (int64_t)b) + 4095)
    I(int64_t, int32_t, c_w32_sle_i64, (int32_t)((uint32_t)x + (uint32_t)((int64_t)a <= (int64_t)b)))
    I(int64_t, int64_t, c_const_sle_i64, (int64_t)((uint64_t)x + (uint64_t)((int64_t)a <= (int64_t)10)))
    I(int64_t, int64_t, c_reg_ule_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a <= (uint64_t)b)))
    I(int64_t, int64_t, c_imm_ule_i64, ((uint64_t)a <= (uint64_t)b) + 4095)
    I(int64_t, int32_t, c_w32_ule_i64, (int32_t)((uint32_t)x + (uint32_t)((uint64_t)a <= (uint64_t)b)))
    I(int64_t, int64_t, c_two_ule_i64, (int64_t)((uint64_t)x + (uint64_t)(((uint64_t)a <= (uint64_t)b) && (int64_t)b > 3)))
    I(int64_t, int64_t, c_const_ule_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a <= (uint64_t)10)))
    I(int64_t, int64_t, c_reg_sgt_i64, (int64_t)((uint64_t)x + (uint64_t)((int64_t)a > (int64_t)b)))
    I(int64_t, int64_t, c_imm_sgt_i64, ((int64_t)a > (int64_t)b) + 4095)
    I(int64_t, int32_t, c_w32_sgt_i64, (int32_t)((uint32_t)x + (uint32_t)((int64_t)a > (int64_t)b)))
    I(int64_t, int64_t, c_const_sgt_i64, (int64_t)((uint64_t)x + (uint64_t)((int64_t)a > (int64_t)10)))
    I(int64_t, int64_t, c_reg_ugt_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a > (uint64_t)b)))
    I(int64_t, int64_t, c_imm_ugt_i64, ((uint64_t)a > (uint64_t)b) + 4095)
    I(int64_t, int32_t, c_w32_ugt_i64, (int32_t)((uint32_t)x + (uint32_t)((uint64_t)a > (uint64_t)b)))
    I(int64_t, int64_t, c_const_ugt_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a > (uint64_t)10)))
    I(int64_t, int64_t, c_reg_sge_i64, (int64_t)((uint64_t)x + (uint64_t)((int64_t)a >= (int64_t)b)))
    I(int64_t, int64_t, c_imm_sge_i64, ((int64_t)a >= (int64_t)b) + 4095)
    I(int64_t, int32_t, c_w32_sge_i64, (int32_t)((uint32_t)x + (uint32_t)((int64_t)a >= (int64_t)b)))
    I(int64_t, int64_t, c_const_sge_i64, (int64_t)((uint64_t)x + (uint64_t)((int64_t)a >= (int64_t)10)))
    I(int64_t, int64_t, c_reg_uge_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a >= (uint64_t)b)))
    I(int64_t, int64_t, c_imm_uge_i64, ((uint64_t)a >= (uint64_t)b) + 4095)
    I(int64_t, int32_t, c_w32_uge_i64, (int32_t)((uint32_t)x + (uint32_t)((uint64_t)a >= (uint64_t)b)))
    I(int64_t, int64_t, c_const_uge_i64, (int64_t)((uint64_t)x + (uint64_t)((uint64_t)a >= (uint64_t)10)))
    F(float, c_reg_ord_f32, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b))))
    F(float, c_imm_ord_f32, (!(a != a || b != b)) + 1)
    F(float, c_reg_uno_f32, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b))))
    F(float, c_imm_uno_f32, ((a != a || b != b)) + 1)
    F(float, c_reg_oeq_f32, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a == b)))
    F(float, c_imm_oeq_f32, (!(a != a || b != b) && a == b) + 1)
    F(float, c_reg_ueq_f32, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a == b)))
    F(float, c_imm_ueq_f32, ((a != a || b != b) || a == b) + 1)
    F(float, c_reg_one_f32, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a != b)))
    F(float, c_imm_one_f32, (!(a != a || b != b) && a != b) + 1)
    F(float, c_reg_une_f32, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a != b)))
    F(float, c_imm_une_f32, ((a != a || b != b) || a != b) + 1)
    F(float, c_reg_olt_f32, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a < b)))
    F(float, c_imm_olt_f32, (!(a != a || b != b) && a < b) + 1)
    F(float, c_reg_ult_f32, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a < b)))
    F(float, c_imm_ult_f32, ((a != a || b != b) || a < b) + 1)
    F(float, c_reg_ole_f32, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a <= b)))
    F(float, c_imm_ole_f32, (!(a != a || b != b) && a <= b) + 1)
    F(float, c_reg_ule_f32, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a <= b)))
    F(float, c_imm_ule_f32, ((a != a || b != b) || a <= b) + 1)
    F(float, c_reg_ogt_f32, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a > b)))
    F(float, c_imm_ogt_f32, (!(a != a || b != b) && a > b) + 1)
    F(float, c_reg_ugt_f32, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a > b)))
    F(float, c_imm_ugt_f32, ((a != a || b != b) || a > b) + 1)
    F(float, c_reg_oge_f32, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a >= b)))
    F(float, c_imm_oge_f32, (!(a != a || b != b) && a >= b) + 1)
    F(float, c_reg_uge_f32, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a >= b)))
    F(float, c_imm_uge_f32, ((a != a || b != b) || a >= b) + 1)
    F(double, c_reg_ord_f64, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b))))
    F(double, c_imm_ord_f64, (!(a != a || b != b)) + 1)
    F(double, c_reg_uno_f64, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b))))
    F(double, c_imm_uno_f64, ((a != a || b != b)) + 1)
    F(double, c_reg_oeq_f64, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a == b)))
    F(double, c_imm_oeq_f64, (!(a != a || b != b) && a == b) + 1)
    F(double, c_reg_ueq_f64, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a == b)))
    F(double, c_imm_ueq_f64, ((a != a || b != b) || a == b) + 1)
    F(double, c_reg_one_f64, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a != b)))
    F(double, c_imm_one_f64, (!(a != a || b != b) && a != b) + 1)
    F(double, c_reg_une_f64, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a != b)))
    F(double, c_imm_une_f64, ((a != a || b != b) || a != b) + 1)
    F(double, c_reg_olt_f64, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a < b)))
    F(double, c_imm_olt_f64, (!(a != a || b != b) && a < b) + 1)
    F(double, c_reg_ult_f64, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a < b)))
    F(double, c_imm_ult_f64, ((a != a || b != b) || a < b) + 1)
    F(double, c_reg_ole_f64, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a <= b)))
    F(double, c_imm_ole_f64, (!(a != a || b != b) && a <= b) + 1)
    F(double, c_reg_ule_f64, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a <= b)))
    F(double, c_imm_ule_f64, ((a != a || b != b) || a <= b) + 1)
    F(double, c_reg_ogt_f64, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a > b)))
    F(double, c_imm_ogt_f64, (!(a != a || b != b) && a > b) + 1)
    F(double, c_reg_ugt_f64, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a > b)))
    F(double, c_imm_ugt_f64, ((a != a || b != b) || a > b) + 1)
    F(double, c_reg_oge_f64, (int64_t)((uint64_t)x + (uint64_t)(!(a != a || b != b) && a >= b)))
    F(double, c_imm_oge_f64, (!(a != a || b != b) && a >= b) + 1)
    F(double, c_reg_uge_f64, (int64_t)((uint64_t)x + (uint64_t)((a != a || b != b) || a >= b)))
    F(double, c_imm_uge_f64, ((a != a || b != b) || a >= b) + 1)
    { static uint8_t a[70]; for (int s = 0; s < 40; s++) { for (int i = 0; i < 70; i++) { rs = rs * 6364136223846793005ULL + 1442695040888963407ULL; int m = (int)(rs >> 40) % 5; a[i] = (uint8_t)(m == 0 ? 65 : m == 1 ? 90 : m == 2 ? 7 : m == 3 ? 65 - 1 + (int)(rs >> 50) % 3 : (int64_t)(rs >> 20)); }
      for (int n = 0; n <= 70; n += 1 + n / 8) { int64_t k = 0, z = 0; for (int i = 0; i < n; i++) { k += a[i] >= 65 && a[i] <= 90; if (a[i] == 7) z += k; } eq("range_b", range_b(a, n), z * 1000 + k); } } }
    { static int32_t a[70]; for (int s = 0; s < 40; s++) { for (int i = 0; i < 70; i++) { rs = rs * 6364136223846793005ULL + 1442695040888963407ULL; int m = (int)(rs >> 40) % 5; a[i] = (int32_t)(m == 0 ? -5 : m == 1 ? 12 : m == 2 ? 7 : m == 3 ? -5 - 1 + (int)(rs >> 50) % 3 : (int64_t)(rs >> 20)); }
      for (int n = 0; n <= 70; n += 1 + n / 8) { int64_t k = 0, z = 0; for (int i = 0; i < n; i++) { k += a[i] >= -5 && a[i] < 12; if (a[i] == 7) z += k; } eq("range_w", range_w(a, n), z * 1000 + k); } } }
    { static uint16_t a[70]; for (int s = 0; s < 40; s++) { for (int i = 0; i < 70; i++) { rs = rs * 6364136223846793005ULL + 1442695040888963407ULL; int m = (int)(rs >> 40) % 5; a[i] = (uint16_t)(m == 0 ? 100 : m == 1 ? 40000 : m == 2 ? 7 : m == 3 ? 100 - 1 + (int)(rs >> 50) % 3 : (int64_t)(rs >> 20)); }
      for (int n = 0; n <= 70; n += 1 + n / 8) { int64_t k = 0, z = 0; for (int i = 0; i < n; i++) { k += a[i] > 100 && a[i] < 40000; if (a[i] == 7) z += k; } eq("range_h", range_h(a, n), z * 1000 + k); } } }
    { static int64_t a[70]; for (int s = 0; s < 40; s++) { for (int i = 0; i < 70; i++) { rs = rs * 6364136223846793005ULL + 1442695040888963407ULL; int m = (int)(rs >> 40) % 5; a[i] = (int64_t)(m == 0 ? -1 : m == 1 ? 255 : m == 2 ? 7 : m == 3 ? -1 - 1 + (int)(rs >> 50) % 3 : (int64_t)(rs >> 20)); }
      for (int n = 0; n <= 70; n += 1 + n / 8) { int64_t k = 0, z = 0; for (int i = 0; i < n; i++) { k += a[i] > -1 && a[i] <= 255; if (a[i] == 7) z += k; } eq("range_q", range_q(a, n), z * 1000 + k); } } }
    printf("count_cmp: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
