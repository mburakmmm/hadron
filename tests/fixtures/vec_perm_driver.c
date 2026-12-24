/* Oracle for tests/fixtures/vec_perm.hir (P6.R9), computed lane by lane on bytes. Generated; do not edit by hand. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

typedef void (*fn)(const void *, const void *, void *);
static long checks, fails;
static uint64_t rs = 0x9E3779B97F4A7C15ull;
static uint64_t rnd(void) { rs ^= rs << 13; rs ^= rs >> 7; rs ^= rs << 17; return rs; }
static uint64_t get(const unsigned char *p, int b) { uint64_t v = 0; for (int i = 0; i < b; i++) v |= (uint64_t)p[i] << (8 * i); return v; }
static void put(unsigned char *p, int b, uint64_t v) { for (int i = 0; i < b; i++) p[i] = (unsigned char)(v >> (8 * i)); }
static void expect(const char *name, const unsigned char *got, const unsigned char *want, int n) {
    checks++;
    if (memcmp(got, want, (size_t)n) == 0) return;
    if (fails++ < 20) { printf("%s got ", name); for (int i = 0; i < n; i++) printf("%02x", got[i]); printf(" want "); for (int i = 0; i < n; i++) printf("%02x", want[i]); printf("\n"); }
}
void s_i8_0(const void *, const void *, void *);
void s_i8_1(const void *, const void *, void *);
void s_i8_2(const void *, const void *, void *);
void s_i8_3(const void *, const void *, void *);
void s_i8_4(const void *, const void *, void *);
void s_i8_5(const void *, const void *, void *);
void s_i8_6(const void *, const void *, void *);
void s_i8_7(const void *, const void *, void *);
void s_i8_8(const void *, const void *, void *);
void s_i8_9(const void *, const void *, void *);
void s_i8_10(const void *, const void *, void *);
void s_i8_11(const void *, const void *, void *);
void s_i8_12(const void *, const void *, void *);
void s_i8_13(const void *, const void *, void *);
void s_i8_14(const void *, const void *, void *);
void s_i8_15(const void *, const void *, void *);
void s_i8_16(const void *, const void *, void *);
void s_i8_17(const void *, const void *, void *);
void s_i8_18(const void *, const void *, void *);
void s_i8_19(const void *, const void *, void *);
void s_i8_20(const void *, const void *, void *);
void s_i8_21(const void *, const void *, void *);
void s_i8_22(const void *, const void *, void *);
void s_i8_23(const void *, const void *, void *);
void s_i8_24(const void *, const void *, void *);
void s_i8_25(const void *, const void *, void *);
void s_i8_26(const void *, const void *, void *);
void s_i8_27(const void *, const void *, void *);
void s_i8_28(const void *, const void *, void *);
void s_i8_29(const void *, const void *, void *);
void s_i8_30(const void *, const void *, void *);
void s_i8_31(const void *, const void *, void *);
void s_i8_32(const void *, const void *, void *);
void s_i8_33(const void *, const void *, void *);
void s_i8_34(const void *, const void *, void *);
void s_i8_35(const void *, const void *, void *);
void s_i8_36(const void *, const void *, void *);
void s_i8_37(const void *, const void *, void *);
void s_i8_38(const void *, const void *, void *);
void s_i8_39(const void *, const void *, void *);
void s_i8_40(const void *, const void *, void *);
void s_i8_41(const void *, const void *, void *);
void s_i8_42(const void *, const void *, void *);
void s_i8_43(const void *, const void *, void *);
void s_i8_44(const void *, const void *, void *);
void s_i8_45(const void *, const void *, void *);
void s_i8_46(const void *, const void *, void *);
void s_i8_47(const void *, const void *, void *);
void s_i8_48(const void *, const void *, void *);
void s_i8_49(const void *, const void *, void *);
void s_i8_50(const void *, const void *, void *);
void s_i8_51(const void *, const void *, void *);
void s_i8_52(const void *, const void *, void *);
void s_i8_53(const void *, const void *, void *);
void s_i8_54(const void *, const void *, void *);
void s_i8_55(const void *, const void *, void *);
void s_i8_56(const void *, const void *, void *);
void s_i8_57(const void *, const void *, void *);
void s_i8_58(const void *, const void *, void *);
void s_i8_59(const void *, const void *, void *);
void s_i8_60(const void *, const void *, void *);
void s_i8_61(const void *, const void *, void *);
void s_i8_62(const void *, const void *, void *);
void s_i8_63(const void *, const void *, void *);
void s_i8_64(const void *, const void *, void *);
void s_i8_65(const void *, const void *, void *);
void s_i8_66(const void *, const void *, void *);
void s_i8_67(const void *, const void *, void *);
void s_i8_68(const void *, const void *, void *);
void s_i8_69(const void *, const void *, void *);
void s_i8_70(const void *, const void *, void *);
void s_i8_71(const void *, const void *, void *);
void s_i8_72(const void *, const void *, void *);
void s_i8_73(const void *, const void *, void *);
void s_i8_74(const void *, const void *, void *);
void s_i8_75(const void *, const void *, void *);
void s_i8_76(const void *, const void *, void *);
void s_i8_77(const void *, const void *, void *);
void s_i8_78(const void *, const void *, void *);
void s_i8_79(const void *, const void *, void *);
void s_i8_80(const void *, const void *, void *);
void s_i8_81(const void *, const void *, void *);
void s_i8_82(const void *, const void *, void *);
void s_i8_83(const void *, const void *, void *);
void s_i8_84(const void *, const void *, void *);
void s_i8_85(const void *, const void *, void *);
void s_i8_86(const void *, const void *, void *);
void s_i8_87(const void *, const void *, void *);
void s_i8_88(const void *, const void *, void *);
void s_i8_89(const void *, const void *, void *);
void s_i8_90(const void *, const void *, void *);
void s_i8_91(const void *, const void *, void *);
void s_i8_92(const void *, const void *, void *);
void s_i8_93(const void *, const void *, void *);
void s_i8_94(const void *, const void *, void *);
void s_i8_95(const void *, const void *, void *);
void s_i8_96(const void *, const void *, void *);
void s_i8_97(const void *, const void *, void *);
void s_i8_98(const void *, const void *, void *);
void s_i8_99(const void *, const void *, void *);
void s_i8_100(const void *, const void *, void *);
void s_i8_101(const void *, const void *, void *);
void s_i8_102(const void *, const void *, void *);
void s_i8_103(const void *, const void *, void *);
void s_i8_104(const void *, const void *, void *);
void s_i8_105(const void *, const void *, void *);
void s_i8_106(const void *, const void *, void *);
void s_i8_107(const void *, const void *, void *);
void s_i8_108(const void *, const void *, void *);
void s_i8_109(const void *, const void *, void *);
void s_i8_110(const void *, const void *, void *);
void s_i8_111(const void *, const void *, void *);
void s_i8_112(const void *, const void *, void *);
void s_i8_113(const void *, const void *, void *);
void s_i8_114(const void *, const void *, void *);
void s_i8_115(const void *, const void *, void *);
void s_i8_116(const void *, const void *, void *);
void s_i8_117(const void *, const void *, void *);
void s_i8_118(const void *, const void *, void *);
void s_i8_119(const void *, const void *, void *);
void s_i8_120(const void *, const void *, void *);
void s_i8_121(const void *, const void *, void *);
void s_i8_122(const void *, const void *, void *);
void s_i16_0(const void *, const void *, void *);
void s_i16_1(const void *, const void *, void *);
void s_i16_2(const void *, const void *, void *);
void s_i16_3(const void *, const void *, void *);
void s_i16_4(const void *, const void *, void *);
void s_i16_5(const void *, const void *, void *);
void s_i16_6(const void *, const void *, void *);
void s_i16_7(const void *, const void *, void *);
void s_i16_8(const void *, const void *, void *);
void s_i16_9(const void *, const void *, void *);
void s_i16_10(const void *, const void *, void *);
void s_i16_11(const void *, const void *, void *);
void s_i16_12(const void *, const void *, void *);
void s_i16_13(const void *, const void *, void *);
void s_i16_14(const void *, const void *, void *);
void s_i16_15(const void *, const void *, void *);
void s_i16_16(const void *, const void *, void *);
void s_i16_17(const void *, const void *, void *);
void s_i16_18(const void *, const void *, void *);
void s_i16_19(const void *, const void *, void *);
void s_i16_20(const void *, const void *, void *);
void s_i16_21(const void *, const void *, void *);
void s_i16_22(const void *, const void *, void *);
void s_i16_23(const void *, const void *, void *);
void s_i16_24(const void *, const void *, void *);
void s_i16_25(const void *, const void *, void *);
void s_i16_26(const void *, const void *, void *);
void s_i16_27(const void *, const void *, void *);
void s_i16_28(const void *, const void *, void *);
void s_i16_29(const void *, const void *, void *);
void s_i16_30(const void *, const void *, void *);
void s_i16_31(const void *, const void *, void *);
void s_i16_32(const void *, const void *, void *);
void s_i16_33(const void *, const void *, void *);
void s_i16_34(const void *, const void *, void *);
void s_i16_35(const void *, const void *, void *);
void s_i16_36(const void *, const void *, void *);
void s_i16_37(const void *, const void *, void *);
void s_i16_38(const void *, const void *, void *);
void s_i16_39(const void *, const void *, void *);
void s_i16_40(const void *, const void *, void *);
void s_i16_41(const void *, const void *, void *);
void s_i16_42(const void *, const void *, void *);
void s_i16_43(const void *, const void *, void *);
void s_i16_44(const void *, const void *, void *);
void s_i16_45(const void *, const void *, void *);
void s_i16_46(const void *, const void *, void *);
void s_i16_47(const void *, const void *, void *);
void s_i16_48(const void *, const void *, void *);
void s_i16_49(const void *, const void *, void *);
void s_i16_50(const void *, const void *, void *);
void s_i16_51(const void *, const void *, void *);
void s_i16_52(const void *, const void *, void *);
void s_i16_53(const void *, const void *, void *);
void s_i16_54(const void *, const void *, void *);
void s_i16_55(const void *, const void *, void *);
void s_i16_56(const void *, const void *, void *);
void s_i16_57(const void *, const void *, void *);
void s_i16_58(const void *, const void *, void *);
void s_i16_59(const void *, const void *, void *);
void s_i16_60(const void *, const void *, void *);
void s_i16_61(const void *, const void *, void *);
void s_i16_62(const void *, const void *, void *);
void s_i16_63(const void *, const void *, void *);
void s_i16_64(const void *, const void *, void *);
void s_i16_65(const void *, const void *, void *);
void s_i16_66(const void *, const void *, void *);
void s_i16_67(const void *, const void *, void *);
void s_i16_68(const void *, const void *, void *);
void s_i16_69(const void *, const void *, void *);
void s_i16_70(const void *, const void *, void *);
void s_i16_71(const void *, const void *, void *);
void s_i16_72(const void *, const void *, void *);
void s_i16_73(const void *, const void *, void *);
void s_i16_74(const void *, const void *, void *);
void s_i16_75(const void *, const void *, void *);
void s_i16_76(const void *, const void *, void *);
void s_i16_77(const void *, const void *, void *);
void s_i16_78(const void *, const void *, void *);
void s_i16_79(const void *, const void *, void *);
void s_i16_80(const void *, const void *, void *);
void s_i16_81(const void *, const void *, void *);
void s_i16_82(const void *, const void *, void *);
void s_i16_83(const void *, const void *, void *);
void s_i16_84(const void *, const void *, void *);
void s_i16_85(const void *, const void *, void *);
void s_i16_86(const void *, const void *, void *);
void s_i16_87(const void *, const void *, void *);
void s_i16_88(const void *, const void *, void *);
void s_i16_89(const void *, const void *, void *);
void s_i16_90(const void *, const void *, void *);
void s_i16_91(const void *, const void *, void *);
void s_i16_92(const void *, const void *, void *);
void s_i16_93(const void *, const void *, void *);
void s_i16_94(const void *, const void *, void *);
void s_i16_95(const void *, const void *, void *);
void s_i16_96(const void *, const void *, void *);
void s_i16_97(const void *, const void *, void *);
void s_i16_98(const void *, const void *, void *);
void s_i16_99(const void *, const void *, void *);
void s_i16_100(const void *, const void *, void *);
void s_i32_0(const void *, const void *, void *);
void s_i32_1(const void *, const void *, void *);
void s_i32_2(const void *, const void *, void *);
void s_i32_3(const void *, const void *, void *);
void s_i32_4(const void *, const void *, void *);
void s_i32_5(const void *, const void *, void *);
void s_i32_6(const void *, const void *, void *);
void s_i32_7(const void *, const void *, void *);
void s_i32_8(const void *, const void *, void *);
void s_i32_9(const void *, const void *, void *);
void s_i32_10(const void *, const void *, void *);
void s_i32_11(const void *, const void *, void *);
void s_i32_12(const void *, const void *, void *);
void s_i32_13(const void *, const void *, void *);
void s_i32_14(const void *, const void *, void *);
void s_i32_15(const void *, const void *, void *);
void s_i32_16(const void *, const void *, void *);
void s_i32_17(const void *, const void *, void *);
void s_i32_18(const void *, const void *, void *);
void s_i32_19(const void *, const void *, void *);
void s_i32_20(const void *, const void *, void *);
void s_i32_21(const void *, const void *, void *);
void s_i32_22(const void *, const void *, void *);
void s_i32_23(const void *, const void *, void *);
void s_i32_24(const void *, const void *, void *);
void s_i32_25(const void *, const void *, void *);
void s_i32_26(const void *, const void *, void *);
void s_i32_27(const void *, const void *, void *);
void s_i32_28(const void *, const void *, void *);
void s_i32_29(const void *, const void *, void *);
void s_i32_30(const void *, const void *, void *);
void s_i32_31(const void *, const void *, void *);
void s_i32_32(const void *, const void *, void *);
void s_i32_33(const void *, const void *, void *);
void s_i32_34(const void *, const void *, void *);
void s_i32_35(const void *, const void *, void *);
void s_i32_36(const void *, const void *, void *);
void s_i32_37(const void *, const void *, void *);
void s_i32_38(const void *, const void *, void *);
void s_i32_39(const void *, const void *, void *);
void s_i32_40(const void *, const void *, void *);
void s_i32_41(const void *, const void *, void *);
void s_i32_42(const void *, const void *, void *);
void s_i32_43(const void *, const void *, void *);
void s_i32_44(const void *, const void *, void *);
void s_i32_45(const void *, const void *, void *);
void s_i32_46(const void *, const void *, void *);
void s_i32_47(const void *, const void *, void *);
void s_i32_48(const void *, const void *, void *);
void s_i32_49(const void *, const void *, void *);
void s_i32_50(const void *, const void *, void *);
void s_i32_51(const void *, const void *, void *);
void s_i32_52(const void *, const void *, void *);
void s_i32_53(const void *, const void *, void *);
void s_i32_54(const void *, const void *, void *);
void s_i32_55(const void *, const void *, void *);
void s_i32_56(const void *, const void *, void *);
void s_i32_57(const void *, const void *, void *);
void s_i32_58(const void *, const void *, void *);
void s_i32_59(const void *, const void *, void *);
void s_i32_60(const void *, const void *, void *);
void s_i32_61(const void *, const void *, void *);
void s_i32_62(const void *, const void *, void *);
void s_i32_63(const void *, const void *, void *);
void s_i32_64(const void *, const void *, void *);
void s_i32_65(const void *, const void *, void *);
void s_i32_66(const void *, const void *, void *);
void s_i32_67(const void *, const void *, void *);
void s_i32_68(const void *, const void *, void *);
void s_i32_69(const void *, const void *, void *);
void s_i32_70(const void *, const void *, void *);
void s_i32_71(const void *, const void *, void *);
void s_i32_72(const void *, const void *, void *);
void s_i32_73(const void *, const void *, void *);
void s_i32_74(const void *, const void *, void *);
void s_i32_75(const void *, const void *, void *);
void s_i32_76(const void *, const void *, void *);
void s_i32_77(const void *, const void *, void *);
void s_i32_78(const void *, const void *, void *);
void s_i32_79(const void *, const void *, void *);
void s_i32_80(const void *, const void *, void *);
void s_i32_81(const void *, const void *, void *);
void s_i32_82(const void *, const void *, void *);
void s_i32_83(const void *, const void *, void *);
void s_i32_84(const void *, const void *, void *);
void s_i32_85(const void *, const void *, void *);
void s_i32_86(const void *, const void *, void *);
void s_i32_87(const void *, const void *, void *);
void s_i32_88(const void *, const void *, void *);
void s_i32_89(const void *, const void *, void *);
void s_i32_90(const void *, const void *, void *);
void s_i32_91(const void *, const void *, void *);
void s_i32_92(const void *, const void *, void *);
void s_i32_93(const void *, const void *, void *);
void s_i32_94(const void *, const void *, void *);
void s_i32_95(const void *, const void *, void *);
void s_i32_96(const void *, const void *, void *);
void s_i32_97(const void *, const void *, void *);
void s_i32_98(const void *, const void *, void *);
void s_i32_99(const void *, const void *, void *);
void s_i32_100(const void *, const void *, void *);
void s_i32_101(const void *, const void *, void *);
void s_i32_102(const void *, const void *, void *);
void s_i32_103(const void *, const void *, void *);
void s_i32_104(const void *, const void *, void *);
void s_i32_105(const void *, const void *, void *);
void s_i32_106(const void *, const void *, void *);
void s_i32_107(const void *, const void *, void *);
void s_i32_108(const void *, const void *, void *);
void s_i32_109(const void *, const void *, void *);
void s_i32_110(const void *, const void *, void *);
void s_i32_111(const void *, const void *, void *);
void s_i32_112(const void *, const void *, void *);
void s_i32_113(const void *, const void *, void *);
void s_i32_114(const void *, const void *, void *);
void s_i32_115(const void *, const void *, void *);
void s_i32_116(const void *, const void *, void *);
void s_i32_117(const void *, const void *, void *);
void s_i32_118(const void *, const void *, void *);
void s_i32_119(const void *, const void *, void *);
void s_i32_120(const void *, const void *, void *);
void s_i32_121(const void *, const void *, void *);
void s_i32_122(const void *, const void *, void *);
void s_i32_123(const void *, const void *, void *);
void s_i32_124(const void *, const void *, void *);
void s_i32_125(const void *, const void *, void *);
void s_i32_126(const void *, const void *, void *);
void s_i32_127(const void *, const void *, void *);
void s_i32_128(const void *, const void *, void *);
void s_i32_129(const void *, const void *, void *);
void s_i32_130(const void *, const void *, void *);
void s_i32_131(const void *, const void *, void *);
void s_i32_132(const void *, const void *, void *);
void s_i32_133(const void *, const void *, void *);
void s_i32_134(const void *, const void *, void *);
void s_i32_135(const void *, const void *, void *);
void s_i32_136(const void *, const void *, void *);
void s_i32_137(const void *, const void *, void *);
void s_i32_138(const void *, const void *, void *);
void s_i32_139(const void *, const void *, void *);
void s_i32_140(const void *, const void *, void *);
void s_i32_141(const void *, const void *, void *);
void s_i32_142(const void *, const void *, void *);
void s_i32_143(const void *, const void *, void *);
void s_i64_0(const void *, const void *, void *);
void s_i64_1(const void *, const void *, void *);
void s_i64_2(const void *, const void *, void *);
void s_i64_3(const void *, const void *, void *);
void s_i64_4(const void *, const void *, void *);
void s_i64_5(const void *, const void *, void *);
void s_i64_6(const void *, const void *, void *);
void s_i64_7(const void *, const void *, void *);
void s_i64_8(const void *, const void *, void *);
void s_i64_9(const void *, const void *, void *);
void s_i64_10(const void *, const void *, void *);
void s_i64_11(const void *, const void *, void *);
void s_i64_12(const void *, const void *, void *);
void s_i64_13(const void *, const void *, void *);
void s_i64_14(const void *, const void *, void *);
void s_i64_15(const void *, const void *, void *);
void m_i8_0(const void *, const void *, void *);
void m_i8_1(const void *, const void *, void *);
void m_i8_2(const void *, const void *, void *);
void m_i8_3(const void *, const void *, void *);
void m_i8_4(const void *, const void *, void *);
void m_i8_5(const void *, const void *, void *);
void m_i16_0(const void *, const void *, void *);
void m_i16_1(const void *, const void *, void *);
void m_i16_2(const void *, const void *, void *);
void m_i16_3(const void *, const void *, void *);
void m_i16_4(const void *, const void *, void *);
void m_i16_5(const void *, const void *, void *);
void m_i16_6(const void *, const void *, void *);
void m_i16_7(const void *, const void *, void *);
void m_i16_8(const void *, const void *, void *);
void m_i16_9(const void *, const void *, void *);
void m_i16_10(const void *, const void *, void *);
void m_i32_0(const void *, const void *, void *);
void m_i32_1(const void *, const void *, void *);
void m_i32_2(const void *, const void *, void *);
void m_i32_3(const void *, const void *, void *);
void m_i32_4(const void *, const void *, void *);
void m_i32_5(const void *, const void *, void *);
void m_i32_6(const void *, const void *, void *);
void m_i32_7(const void *, const void *, void *);
void m_i32_8(const void *, const void *, void *);
void m_i32_9(const void *, const void *, void *);
void m_i32_10(const void *, const void *, void *);
void m_i64_0(const void *, const void *, void *);
void m_i64_1(const void *, const void *, void *);
void m_i64_2(const void *, const void *, void *);
void m_i64_3(const void *, const void *, void *);
void m_i64_4(const void *, const void *, void *);
void m_i64_5(const void *, const void *, void *);
void m_i64_6(const void *, const void *, void *);
void m_i64_7(const void *, const void *, void *);
void m_i64_8(const void *, const void *, void *);
void m_i64_9(const void *, const void *, void *);
void m_i64_10(const void *, const void *, void *);
void x_i8_slt_0(const void *, const void *, void *);
void x_i8_slt_1(const void *, const void *, void *);
void x_i8_sge_0(const void *, const void *, void *);
void x_i8_sge_1(const void *, const void *, void *);
void x_i8_ugt_0(const void *, const void *, void *);
void x_i8_ugt_1(const void *, const void *, void *);
void x_i8_ule_0(const void *, const void *, void *);
void x_i8_ule_1(const void *, const void *, void *);
void x_i16_slt_0(const void *, const void *, void *);
void x_i16_slt_1(const void *, const void *, void *);
void x_i16_sge_0(const void *, const void *, void *);
void x_i16_sge_1(const void *, const void *, void *);
void x_i16_ugt_0(const void *, const void *, void *);
void x_i16_ugt_1(const void *, const void *, void *);
void x_i16_ule_0(const void *, const void *, void *);
void x_i16_ule_1(const void *, const void *, void *);
void x_i32_slt_0(const void *, const void *, void *);
void x_i32_slt_1(const void *, const void *, void *);
void x_i32_sge_0(const void *, const void *, void *);
void x_i32_sge_1(const void *, const void *, void *);
void x_i32_ugt_0(const void *, const void *, void *);
void x_i32_ugt_1(const void *, const void *, void *);
void x_i32_ule_0(const void *, const void *, void *);
void x_i32_ule_1(const void *, const void *, void *);
void x_i64_slt_0(const void *, const void *, void *);
void x_i64_slt_1(const void *, const void *, void *);
void x_i64_sge_0(const void *, const void *, void *);
void x_i64_sge_1(const void *, const void *, void *);
void x_i64_ugt_0(const void *, const void *, void *);
void x_i64_ugt_1(const void *, const void *, void *);
void x_i64_ule_0(const void *, const void *, void *);
void x_i64_ule_1(const void *, const void *, void *);
void cs_f32(const void *, const void *, void *);
void cs_f64(const void *, const void *, void *);
static const struct { fn f; const char *name; unsigned char b, m[16]; } shuf[] = {
    { s_i8_0, "s_i8_0", 1, { 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7 } },
    { s_i8_1, "s_i8_1", 1, { 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 14, 14, 15, 15 } },
    { s_i8_2, "s_i8_2", 1, { 0, 2, 4, 6, 8, 10, 12, 14, 0, 2, 4, 6, 8, 10, 12, 14 } },
    { s_i8_3, "s_i8_3", 1, { 1, 3, 5, 7, 9, 11, 13, 15, 1, 3, 5, 7, 9, 11, 13, 15 } },
    { s_i8_4, "s_i8_4", 1, { 0, 0, 2, 2, 4, 4, 6, 6, 8, 8, 10, 10, 12, 12, 14, 14 } },
    { s_i8_5, "s_i8_5", 1, { 1, 1, 3, 3, 5, 5, 7, 7, 9, 9, 11, 11, 13, 13, 15, 15 } },
    { s_i8_6, "s_i8_6", 1, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } },
    { s_i8_7, "s_i8_7", 1, { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0 } },
    { s_i8_8, "s_i8_8", 1, { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1 } },
    { s_i8_9, "s_i8_9", 1, { 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2 } },
    { s_i8_10, "s_i8_10", 1, { 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3 } },
    { s_i8_11, "s_i8_11", 1, { 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4 } },
    { s_i8_12, "s_i8_12", 1, { 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5 } },
    { s_i8_13, "s_i8_13", 1, { 7, 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6 } },
    { s_i8_14, "s_i8_14", 1, { 8, 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7 } },
    { s_i8_15, "s_i8_15", 1, { 9, 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8 } },
    { s_i8_16, "s_i8_16", 1, { 10, 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 } },
    { s_i8_17, "s_i8_17", 1, { 11, 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 } },
    { s_i8_18, "s_i8_18", 1, { 12, 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 } },
    { s_i8_19, "s_i8_19", 1, { 13, 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } },
    { s_i8_20, "s_i8_20", 1, { 14, 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13 } },
    { s_i8_21, "s_i8_21", 1, { 15, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 } },
    { s_i8_22, "s_i8_22", 1, { 1, 0, 3, 2, 5, 4, 7, 6, 9, 8, 11, 10, 13, 12, 15, 14 } },
    { s_i8_23, "s_i8_23", 1, { 3, 2, 1, 0, 7, 6, 5, 4, 11, 10, 9, 8, 15, 14, 13, 12 } },
    { s_i8_24, "s_i8_24", 1, { 7, 6, 5, 4, 3, 2, 1, 0, 15, 14, 13, 12, 11, 10, 9, 8 } },
    { s_i8_25, "s_i8_25", 1, { 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0 } },
    { s_i8_26, "s_i8_26", 1, { 0, 16, 1, 17, 2, 18, 3, 19, 4, 20, 5, 21, 6, 22, 7, 23 } },
    { s_i8_27, "s_i8_27", 1, { 8, 24, 9, 25, 10, 26, 11, 27, 12, 28, 13, 29, 14, 30, 15, 31 } },
    { s_i8_28, "s_i8_28", 1, { 0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30 } },
    { s_i8_29, "s_i8_29", 1, { 1, 3, 5, 7, 9, 11, 13, 15, 17, 19, 21, 23, 25, 27, 29, 31 } },
    { s_i8_30, "s_i8_30", 1, { 0, 16, 2, 18, 4, 20, 6, 22, 8, 24, 10, 26, 12, 28, 14, 30 } },
    { s_i8_31, "s_i8_31", 1, { 1, 17, 3, 19, 5, 21, 7, 23, 9, 25, 11, 27, 13, 29, 15, 31 } },
    { s_i8_32, "s_i8_32", 1, { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 } },
    { s_i8_33, "s_i8_33", 1, { 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17 } },
    { s_i8_34, "s_i8_34", 1, { 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 } },
    { s_i8_35, "s_i8_35", 1, { 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 } },
    { s_i8_36, "s_i8_36", 1, { 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20 } },
    { s_i8_37, "s_i8_37", 1, { 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21 } },
    { s_i8_38, "s_i8_38", 1, { 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22 } },
    { s_i8_39, "s_i8_39", 1, { 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23 } },
    { s_i8_40, "s_i8_40", 1, { 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24 } },
    { s_i8_41, "s_i8_41", 1, { 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25 } },
    { s_i8_42, "s_i8_42", 1, { 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26 } },
    { s_i8_43, "s_i8_43", 1, { 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27 } },
    { s_i8_44, "s_i8_44", 1, { 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28 } },
    { s_i8_45, "s_i8_45", 1, { 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29 } },
    { s_i8_46, "s_i8_46", 1, { 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30 } },
    { s_i8_47, "s_i8_47", 1, { 0, 17, 2, 19, 4, 21, 6, 23, 8, 25, 10, 27, 12, 29, 14, 31 } },
    { s_i8_48, "s_i8_48", 1, { 16, 0, 17, 1, 18, 2, 19, 3, 20, 4, 21, 5, 22, 6, 23, 7 } },
    { s_i8_49, "s_i8_49", 1, { 24, 8, 25, 9, 26, 10, 27, 11, 28, 12, 29, 13, 30, 14, 31, 15 } },
    { s_i8_50, "s_i8_50", 1, { 16, 18, 20, 22, 24, 26, 28, 30, 0, 2, 4, 6, 8, 10, 12, 14 } },
    { s_i8_51, "s_i8_51", 1, { 17, 19, 21, 23, 25, 27, 29, 31, 1, 3, 5, 7, 9, 11, 13, 15 } },
    { s_i8_52, "s_i8_52", 1, { 16, 0, 18, 2, 20, 4, 22, 6, 24, 8, 26, 10, 28, 12, 30, 14 } },
    { s_i8_53, "s_i8_53", 1, { 17, 1, 19, 3, 21, 5, 23, 7, 25, 9, 27, 11, 29, 13, 31, 15 } },
    { s_i8_54, "s_i8_54", 1, { 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31 } },
    { s_i8_55, "s_i8_55", 1, { 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 0 } },
    { s_i8_56, "s_i8_56", 1, { 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 0, 1 } },
    { s_i8_57, "s_i8_57", 1, { 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 0, 1, 2 } },
    { s_i8_58, "s_i8_58", 1, { 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 0, 1, 2, 3 } },
    { s_i8_59, "s_i8_59", 1, { 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 0, 1, 2, 3, 4 } },
    { s_i8_60, "s_i8_60", 1, { 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 0, 1, 2, 3, 4, 5 } },
    { s_i8_61, "s_i8_61", 1, { 23, 24, 25, 26, 27, 28, 29, 30, 31, 0, 1, 2, 3, 4, 5, 6 } },
    { s_i8_62, "s_i8_62", 1, { 24, 25, 26, 27, 28, 29, 30, 31, 0, 1, 2, 3, 4, 5, 6, 7 } },
    { s_i8_63, "s_i8_63", 1, { 25, 26, 27, 28, 29, 30, 31, 0, 1, 2, 3, 4, 5, 6, 7, 8 } },
    { s_i8_64, "s_i8_64", 1, { 26, 27, 28, 29, 30, 31, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 } },
    { s_i8_65, "s_i8_65", 1, { 27, 28, 29, 30, 31, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 } },
    { s_i8_66, "s_i8_66", 1, { 28, 29, 30, 31, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 } },
    { s_i8_67, "s_i8_67", 1, { 29, 30, 31, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } },
    { s_i8_68, "s_i8_68", 1, { 30, 31, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13 } },
    { s_i8_69, "s_i8_69", 1, { 31, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14 } },
    { s_i8_70, "s_i8_70", 1, { 16, 1, 18, 3, 20, 5, 22, 7, 24, 9, 26, 11, 28, 13, 30, 15 } },
    { s_i8_71, "s_i8_71", 1, { 17, 16, 19, 18, 21, 20, 23, 22, 25, 24, 27, 26, 29, 28, 31, 30 } },
    { s_i8_72, "s_i8_72", 1, { 19, 18, 17, 16, 23, 22, 21, 20, 27, 26, 25, 24, 31, 30, 29, 28 } },
    { s_i8_73, "s_i8_73", 1, { 23, 22, 21, 20, 19, 18, 17, 16, 31, 30, 29, 28, 27, 26, 25, 24 } },
    { s_i8_74, "s_i8_74", 1, { 31, 30, 29, 28, 27, 26, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16 } },
    { s_i8_75, "s_i8_75", 1, { 16, 16, 17, 17, 18, 18, 19, 19, 20, 20, 21, 21, 22, 22, 23, 23 } },
    { s_i8_76, "s_i8_76", 1, { 24, 24, 25, 25, 26, 26, 27, 27, 28, 28, 29, 29, 30, 30, 31, 31 } },
    { s_i8_77, "s_i8_77", 1, { 16, 18, 20, 22, 24, 26, 28, 30, 16, 18, 20, 22, 24, 26, 28, 30 } },
    { s_i8_78, "s_i8_78", 1, { 17, 19, 21, 23, 25, 27, 29, 31, 17, 19, 21, 23, 25, 27, 29, 31 } },
    { s_i8_79, "s_i8_79", 1, { 16, 16, 18, 18, 20, 20, 22, 22, 24, 24, 26, 26, 28, 28, 30, 30 } },
    { s_i8_80, "s_i8_80", 1, { 17, 17, 19, 19, 21, 21, 23, 23, 25, 25, 27, 27, 29, 29, 31, 31 } },
    { s_i8_81, "s_i8_81", 1, { 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 16 } },
    { s_i8_82, "s_i8_82", 1, { 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 16, 17 } },
    { s_i8_83, "s_i8_83", 1, { 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 16, 17, 18 } },
    { s_i8_84, "s_i8_84", 1, { 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 16, 17, 18, 19 } },
    { s_i8_85, "s_i8_85", 1, { 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 16, 17, 18, 19, 20 } },
    { s_i8_86, "s_i8_86", 1, { 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 16, 17, 18, 19, 20, 21 } },
    { s_i8_87, "s_i8_87", 1, { 23, 24, 25, 26, 27, 28, 29, 30, 31, 16, 17, 18, 19, 20, 21, 22 } },
    { s_i8_88, "s_i8_88", 1, { 24, 25, 26, 27, 28, 29, 30, 31, 16, 17, 18, 19, 20, 21, 22, 23 } },
    { s_i8_89, "s_i8_89", 1, { 25, 26, 27, 28, 29, 30, 31, 16, 17, 18, 19, 20, 21, 22, 23, 24 } },
    { s_i8_90, "s_i8_90", 1, { 26, 27, 28, 29, 30, 31, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25 } },
    { s_i8_91, "s_i8_91", 1, { 27, 28, 29, 30, 31, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26 } },
    { s_i8_92, "s_i8_92", 1, { 28, 29, 30, 31, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27 } },
    { s_i8_93, "s_i8_93", 1, { 29, 30, 31, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28 } },
    { s_i8_94, "s_i8_94", 1, { 30, 31, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29 } },
    { s_i8_95, "s_i8_95", 1, { 31, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30 } },
    { s_i8_96, "s_i8_96", 1, { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 } },
    { s_i8_97, "s_i8_97", 1, { 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15 } },
    { s_i8_98, "s_i8_98", 1, { 16, 16, 16, 16, 16, 16, 16, 16, 16, 16, 16, 16, 16, 16, 16, 16 } },
    { s_i8_99, "s_i8_99", 1, { 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31, 31 } },
    { s_i8_100, "s_i8_100", 1, { 20, 9, 25, 3, 4, 6, 23, 3, 13, 2, 5, 27, 26, 4, 15, 5 } },
    { s_i8_101, "s_i8_101", 1, { 27, 3, 7, 14, 3, 25, 3, 14, 2, 8, 18, 26, 9, 7, 19, 11 } },
    { s_i8_102, "s_i8_102", 1, { 6, 12, 23, 6, 4, 3, 13, 31, 27, 20, 29, 29, 23, 19, 15, 11 } },
    { s_i8_103, "s_i8_103", 1, { 15, 5, 19, 31, 21, 28, 18, 4, 7, 26, 10, 21, 9, 31, 26, 2 } },
    { s_i8_104, "s_i8_104", 1, { 4, 20, 21, 22, 31, 29, 4, 5, 17, 30, 4, 3, 19, 28, 18, 24 } },
    { s_i8_105, "s_i8_105", 1, { 22, 1, 29, 22, 10, 7, 31, 3, 13, 18, 8, 15, 25, 25, 31, 5 } },
    { s_i8_106, "s_i8_106", 1, { 10, 28, 25, 17, 8, 27, 17, 26, 22, 24, 14, 9, 5, 11, 9, 14 } },
    { s_i8_107, "s_i8_107", 1, { 14, 0, 31, 11, 16, 18, 0, 9, 26, 23, 20, 8, 3, 29, 25, 25 } },
    { s_i8_108, "s_i8_108", 1, { 12, 12, 3, 15, 12, 1, 6, 2, 6, 14, 5, 3, 10, 1, 3, 0 } },
    { s_i8_109, "s_i8_109", 1, { 4, 3, 11, 0, 2, 6, 12, 4, 8, 11, 11, 15, 3, 3, 15, 14 } },
    { s_i8_110, "s_i8_110", 1, { 15, 15, 9, 2, 4, 3, 10, 8, 15, 5, 0, 6, 11, 4, 0, 9 } },
    { s_i8_111, "s_i8_111", 1, { 2, 8, 11, 5, 11, 7, 10, 7, 6, 7, 12, 7, 6, 15, 11, 0 } },
    { s_i8_112, "s_i8_112", 1, { 0, 8, 15, 8, 6, 11, 14, 11, 11, 2, 7, 3, 7, 15, 6, 10 } },
    { s_i8_113, "s_i8_113", 1, { 6, 15, 0, 15, 11, 2, 3, 12, 6, 15, 5, 13, 10, 2, 12, 14 } },
    { s_i8_114, "s_i8_114", 1, { 12, 2, 5, 5, 4, 0, 4, 14, 4, 15, 11, 4, 4, 0, 0, 3 } },
    { s_i8_115, "s_i8_115", 1, { 4, 13, 6, 6, 0, 8, 6, 9, 7, 10, 8, 13, 4, 1, 11, 14 } },
    { s_i8_116, "s_i8_116", 1, { 0, 1, 2, 3, 26, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } },
    { s_i8_117, "s_i8_117", 1, { 9, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } },
    { s_i8_118, "s_i8_118", 1, { 0, 1, 2, 3, 4, 28, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } },
    { s_i8_119, "s_i8_119", 1, { 0, 1, 2, 3, 0, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } },
    { s_i8_120, "s_i8_120", 1, { 0, 1, 2, 3, 11, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } },
    { s_i8_121, "s_i8_121", 1, { 0, 1, 2, 30, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 } },
    { s_i8_122, "s_i8_122", 1, { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 3, 11, 12, 13, 14, 15 } },
    { s_i16_0, "s_i16_0", 2, { 0, 0, 1, 1, 2, 2, 3, 3 } },
    { s_i16_1, "s_i16_1", 2, { 4, 4, 5, 5, 6, 6, 7, 7 } },
    { s_i16_2, "s_i16_2", 2, { 0, 2, 4, 6, 0, 2, 4, 6 } },
    { s_i16_3, "s_i16_3", 2, { 1, 3, 5, 7, 1, 3, 5, 7 } },
    { s_i16_4, "s_i16_4", 2, { 0, 0, 2, 2, 4, 4, 6, 6 } },
    { s_i16_5, "s_i16_5", 2, { 1, 1, 3, 3, 5, 5, 7, 7 } },
    { s_i16_6, "s_i16_6", 2, { 0, 1, 2, 3, 4, 5, 6, 7 } },
    { s_i16_7, "s_i16_7", 2, { 1, 2, 3, 4, 5, 6, 7, 0 } },
    { s_i16_8, "s_i16_8", 2, { 2, 3, 4, 5, 6, 7, 0, 1 } },
    { s_i16_9, "s_i16_9", 2, { 3, 4, 5, 6, 7, 0, 1, 2 } },
    { s_i16_10, "s_i16_10", 2, { 4, 5, 6, 7, 0, 1, 2, 3 } },
    { s_i16_11, "s_i16_11", 2, { 5, 6, 7, 0, 1, 2, 3, 4 } },
    { s_i16_12, "s_i16_12", 2, { 6, 7, 0, 1, 2, 3, 4, 5 } },
    { s_i16_13, "s_i16_13", 2, { 7, 0, 1, 2, 3, 4, 5, 6 } },
    { s_i16_14, "s_i16_14", 2, { 1, 0, 3, 2, 5, 4, 7, 6 } },
    { s_i16_15, "s_i16_15", 2, { 3, 2, 1, 0, 7, 6, 5, 4 } },
    { s_i16_16, "s_i16_16", 2, { 7, 6, 5, 4, 3, 2, 1, 0 } },
    { s_i16_17, "s_i16_17", 2, { 0, 8, 1, 9, 2, 10, 3, 11 } },
    { s_i16_18, "s_i16_18", 2, { 4, 12, 5, 13, 6, 14, 7, 15 } },
    { s_i16_19, "s_i16_19", 2, { 0, 2, 4, 6, 8, 10, 12, 14 } },
    { s_i16_20, "s_i16_20", 2, { 1, 3, 5, 7, 9, 11, 13, 15 } },
    { s_i16_21, "s_i16_21", 2, { 0, 8, 2, 10, 4, 12, 6, 14 } },
    { s_i16_22, "s_i16_22", 2, { 1, 9, 3, 11, 5, 13, 7, 15 } },
    { s_i16_23, "s_i16_23", 2, { 1, 2, 3, 4, 5, 6, 7, 8 } },
    { s_i16_24, "s_i16_24", 2, { 2, 3, 4, 5, 6, 7, 8, 9 } },
    { s_i16_25, "s_i16_25", 2, { 3, 4, 5, 6, 7, 8, 9, 10 } },
    { s_i16_26, "s_i16_26", 2, { 4, 5, 6, 7, 8, 9, 10, 11 } },
    { s_i16_27, "s_i16_27", 2, { 5, 6, 7, 8, 9, 10, 11, 12 } },
    { s_i16_28, "s_i16_28", 2, { 6, 7, 8, 9, 10, 11, 12, 13 } },
    { s_i16_29, "s_i16_29", 2, { 7, 8, 9, 10, 11, 12, 13, 14 } },
    { s_i16_30, "s_i16_30", 2, { 0, 9, 2, 11, 4, 13, 6, 15 } },
    { s_i16_31, "s_i16_31", 2, { 8, 0, 9, 1, 10, 2, 11, 3 } },
    { s_i16_32, "s_i16_32", 2, { 12, 4, 13, 5, 14, 6, 15, 7 } },
    { s_i16_33, "s_i16_33", 2, { 8, 10, 12, 14, 0, 2, 4, 6 } },
    { s_i16_34, "s_i16_34", 2, { 9, 11, 13, 15, 1, 3, 5, 7 } },
    { s_i16_35, "s_i16_35", 2, { 8, 0, 10, 2, 12, 4, 14, 6 } },
    { s_i16_36, "s_i16_36", 2, { 9, 1, 11, 3, 13, 5, 15, 7 } },
    { s_i16_37, "s_i16_37", 2, { 8, 9, 10, 11, 12, 13, 14, 15 } },
    { s_i16_38, "s_i16_38", 2, { 9, 10, 11, 12, 13, 14, 15, 0 } },
    { s_i16_39, "s_i16_39", 2, { 10, 11, 12, 13, 14, 15, 0, 1 } },
    { s_i16_40, "s_i16_40", 2, { 11, 12, 13, 14, 15, 0, 1, 2 } },
    { s_i16_41, "s_i16_41", 2, { 12, 13, 14, 15, 0, 1, 2, 3 } },
    { s_i16_42, "s_i16_42", 2, { 13, 14, 15, 0, 1, 2, 3, 4 } },
    { s_i16_43, "s_i16_43", 2, { 14, 15, 0, 1, 2, 3, 4, 5 } },
    { s_i16_44, "s_i16_44", 2, { 15, 0, 1, 2, 3, 4, 5, 6 } },
    { s_i16_45, "s_i16_45", 2, { 8, 1, 10, 3, 12, 5, 14, 7 } },
    { s_i16_46, "s_i16_46", 2, { 9, 8, 11, 10, 13, 12, 15, 14 } },
    { s_i16_47, "s_i16_47", 2, { 11, 10, 9, 8, 15, 14, 13, 12 } },
    { s_i16_48, "s_i16_48", 2, { 15, 14, 13, 12, 11, 10, 9, 8 } },
    { s_i16_49, "s_i16_49", 2, { 8, 8, 9, 9, 10, 10, 11, 11 } },
    { s_i16_50, "s_i16_50", 2, { 12, 12, 13, 13, 14, 14, 15, 15 } },
    { s_i16_51, "s_i16_51", 2, { 8, 10, 12, 14, 8, 10, 12, 14 } },
    { s_i16_52, "s_i16_52", 2, { 9, 11, 13, 15, 9, 11, 13, 15 } },
    { s_i16_53, "s_i16_53", 2, { 8, 8, 10, 10, 12, 12, 14, 14 } },
    { s_i16_54, "s_i16_54", 2, { 9, 9, 11, 11, 13, 13, 15, 15 } },
    { s_i16_55, "s_i16_55", 2, { 9, 10, 11, 12, 13, 14, 15, 8 } },
    { s_i16_56, "s_i16_56", 2, { 10, 11, 12, 13, 14, 15, 8, 9 } },
    { s_i16_57, "s_i16_57", 2, { 11, 12, 13, 14, 15, 8, 9, 10 } },
    { s_i16_58, "s_i16_58", 2, { 12, 13, 14, 15, 8, 9, 10, 11 } },
    { s_i16_59, "s_i16_59", 2, { 13, 14, 15, 8, 9, 10, 11, 12 } },
    { s_i16_60, "s_i16_60", 2, { 14, 15, 8, 9, 10, 11, 12, 13 } },
    { s_i16_61, "s_i16_61", 2, { 15, 8, 9, 10, 11, 12, 13, 14 } },
    { s_i16_62, "s_i16_62", 2, { 0, 0, 0, 0, 0, 0, 0, 0 } },
    { s_i16_63, "s_i16_63", 2, { 7, 7, 7, 7, 7, 7, 7, 7 } },
    { s_i16_64, "s_i16_64", 2, { 8, 8, 8, 8, 8, 8, 8, 8 } },
    { s_i16_65, "s_i16_65", 2, { 15, 15, 15, 15, 15, 15, 15, 15 } },
    { s_i16_66, "s_i16_66", 2, { 1, 7, 6, 8, 1, 3, 14, 0 } },
    { s_i16_67, "s_i16_67", 2, { 2, 14, 10, 6, 8, 14, 15, 7 } },
    { s_i16_68, "s_i16_68", 2, { 8, 6, 14, 4, 13, 3, 12, 14 } },
    { s_i16_69, "s_i16_69", 2, { 10, 2, 7, 13, 2, 6, 9, 3 } },
    { s_i16_70, "s_i16_70", 2, { 4, 11, 4, 8, 4, 14, 7, 3 } },
    { s_i16_71, "s_i16_71", 2, { 12, 15, 5, 7, 5, 13, 12, 10 } },
    { s_i16_72, "s_i16_72", 2, { 13, 6, 11, 10, 2, 11, 0, 10 } },
    { s_i16_73, "s_i16_73", 2, { 14, 14, 0, 12, 10, 9, 2, 3 } },
    { s_i16_74, "s_i16_74", 2, { 7, 3, 2, 8, 8, 1, 5, 8 } },
    { s_i16_75, "s_i16_75", 2, { 4, 13, 8, 12, 4, 15, 10, 2 } },
    { s_i16_76, "s_i16_76", 2, { 8, 1, 5, 13, 2, 8, 0, 2 } },
    { s_i16_77, "s_i16_77", 2, { 8, 2, 7, 2, 8, 3, 14, 0 } },
    { s_i16_78, "s_i16_78", 2, { 5, 6, 4, 2, 0, 3, 1, 2 } },
    { s_i16_79, "s_i16_79", 2, { 4, 0, 2, 3, 4, 4, 3, 4 } },
    { s_i16_80, "s_i16_80", 2, { 7, 2, 4, 5, 0, 4, 0, 0 } },
    { s_i16_81, "s_i16_81", 2, { 0, 3, 7, 3, 7, 1, 6, 7 } },
    { s_i16_82, "s_i16_82", 2, { 6, 4, 3, 3, 5, 3, 2, 6 } },
    { s_i16_83, "s_i16_83", 2, { 5, 0, 2, 0, 1, 4, 6, 2 } },
    { s_i16_84, "s_i16_84", 2, { 0, 1, 6, 4, 3, 4, 0, 7 } },
    { s_i16_85, "s_i16_85", 2, { 2, 2, 4, 7, 0, 4, 5, 5 } },
    { s_i16_86, "s_i16_86", 2, { 2, 1, 0, 2, 5, 6, 5, 4 } },
    { s_i16_87, "s_i16_87", 2, { 2, 3, 0, 3, 6, 5, 5, 4 } },
    { s_i16_88, "s_i16_88", 2, { 0, 2, 0, 1, 7, 4, 7, 4 } },
    { s_i16_89, "s_i16_89", 2, { 2, 2, 1, 0, 5, 7, 6, 7 } },
    { s_i16_90, "s_i16_90", 2, { 1, 2, 1, 0, 7, 5, 4, 5 } },
    { s_i16_91, "s_i16_91", 2, { 0, 0, 0, 1, 6, 4, 7, 7 } },
    { s_i16_92, "s_i16_92", 2, { 0, 0, 1, 3, 6, 4, 7, 4 } },
    { s_i16_93, "s_i16_93", 2, { 0, 0, 3, 2, 4, 6, 5, 5 } },
    { s_i16_94, "s_i16_94", 2, { 0, 1, 2, 3, 4, 5, 15, 7 } },
    { s_i16_95, "s_i16_95", 2, { 0, 1, 2, 3, 4, 5, 6, 2 } },
    { s_i16_96, "s_i16_96", 2, { 9, 1, 2, 3, 4, 5, 6, 7 } },
    { s_i16_97, "s_i16_97", 2, { 0, 6, 2, 3, 4, 5, 6, 7 } },
    { s_i16_98, "s_i16_98", 2, { 0, 1, 2, 3, 4, 4, 6, 7 } },
    { s_i16_99, "s_i16_99", 2, { 0, 1, 2, 3, 8, 5, 6, 7 } },
    { s_i16_100, "s_i16_100", 2, { 4, 1, 2, 3, 4, 5, 6, 7 } },
    { s_i32_0, "s_i32_0", 4, { 0, 0, 1, 1 } },
    { s_i32_1, "s_i32_1", 4, { 2, 2, 3, 3 } },
    { s_i32_2, "s_i32_2", 4, { 0, 2, 0, 2 } },
    { s_i32_3, "s_i32_3", 4, { 1, 3, 1, 3 } },
    { s_i32_4, "s_i32_4", 4, { 0, 0, 2, 2 } },
    { s_i32_5, "s_i32_5", 4, { 1, 1, 3, 3 } },
    { s_i32_6, "s_i32_6", 4, { 0, 1, 2, 3 } },
    { s_i32_7, "s_i32_7", 4, { 1, 2, 3, 0 } },
    { s_i32_8, "s_i32_8", 4, { 2, 3, 0, 1 } },
    { s_i32_9, "s_i32_9", 4, { 3, 0, 1, 2 } },
    { s_i32_10, "s_i32_10", 4, { 1, 0, 3, 2 } },
    { s_i32_11, "s_i32_11", 4, { 3, 2, 1, 0 } },
    { s_i32_12, "s_i32_12", 4, { 0, 4, 1, 5 } },
    { s_i32_13, "s_i32_13", 4, { 2, 6, 3, 7 } },
    { s_i32_14, "s_i32_14", 4, { 0, 2, 4, 6 } },
    { s_i32_15, "s_i32_15", 4, { 1, 3, 5, 7 } },
    { s_i32_16, "s_i32_16", 4, { 0, 4, 2, 6 } },
    { s_i32_17, "s_i32_17", 4, { 1, 5, 3, 7 } },
    { s_i32_18, "s_i32_18", 4, { 1, 2, 3, 4 } },
    { s_i32_19, "s_i32_19", 4, { 2, 3, 4, 5 } },
    { s_i32_20, "s_i32_20", 4, { 3, 4, 5, 6 } },
    { s_i32_21, "s_i32_21", 4, { 0, 5, 2, 7 } },
    { s_i32_22, "s_i32_22", 4, { 4, 0, 5, 1 } },
    { s_i32_23, "s_i32_23", 4, { 6, 2, 7, 3 } },
    { s_i32_24, "s_i32_24", 4, { 4, 6, 0, 2 } },
    { s_i32_25, "s_i32_25", 4, { 5, 7, 1, 3 } },
    { s_i32_26, "s_i32_26", 4, { 4, 0, 6, 2 } },
    { s_i32_27, "s_i32_27", 4, { 5, 1, 7, 3 } },
    { s_i32_28, "s_i32_28", 4, { 4, 5, 6, 7 } },
    { s_i32_29, "s_i32_29", 4, { 5, 6, 7, 0 } },
    { s_i32_30, "s_i32_30", 4, { 6, 7, 0, 1 } },
    { s_i32_31, "s_i32_31", 4, { 7, 0, 1, 2 } },
    { s_i32_32, "s_i32_32", 4, { 4, 1, 6, 3 } },
    { s_i32_33, "s_i32_33", 4, { 5, 4, 7, 6 } },
    { s_i32_34, "s_i32_34", 4, { 7, 6, 5, 4 } },
    { s_i32_35, "s_i32_35", 4, { 4, 4, 5, 5 } },
    { s_i32_36, "s_i32_36", 4, { 6, 6, 7, 7 } },
    { s_i32_37, "s_i32_37", 4, { 4, 6, 4, 6 } },
    { s_i32_38, "s_i32_38", 4, { 5, 7, 5, 7 } },
    { s_i32_39, "s_i32_39", 4, { 4, 4, 6, 6 } },
    { s_i32_40, "s_i32_40", 4, { 5, 5, 7, 7 } },
    { s_i32_41, "s_i32_41", 4, { 5, 6, 7, 4 } },
    { s_i32_42, "s_i32_42", 4, { 6, 7, 4, 5 } },
    { s_i32_43, "s_i32_43", 4, { 7, 4, 5, 6 } },
    { s_i32_44, "s_i32_44", 4, { 0, 0, 0, 0 } },
    { s_i32_45, "s_i32_45", 4, { 3, 3, 3, 3 } },
    { s_i32_46, "s_i32_46", 4, { 4, 4, 4, 4 } },
    { s_i32_47, "s_i32_47", 4, { 7, 7, 7, 7 } },
    { s_i32_48, "s_i32_48", 4, { 7, 0, 7, 4 } },
    { s_i32_49, "s_i32_49", 4, { 1, 3, 7, 4 } },
    { s_i32_50, "s_i32_50", 4, { 4, 7, 7, 7 } },
    { s_i32_51, "s_i32_51", 4, { 1, 3, 4, 1 } },
    { s_i32_52, "s_i32_52", 4, { 7, 0, 4, 7 } },
    { s_i32_53, "s_i32_53", 4, { 1, 7, 4, 6 } },
    { s_i32_54, "s_i32_54", 4, { 3, 3, 1, 1 } },
    { s_i32_55, "s_i32_55", 4, { 2, 4, 5, 2 } },
    { s_i32_56, "s_i32_56", 4, { 4, 1, 5, 3 } },
    { s_i32_57, "s_i32_57", 4, { 7, 7, 6, 0 } },
    { s_i32_58, "s_i32_58", 4, { 2, 0, 7, 7 } },
    { s_i32_59, "s_i32_59", 4, { 6, 4, 2, 6 } },
    { s_i32_60, "s_i32_60", 4, { 5, 6, 5, 1 } },
    { s_i32_61, "s_i32_61", 4, { 5, 0, 5, 5 } },
    { s_i32_62, "s_i32_62", 4, { 6, 1, 3, 0 } },
    { s_i32_63, "s_i32_63", 4, { 4, 4, 5, 1 } },
    { s_i32_64, "s_i32_64", 4, { 6, 6, 1, 5 } },
    { s_i32_65, "s_i32_65", 4, { 6, 4, 0, 4 } },
    { s_i32_66, "s_i32_66", 4, { 1, 0, 4, 2 } },
    { s_i32_67, "s_i32_67", 4, { 3, 4, 6, 5 } },
    { s_i32_68, "s_i32_68", 4, { 3, 5, 6, 0 } },
    { s_i32_69, "s_i32_69", 4, { 6, 3, 1, 0 } },
    { s_i32_70, "s_i32_70", 4, { 6, 7, 2, 4 } },
    { s_i32_71, "s_i32_71", 4, { 7, 0, 2, 2 } },
    { s_i32_72, "s_i32_72", 4, { 4, 4, 4, 6 } },
    { s_i32_73, "s_i32_73", 4, { 3, 4, 7, 6 } },
    { s_i32_74, "s_i32_74", 4, { 1, 2, 2, 1 } },
    { s_i32_75, "s_i32_75", 4, { 3, 7, 3, 7 } },
    { s_i32_76, "s_i32_76", 4, { 5, 7, 6, 2 } },
    { s_i32_77, "s_i32_77", 4, { 3, 3, 1, 2 } },
    { s_i32_78, "s_i32_78", 4, { 5, 1, 5, 3 } },
    { s_i32_79, "s_i32_79", 4, { 5, 4, 3, 0 } },
    { s_i32_80, "s_i32_80", 4, { 6, 6, 6, 3 } },
    { s_i32_81, "s_i32_81", 4, { 6, 4, 5, 0 } },
    { s_i32_82, "s_i32_82", 4, { 7, 4, 5, 2 } },
    { s_i32_83, "s_i32_83", 4, { 3, 1, 4, 3 } },
    { s_i32_84, "s_i32_84", 4, { 6, 6, 7, 6 } },
    { s_i32_85, "s_i32_85", 4, { 4, 0, 2, 0 } },
    { s_i32_86, "s_i32_86", 4, { 6, 7, 7, 0 } },
    { s_i32_87, "s_i32_87", 4, { 1, 6, 7, 7 } },
    { s_i32_88, "s_i32_88", 4, { 3, 1, 3, 2 } },
    { s_i32_89, "s_i32_89", 4, { 2, 1, 7, 1 } },
    { s_i32_90, "s_i32_90", 4, { 0, 0, 2, 3 } },
    { s_i32_91, "s_i32_91", 4, { 0, 4, 2, 4 } },
    { s_i32_92, "s_i32_92", 4, { 6, 1, 1, 1 } },
    { s_i32_93, "s_i32_93", 4, { 4, 3, 6, 4 } },
    { s_i32_94, "s_i32_94", 4, { 3, 0, 0, 4 } },
    { s_i32_95, "s_i32_95", 4, { 7, 4, 5, 3 } },
    { s_i32_96, "s_i32_96", 4, { 7, 3, 3, 0 } },
    { s_i32_97, "s_i32_97", 4, { 6, 4, 0, 0 } },
    { s_i32_98, "s_i32_98", 4, { 3, 7, 6, 1 } },
    { s_i32_99, "s_i32_99", 4, { 4, 3, 6, 5 } },
    { s_i32_100, "s_i32_100", 4, { 3, 7, 0, 5 } },
    { s_i32_101, "s_i32_101", 4, { 6, 5, 6, 3 } },
    { s_i32_102, "s_i32_102", 4, { 0, 4, 1, 3 } },
    { s_i32_103, "s_i32_103", 4, { 7, 3, 4, 3 } },
    { s_i32_104, "s_i32_104", 4, { 3, 7, 3, 4 } },
    { s_i32_105, "s_i32_105", 4, { 4, 1, 7, 2 } },
    { s_i32_106, "s_i32_106", 4, { 3, 7, 6, 0 } },
    { s_i32_107, "s_i32_107", 4, { 2, 6, 0, 3 } },
    { s_i32_108, "s_i32_108", 4, { 0, 2, 6, 0 } },
    { s_i32_109, "s_i32_109", 4, { 0, 2, 6, 7 } },
    { s_i32_110, "s_i32_110", 4, { 5, 1, 1, 2 } },
    { s_i32_111, "s_i32_111", 4, { 5, 3, 2, 7 } },
    { s_i32_112, "s_i32_112", 4, { 0, 4, 6, 5 } },
    { s_i32_113, "s_i32_113", 4, { 5, 7, 2, 1 } },
    { s_i32_114, "s_i32_114", 4, { 0, 1, 4, 1 } },
    { s_i32_115, "s_i32_115", 4, { 5, 6, 1, 3 } },
    { s_i32_116, "s_i32_116", 4, { 6, 5, 4, 6 } },
    { s_i32_117, "s_i32_117", 4, { 1, 0, 7, 3 } },
    { s_i32_118, "s_i32_118", 4, { 5, 7, 3, 5 } },
    { s_i32_119, "s_i32_119", 4, { 5, 7, 0, 6 } },
    { s_i32_120, "s_i32_120", 4, { 3, 6, 0, 6 } },
    { s_i32_121, "s_i32_121", 4, { 0, 7, 1, 0 } },
    { s_i32_122, "s_i32_122", 4, { 4, 3, 1, 5 } },
    { s_i32_123, "s_i32_123", 4, { 5, 4, 5, 0 } },
    { s_i32_124, "s_i32_124", 4, { 4, 5, 4, 4 } },
    { s_i32_125, "s_i32_125", 4, { 0, 1, 0, 3 } },
    { s_i32_126, "s_i32_126", 4, { 1, 7, 7, 6 } },
    { s_i32_127, "s_i32_127", 4, { 4, 6, 7, 2 } },
    { s_i32_128, "s_i32_128", 4, { 7, 2, 0, 4 } },
    { s_i32_129, "s_i32_129", 4, { 2, 3, 5, 5 } },
    { s_i32_130, "s_i32_130", 4, { 7, 5, 1, 3 } },
    { s_i32_131, "s_i32_131", 4, { 6, 2, 3, 6 } },
    { s_i32_132, "s_i32_132", 4, { 1, 0, 7, 5 } },
    { s_i32_133, "s_i32_133", 4, { 2, 6, 1, 1 } },
    { s_i32_134, "s_i32_134", 4, { 4, 1, 3, 1 } },
    { s_i32_135, "s_i32_135", 4, { 6, 7, 7, 2 } },
    { s_i32_136, "s_i32_136", 4, { 3, 2, 6, 7 } },
    { s_i32_137, "s_i32_137", 4, { 3, 1, 2, 3 } },
    { s_i32_138, "s_i32_138", 4, { 0, 1, 4, 3 } },
    { s_i32_139, "s_i32_139", 4, { 0, 1, 5, 3 } },
    { s_i32_140, "s_i32_140", 4, { 0, 4, 2, 3 } },
    { s_i32_141, "s_i32_141", 4, { 0, 7, 2, 3 } },
    { s_i32_142, "s_i32_142", 4, { 0, 2, 2, 3 } },
    { s_i32_143, "s_i32_143", 4, { 0, 3, 2, 3 } },
    { s_i64_0, "s_i64_0", 8, { 0, 0 } },
    { s_i64_1, "s_i64_1", 8, { 1, 1 } },
    { s_i64_2, "s_i64_2", 8, { 0, 1 } },
    { s_i64_3, "s_i64_3", 8, { 1, 0 } },
    { s_i64_4, "s_i64_4", 8, { 0, 2 } },
    { s_i64_5, "s_i64_5", 8, { 1, 3 } },
    { s_i64_6, "s_i64_6", 8, { 1, 2 } },
    { s_i64_7, "s_i64_7", 8, { 0, 3 } },
    { s_i64_8, "s_i64_8", 8, { 2, 0 } },
    { s_i64_9, "s_i64_9", 8, { 3, 1 } },
    { s_i64_10, "s_i64_10", 8, { 2, 3 } },
    { s_i64_11, "s_i64_11", 8, { 3, 0 } },
    { s_i64_12, "s_i64_12", 8, { 2, 1 } },
    { s_i64_13, "s_i64_13", 8, { 3, 2 } },
    { s_i64_14, "s_i64_14", 8, { 2, 2 } },
    { s_i64_15, "s_i64_15", 8, { 3, 3 } },
};
static const struct { fn f; const char *name; int b; uint64_t c; } mul[] = {
    { m_i8_0, "m_i8_0", 1, 0x1ull },
    { m_i8_1, "m_i8_1", 1, 0x2ull },
    { m_i8_2, "m_i8_2", 1, 0x5ull },
    { m_i8_3, "m_i8_3", 1, 0x7full },
    { m_i8_4, "m_i8_4", 1, 0xffffffffffffffffull },
    { m_i8_5, "m_i8_5", 1, 0x7ull },
    { m_i16_0, "m_i16_0", 2, 0x1ull },
    { m_i16_1, "m_i16_1", 2, 0x2ull },
    { m_i16_2, "m_i16_2", 2, 0x3ull },
    { m_i16_3, "m_i16_3", 2, 0x5ull },
    { m_i16_4, "m_i16_4", 2, 0x7ull },
    { m_i16_5, "m_i16_5", 2, 0xffffffffffffffffull },
    { m_i16_6, "m_i16_6", 2, 0xbull },
    { m_i16_7, "m_i16_7", 2, 0xffffffffffff8000ull },
    { m_i16_8, "m_i16_8", 2, 0x7fffull },
    { m_i16_9, "m_i16_9", 2, 0x4001ull },
    { m_i16_10, "m_i16_10", 2, 0xfffffffffffffffbull },
    { m_i32_0, "m_i32_0", 4, 0x1ull },
    { m_i32_1, "m_i32_1", 4, 0x2ull },
    { m_i32_2, "m_i32_2", 4, 0x3ull },
    { m_i32_3, "m_i32_3", 4, 0x5ull },
    { m_i32_4, "m_i32_4", 4, 0x7ull },
    { m_i32_5, "m_i32_5", 4, 0xffffffffffffffffull },
    { m_i32_6, "m_i32_6", 4, 0xbull },
    { m_i32_7, "m_i32_7", 4, 0xffffffff80000000ull },
    { m_i32_8, "m_i32_8", 4, 0x7fffffffull },
    { m_i32_9, "m_i32_9", 4, 0x40000001ull },
    { m_i32_10, "m_i32_10", 4, 0xfffffffffffffffbull },
    { m_i64_0, "m_i64_0", 8, 0x1ull },
    { m_i64_1, "m_i64_1", 8, 0x2ull },
    { m_i64_2, "m_i64_2", 8, 0x3ull },
    { m_i64_3, "m_i64_3", 8, 0x5ull },
    { m_i64_4, "m_i64_4", 8, 0x7ull },
    { m_i64_5, "m_i64_5", 8, 0xffffffffffffffffull },
    { m_i64_6, "m_i64_6", 8, 0xbull },
    { m_i64_7, "m_i64_7", 8, 0x8000000000000000ull },
    { m_i64_8, "m_i64_8", 8, 0x7fffffffffffffffull },
    { m_i64_9, "m_i64_9", 8, 0x4000000000000001ull },
    { m_i64_10, "m_i64_10", 8, 0xfffffffffffffffbull },
};
static const struct { fn f; const char *name; int b, cc, mode; } sel[] = {
    { x_i8_slt_0, "x_i8_slt_0", 1, 0, 0 },
    { x_i8_slt_1, "x_i8_slt_1", 1, 0, 1 },
    { x_i8_sge_0, "x_i8_sge_0", 1, 1, 0 },
    { x_i8_sge_1, "x_i8_sge_1", 1, 1, 1 },
    { x_i8_ugt_0, "x_i8_ugt_0", 1, 2, 0 },
    { x_i8_ugt_1, "x_i8_ugt_1", 1, 2, 1 },
    { x_i8_ule_0, "x_i8_ule_0", 1, 3, 0 },
    { x_i8_ule_1, "x_i8_ule_1", 1, 3, 1 },
    { x_i16_slt_0, "x_i16_slt_0", 2, 0, 0 },
    { x_i16_slt_1, "x_i16_slt_1", 2, 0, 1 },
    { x_i16_sge_0, "x_i16_sge_0", 2, 1, 0 },
    { x_i16_sge_1, "x_i16_sge_1", 2, 1, 1 },
    { x_i16_ugt_0, "x_i16_ugt_0", 2, 2, 0 },
    { x_i16_ugt_1, "x_i16_ugt_1", 2, 2, 1 },
    { x_i16_ule_0, "x_i16_ule_0", 2, 3, 0 },
    { x_i16_ule_1, "x_i16_ule_1", 2, 3, 1 },
    { x_i32_slt_0, "x_i32_slt_0", 4, 0, 0 },
    { x_i32_slt_1, "x_i32_slt_1", 4, 0, 1 },
    { x_i32_sge_0, "x_i32_sge_0", 4, 1, 0 },
    { x_i32_sge_1, "x_i32_sge_1", 4, 1, 1 },
    { x_i32_ugt_0, "x_i32_ugt_0", 4, 2, 0 },
    { x_i32_ugt_1, "x_i32_ugt_1", 4, 2, 1 },
    { x_i32_ule_0, "x_i32_ule_0", 4, 3, 0 },
    { x_i32_ule_1, "x_i32_ule_1", 4, 3, 1 },
    { x_i64_slt_0, "x_i64_slt_0", 8, 0, 0 },
    { x_i64_slt_1, "x_i64_slt_1", 8, 0, 1 },
    { x_i64_sge_0, "x_i64_sge_0", 8, 1, 0 },
    { x_i64_sge_1, "x_i64_sge_1", 8, 1, 1 },
    { x_i64_ugt_0, "x_i64_ugt_0", 8, 2, 0 },
    { x_i64_ugt_1, "x_i64_ugt_1", 8, 2, 1 },
    { x_i64_ule_0, "x_i64_ule_0", 8, 3, 0 },
    { x_i64_ule_1, "x_i64_ule_1", 8, 3, 1 },
};

int main(void) {
    unsigned char x[16], y[16], o[64], w[64];
    for (int i = 0; i < 16; i++) { x[i] = (unsigned char)(0x10 + i); y[i] = (unsigned char)(0x80 + i); }
    for (size_t k = 0; k < sizeof shuf / sizeof *shuf; k++) {
        int b = shuf[k].b, n = 16 / b;
        for (int i = 0; i < n; i++) { int m = shuf[k].m[i]; memcpy(w + i * b, (m < n ? x : y) + (m % n) * b, (size_t)b); }
        memcpy(w + 16, x, 16); memcpy(w + 32, y, 16); memset(o, 0xa5, sizeof o);
        shuf[k].f(x, y, o);
        expect(shuf[k].name, o, w, 48);
    }
    for (int r = 0; r < 60; r++) {
        for (int i = 0; i < 16; i++) { x[i] = (unsigned char)rnd(); y[i] = (unsigned char)rnd(); }
        if (r % 3 == 0) memcpy(y + 8, x + 8, 8);
        for (size_t k = 0; k < sizeof mul / sizeof *mul; k++) {
            int b = mul[k].b;
            for (int i = 0; i < 16; i += b) put(w + i, b, get(x + i, b) * mul[k].c);
            memcpy(w + 16, x, 16); mul[k].f(x, y, o);
            expect(mul[k].name, o, w, 32);
        }
        for (size_t k = 0; k < sizeof sel / sizeof *sel; k++) {
            int b = sel[k].b;
            for (int i = 0; i < 16; i += b) {
                uint64_t p = get(x + i, b), q = get(y + i, b), s = 1ull << (8 * b - 1), a, d;
                int m = sel[k].cc == 0 ? (p ^ s) < (q ^ s) : sel[k].cc == 1 ? (p ^ s) >= (q ^ s) : sel[k].cc == 2 ? p > q : p <= q;
                a = m ? q : p; d = m ? p : q;
                put(w + i, b, a); put(w + 16 + i, b, d); put(w + 32 + i, b, sel[k].mode ? (m ? a ^ q : p) : a - d);
            }
            sel[k].f(x, y, o);
            expect(sel[k].name, o, w, 48);
        }
        for (int b = 4; b <= 8; b += 4) {
            memcpy(w, x, (size_t)b); w[b - 1] = (unsigned char)((x[b - 1] & 0x7f) | (y[b - 1] & 0x80));
            memcpy(w + b, y, (size_t)b); w[2 * b - 1] = (unsigned char)((y[b - 1] & 0x7f) | (x[b - 1] & 0x80));
            (b == 4 ? cs_f32 : cs_f64)(x, y, o);
            int nan = b == 4 ? ((get(x, 4) & 0x7fffffffu) > 0x7f800000u || (get(y, 4) & 0x7fffffffu) > 0x7f800000u)
                             : ((get(x, 8) << 1) > 0xffe0000000000000ull || (get(y, 8) << 1) > 0xffe0000000000000ull);
            if (!nan) expect("fcopysign", o, w, 2 * b);
        }
    }
    printf("vec_perm: %ld checks, %ld failures\n", checks, fails);
    return fails != 0;
}
