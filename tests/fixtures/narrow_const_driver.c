/* Reference functions and checks of narrow_const.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
int64_t na_0(const void *, void *, intptr_t);
static int64_t ref_na_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u64 v9 = (u64)(LD(u64, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u8 v16 = (u8)((u64)v15 + (u64)v3);
    u8 v17 = (u8)((u64)v12 | (u64)0x0ull);
    u64 v18 = (u64)(v17);
    u8 v19 = (u8)((u64)v3 ^ (u64)0x10ull);
    u64 v20 = (u64)((u64)v9 & (u64)0xffffffffffff8000ull);
    u8 v21 = (u8)((u64)v12 + (u64)0x8ull);
    u8 v22 = (u8)((u64)v21 & (u64)0xffull);
    u8 v23 = (u8)((u64)v22 | (u64)v22);
    ST(u64, d, 11, 0x80000000ull);
    ST(u8, d, 18, v16);
    u32 v29 = (u32)(v20);
    u16 v30 = (u16)((int16_t)(int8_t)v17);
    u8 v31 = (u8)((u64)v22 - (u64)v21);
    u8 v32 = (u8)((u64)v19 * (u64)0x7full);
    u32 v33 = (u32)((u64)v29 ^ (u64)0xffull);
    u8 v34 = (u8)((u64)v21 & (u64)0x2ull);
    u16 v35 = (u16)((u64)v30 & (u64)0xffull);
    u32 v36 = (u32)((u64)v33 & (u64)0xffull);
    u32 v37 = (u32)((u64)v29 | (u64)0x61ull);
    u8 v38 = (u8)((u64)v32 | (u64)0x0ull);
    u32 v39 = (u32)((u64)v37 | (u64)0xfffffffeull);
    ST(u32, d, n + 8, v39);
    int c42 = (u32)v37 >= (u32)v33;
    u32 r46; if (c42) {
    u8 v47 = (u8)((u64)v38 * (u64)0x61ull);
    u8 v48 = (u8)((u64)v38 ^ (u64)0x7full);
    r46 = v33; } else {
    int c49 = (int32_t)v39 <= (int32_t)0xffffffffull;
    u32 v50 = (u32)(c49 ? v37 : v33);
    r46 = v36; }
    u16 v51 = (u16)(v33);
    ST(u8, d, n + 0, 0xffull);
    int c55 = (u32)v33 > (u32)0xffffff80ull;
    u16 r59; if (c55) {
    ST(u64, d, 3, 0xffull);
    u8 v63 = (u8)(v37);
    r59 = v35; } else {
    r59 = v51; }
    u8 t64 = (u8)v51;
    ST(u8, d, 0, t64);
    ST(u8, d, 16, t64);
    int c69 = (int16_t)v35 < (int16_t)0x4ull;
    u32 r73; if (c69) {
    ST(u32, d, 20, 0xcfbf3360ull);
    int c77 = (int32_t)v37 <= (int32_t)0x8ull;
    u32 v78 = (u32)(c77);
    r73 = v36; } else {
    u64 v79 = (u64)((int64_t)(int32_t)v37);
    r73 = v39; }
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int8_t)v34);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v35);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v36);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v37);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int8_t)v38);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int32_t)v39);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int32_t)r46);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)v51);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int16_t)r59);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(r73);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_1(const void *, void *, intptr_t);
static int64_t ref_na_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u64 v16 = (u64)((u64)v12 * (u64)v6);
    u16 v17 = (u16)(v6);
    ST(u16, d, n + 2, v9);
    int c20 = (int64_t)v12 >= (int64_t)0xffffffffffffffffull;
    u64 r24; if (c20) {
    u8 v25 = (u8)((u64)v15 | (u64)v15);
    r24 = v16; } else {
    u8 t26 = (u8)v9;
    ST(u8, d, 17, t26);
    ST(u8, d, n + 0, t26);
    r24 = v16; }
    u8 t31 = (u8)v9;
    ST(u8, d, 6, t31);
    u64 v34 = (u64)((u64)v12 * (u64)0xffffffffffffff7full);
    int c35 = (int16_t)v3 > (int16_t)0x8000ull;
    u64 v36 = (u64)(c35 ? v34 : v34);
    u64 v37 = (u64)((u64)v12 ^ (u64)0x8000000000000000ull);
    u16 v38 = (u16)((u64)v9 * (u64)v3);
    u8 v39 = (u8)((u64)v15 ^ (u64)0xffull);
    ST(u64, d, n + 3, 0x8ull);
    u64 v43 = (u64)((u64)v16 ^ (u64)0x2ull);
    u32 v44 = (u32)(v43);
    u16 v45 = (u16)(v37);
    u64 v46 = (u64)((int64_t)(int32_t)v44);
    int c47 = (int16_t)v38 >= (int16_t)v3;
    u32 r51; if (c47) {
    u16 v52 = (u16)((u64)v38 | (u64)0x61ull);
    ST(u16, d, n + 22, v38);
    r51 = v44; } else {
    r51 = v44; }
    int c55 = (u64)v46 >= (u64)0x100ull;
    int c56 = c35 & c55;
    u32 v57 = (u32)(c56);
    u8 v58 = (u8)(v46);
    u8 v59 = (u8)((u64)v39 & (u64)0x0ull);
    u32 v60 = (u32)(v39);
    u8 t61 = (u8)v60;
    ST(u8, d, n + 7, t61);
    u32 v64 = (u32)((u64)r51 & (u64)0x4ull);
    u64 v65 = (u64)((u64)v46 * (u64)0x30ull);
    u32 v66 = (u32)(v65);
    ST(u32, d, 2, 0x80000000ull);
    u32 v70 = (u32)((u64)r51 & (u64)v66);
    u32 v71 = (u32)((u64)v60 + (u64)0x2ull);
    u8 v72 = (u8)((u64)v58 | (u64)0x0ull);
    u32 v73 = (u32)(v65);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int8_t)v58);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v59);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int32_t)v60);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int32_t)v64);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v65;
    u64 e5 = (u64)((int64_t)(int32_t)v66);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int32_t)v70);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int32_t)v71);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int8_t)v72);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int32_t)v73);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_2(const void *, void *, intptr_t);
static int64_t ref_na_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u32 v9 = (u32)(LD(u32, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u16 v16 = (u16)((u64)v3 & (u64)0xffffull);
    u64 v17 = (u64)(v6);
    int c18 = (int16_t)v3 <= (int16_t)0xff80ull;
    u8 r22; if (c18) {
    u16 v23 = (u16)((u64)v6 & (u64)0x0ull);
    u16 t24 = (u16)v9;
    ST(u16, d, n + 1, t24);
    u8 v27 = (u8)((u64)v15 | (u64)0x0ull);
    r22 = v27; } else {
    u8 t28 = (u8)v9;
    ST(u8, d, 9, t28);
    ST(u8, d, 5, t28);
    u16 v33 = (u16)(v9);
    r22 = v15; }
    int c34 = (u16)v16 >= (u16)v6;
    u64 r38; if (c34) {
    u64 v39 = (u64)((u64)v17 + (u64)0x8ull);
    r38 = v12; } else {
    ST(u16, d, n + 8, v6);
    u16 v42 = (u16)((u64)v3 | (u64)0xffffull);
    r38 = v12; }
    u64 v43 = (u64)((u64)r38 * (u64)r38);
    int c44 = (int8_t)r22 > (int8_t)0xfeull;
    int c45 = c44 ^ c44;
    u64 v46 = (u64)(c45 ? v12 : v43);
    u8 t47 = (u8)v46;
    ST(u8, d, n + 16, t47);
    ST(u8, d, n + 0, t47);
    ST(u16, d, 2, 0xffffull);
    u64 v55 = (u64)((u64)v12 | (u64)v46);
    u64 v56 = (u64)((u64)v12 & (u64)0x30ull);
    u16 v57 = (u16)((u64)v16 & (u64)v16);
    u16 v58 = (u16)((u64)v57 + (u64)v57);
    u8 v59 = (u8)((u64)r22 * (u64)0x80ull);
    u16 v60 = (u16)((u64)v58 | (u64)v3);
    u8 v61 = (u8)(v56);
    ST(u16, d, n + 2, 0x30ull);
    u64 z0 = 7;
    u64 g0 = (z0 * 31) ^ r38;
    u64 g1 = (g0 * 31) ^ v43;
    u64 g2 = (g1 * 31) ^ v46;
    u64 g3 = (g2 * 31) ^ v55;
    u64 g4 = (g3 * 31) ^ v56;
    u64 e5 = (u64)(v57);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v58);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v59);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int16_t)v60);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int8_t)v61);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_3(const void *, void *, intptr_t);
static int64_t ref_na_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u32 v16 = (u32)(v15);
    u64 v17 = (u64)(v3);
    int c18 = (u64)v12 < (u64)v6;
    u64 r22; if (c18) {
    u8 v23 = (u8)(v6);
    r22 = v17; } else {
    r22 = v6; }
    int c24 = (u8)v9 != (u8)0x30ull;
    u64 r28; if (c24) {
    u16 v29 = (u16)(r22);
    r28 = v6; } else {
    r28 = v6; }
    int c30 = (int64_t)r22 <= (int64_t)0x80ull;
    u64 r34; if (c30) {
    int c35 = (int16_t)v3 > (int16_t)0x7full;
    u32 v36 = (u32)(c35);
    r34 = v12; } else {
    u8 v37 = (u8)((u64)v15 & (u64)0x80ull);
    r34 = r28; }
    u64 v38 = (u64)((u64)r22 * (u64)0xffffffffffffffffull);
    u64 v39 = (u64)((u64)v17 & (u64)v12);
    int c40 = (u64)r34 == (u64)0x5f93d180c5ef5cfbull;
    u64 r44; if (c40) {
    u32 v45 = (u32)(v39);
    u32 v46 = (u32)((u64)v16 + (u64)v45);
    u32 v47 = (u32)(r22);
    r44 = r28; } else {
    u64 v48 = (u64)((u64)v39 - (u64)0x61ull);
    r44 = r28; }
    u64 v49 = (u64)((u64)r28 | (u64)0x8000ull);
    u8 t50 = (u8)v17;
    ST(u8, d, 5, t50);
    ST(u8, d, n + 16, t50);
    u16 v55 = (u16)(r28);
    int c56 = (int64_t)v49 <= (int64_t)r22;
    int c57 = c24 | c56;
    u16 v58 = (u16)(c57 ? v55 : v55);
    u64 v59 = (u64)((u64)v38 + (u64)v38);
    u8 v60 = (u8)(v59);
    u16 v61 = (u16)((u64)v55 * (u64)0x8000ull);
    int c62 = (u64)r44 == (u64)0x8ull;
    u64 r66; if (c62) {
    u32 v67 = (u32)((int32_t)(int8_t)v60);
    r66 = v39; } else {
    r66 = v38; }
    u64 v68 = (u64)(v61);
    u64 v69 = (u64)((u64)v68 * (u64)0x3f9b6bb272ee6a2eull);
    u16 v70 = (u16)((u64)v58 - (u64)0xffffull);
    int c71 = (u64)v69 > (u64)0x59865a0a1fb43bull;
    u64 r75; if (c71) {
    int c76 = (u16)v61 <= (u16)0xffffull;
    u16 v77 = (u16)(c76 ? v58 : v61);
    ST(u16, d, 12, 0xffffull);
    u16 v81 = (u16)((u64)v77 & (u64)v58);
    r75 = v68; } else {
    int c82 = (int8_t)v60 >= (int8_t)0x10ull;
    int c83 = c62 ^ c82;
    u16 v84 = (u16)(c83 ? v61 : v58);
    u8 v85 = (u8)(v69);
    r75 = v68; }
    u64 v86 = (u64)((u64)v69 & (u64)0x7full);
    u16 t87 = (u16)v69;
    ST(u16, d, n + 0, t87);
    u8 t90 = (u8)v86;
    ST(u8, d, n + 15, t90);
    u64 v93 = (u64)((u64)r66 - (u64)0x61ull);
    u64 v94 = (u64)((u64)v86 ^ (u64)0xffffffffffffff7full);
    int c95 = (u16)v61 != (u16)v70;
    int c96 = c18 ^ c95;
    u64 v97 = (u64)(c96 ? v68 : v93);
    u64 v98 = (u64)((u64)v93 | (u64)v59);
    u8 t99 = (u8)v69;
    ST(u8, d, 6, t99);
    int c102 = (u64)v97 < (u64)0x80ull;
    u64 r106; if (c102) {
    u64 v107 = (u64)((u64)v69 & (u64)0xffffffffffffffffull);
    r106 = v93; } else {
    u64 v108 = (u64)((u64)v86 * (u64)v17);
    r106 = v69; }
    u64 z0 = 7;
    u64 g0 = (z0 * 31) ^ v68;
    u64 g1 = (g0 * 31) ^ v69;
    u64 e2 = (u64)(v70);
    u64 g2 = (g1 * 31) ^ e2;
    u64 g3 = (g2 * 31) ^ r75;
    u64 g4 = (g3 * 31) ^ v86;
    u64 g5 = (g4 * 31) ^ v93;
    u64 g6 = (g5 * 31) ^ v94;
    u64 g7 = (g6 * 31) ^ v97;
    u64 g8 = (g7 * 31) ^ v98;
    u64 g9 = (g8 * 31) ^ r106;
    return (int64_t)g9;
}
int64_t na_4(const void *, void *, intptr_t);
static int64_t ref_na_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u32 v6 = (u32)(LD(u32, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u8 v16 = (u8)((u64)v12 - (u64)v12);
    u16 v17 = (u16)((u64)v3 | (u64)0x1ull);
    u8 v18 = (u8)((u64)v16 + (u64)v16);
    u8 v19 = (u8)((u64)v16 ^ (u64)0x0ull);
    u8 t20 = (u8)v15;
    ST(u8, d, n + 23, t20);
    int c23 = (u32)v6 < (u32)0x10ull;
    u32 v24 = (u32)(c23 ? v6 : v6);
    int c25 = (int8_t)v18 < (int8_t)0x0ull;
    u8 r29; if (c25) {
    u8 v30 = (u8)((u64)v16 * (u64)0xffull);
    r29 = v16; } else {
    int c31 = (int8_t)v19 > (int8_t)0x2ull;
    u32 v32 = (u32)(c31);
    r29 = v16; }
    u32 v33 = (u32)((int32_t)(int16_t)v9);
    u32 v34 = (u32)((u64)v24 + (u64)v24);
    u32 v35 = (u32)((u64)v33 & (u64)v24);
    u32 v36 = (u32)((u64)v33 | (u64)0x10ull);
    ST(u8, d, 9, r29);
    u8 v39 = (u8)((u64)r29 & (u64)0x10ull);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int16_t)v17);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int8_t)v18);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int8_t)v19);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v24);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int8_t)r29);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int32_t)v33);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int32_t)v34);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int32_t)v35);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v36);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v39);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_5(const void *, void *, intptr_t);
static int64_t ref_na_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v3 = (u64)(LD(u64, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    int c16 = (int16_t)v6 >= (int16_t)0x80ull;
    u32 v17 = (u32)(c16);
    u64 v18 = (u64)((u64)v3 - (u64)0x8ull);
    int c19 = (u8)v9 == (u8)0xffull;
    u8 r23; if (c19) {
    u8 v24 = (u8)((u64)v15 & (u64)0x1ull);
    r23 = v15; } else {
    u16 v25 = (u16)((u64)v6 & (u64)0xffffull);
    r23 = v9; }
    ST(u32, d, n + 13, v17);
    u8 v28 = (u8)((u64)v15 + (u64)0x0ull);
    ST(u8, d, 13, 0x0ull);
    ST(u8, d, 20, 0x30ull);
    u64 v35 = (u64)(v15);
    int c36 = (u32)v17 != (u32)0x80ull;
    u8 r40; if (c36) {
    int c41 = (u64)v18 >= (u64)0x0ull;
    u8 v42 = (u8)(c41 ? v12 : v9);
    r40 = r23; } else {
    int c43 = (u8)v28 <= (u8)v9;
    u8 v44 = (u8)(c43 ? r23 : v28);
    r40 = v44; }
    u32 v45 = (u32)(v15);
    ST(u8, d, 3, 0xc0ull);
    ST(u64, d, 9, v18);
    int c51 = (int8_t)r40 > (int8_t)r23;
    u8 r55; if (c51) {
    int c56 = (u32)v17 >= (u32)0x8ull;
    u32 v57 = (u32)(c56);
    u32 v58 = (u32)((u64)v57 - (u64)0xfffffffeull);
    u8 v59 = (u8)((u64)v28 + (u64)r40);
    r55 = r23; } else {
    int c60 = (int8_t)v15 <= (int8_t)0xffull;
    u64 v61 = (u64)(c60 ? v35 : v18);
    u16 v62 = (u16)(v35);
    r55 = r40; }
    u16 v63 = (u16)((int16_t)(int8_t)v15);
    u32 v64 = (u32)((int32_t)(int8_t)v28);
    ST(u16, d, n + 5, v63);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int32_t)v17);
    u64 g0 = (z0 * 31) ^ e0;
    u64 g1 = (g0 * 31) ^ v18;
    u64 e2 = (u64)((int64_t)(int8_t)r23);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int8_t)v28);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v35;
    u64 e5 = (u64)((int64_t)(int8_t)r40);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v45);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(r55);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v63);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int32_t)v64);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_6(const void *, void *, intptr_t);
static int64_t ref_na_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u32 v15 = (u32)(LD(u32, a, n + 4));
    u32 v16 = (u32)((u64)v15 | (u64)0xfffffffeull);
    u8 v17 = (u8)((u64)v3 ^ (u64)v3);
    u64 v18 = (u64)((u64)v12 & (u64)v6);
    u8 t19 = (u8)v12;
    ST(u8, d, n + 19, t19);
    u32 v22 = (u32)((u64)v15 * (u64)0x7fffull);
    int c23 = (u64)v18 >= (u64)0x10ull;
    u32 r27; if (c23) {
    u8 v28 = (u8)((u64)v17 - (u64)0x0ull);
    r27 = v16; } else {
    u32 v29 = (u32)((u64)v15 + (u64)v15);
    r27 = v22; }
    int c30 = (u32)v22 == (u32)0xffffffffull;
    u32 r34; if (c30) {
    ST(u32, d, n + 12, v16);
    ST(u32, d, n + 10, 0x10ull);
    u64 v40 = (u64)((u64)v6 & (u64)v12);
    r34 = v22; } else {
    int c41 = (u8)v17 < (u8)0xfeull;
    int c42 = c41 | c41;
    u32 v43 = (u32)(c42);
    r34 = v15; }
    u32 v44 = (u32)((u64)v16 ^ (u64)0x1ull);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int16_t)v9);
    u64 g0 = (z0 * 31) ^ e0;
    u64 g1 = (g0 * 31) ^ v12;
    u64 e2 = (u64)((int64_t)(int32_t)v15);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int32_t)v16);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int8_t)v17);
    u64 g4 = (g3 * 31) ^ e4;
    u64 g5 = (g4 * 31) ^ v18;
    u64 e6 = (u64)((int64_t)(int32_t)v22);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(r27);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(r34);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int32_t)v44);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_7(const void *, void *, intptr_t);
static int64_t ref_na_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u64 v15 = (u64)(LD(u64, a, n + 4));
    u64 v16 = (u64)(v3);
    u16 v17 = (u16)(v9);
    int c18 = (u8)v9 != (u8)0xffull;
    u32 v19 = (u32)(c18);
    u8 v20 = (u8)((u64)v3 + (u64)0x80ull);
    u8 v21 = (u8)((u64)v9 + (u64)v3);
    u8 v22 = (u8)((u64)v21 & (u64)v6);
    u64 v23 = (u64)((int64_t)(int8_t)v22);
    u64 z0 = 7;
    u64 e0 = (u64)(v9);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int8_t)v12);
    u64 g1 = (g0 * 31) ^ e1;
    u64 g2 = (g1 * 31) ^ v15;
    u64 g3 = (g2 * 31) ^ v16;
    u64 e4 = (u64)(v17);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v19);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int8_t)v20);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v21);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v22);
    u64 g8 = (g7 * 31) ^ e8;
    u64 g9 = (g8 * 31) ^ v23;
    return (int64_t)g9;
}
int64_t na_8(const void *, void *, intptr_t);
static int64_t ref_na_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v3 = (u64)(LD(u64, a, n + 0));
    u32 v6 = (u32)(LD(u32, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    int c16 = (int64_t)v3 >= (int64_t)0xffffffffffffffffull;
    u8 v17 = (u8)(c16 ? v9 : v9);
    u8 v18 = (u8)((u64)v17 & (u64)v17);
    u64 v19 = (u64)((int64_t)(int8_t)v18);
    u16 v20 = (u16)((u64)v12 + (u64)v12);
    u16 v21 = (u16)((u64)v12 * (u64)v12);
    u64 v22 = (u64)((u64)v19 & (u64)0x7fffffffull);
    int c23 = (int64_t)v22 >= (int64_t)0x0ull;
    u8 r27; if (c23) {
    u8 v28 = (u8)((u64)v18 * (u64)0x0ull);
    u8 v29 = (u8)((u64)v17 - (u64)0xffull);
    r27 = v28; } else {
    r27 = v18; }
    u16 v30 = (u16)((u64)v12 - (u64)0x1ull);
    u8 t31 = (u8)v15;
    ST(u8, d, 11, t31);
    ST(u8, d, n + 17, t31);
    u64 v36 = (u64)((u64)v22 + (u64)0x1ull);
    u8 v37 = (u8)((u64)v18 * (u64)v18);
    u8 v38 = (u8)(v20);
    ST(u64, d, 9, v22);
    u16 v41 = (u16)(v19);
    u16 v42 = (u16)((u64)v30 + (u64)v20);
    int c43 = (int16_t)v42 >= (int16_t)0xffffull;
    int c44 = c23 & c43;
    u32 v45 = (u32)(c44);
    u16 v46 = (u16)((u64)v42 & (u64)0x8ull);
    u8 t47 = (u8)v30;
    ST(u8, d, 13, t47);
    u8 v50 = (u8)((u64)r27 + (u64)0x0ull);
    int c51 = (u16)v42 == (u16)v15;
    u16 r55; if (c51) {
    u8 v56 = (u8)((u64)v37 + (u64)v50);
    u8 v57 = (u8)((u64)v56 * (u64)0x80ull);
    u8 v58 = (u8)((u64)v50 & (u64)0xffull);
    r55 = v41; } else {
    u16 v59 = (u16)((u64)v41 | (u64)v20);
    r55 = v59; }
    int c60 = (int16_t)v41 >= (int16_t)v12;
    u32 r64; if (c60) {
    u8 v65 = (u8)((u64)v50 & (u64)0x4ull);
    u64 v66 = (u64)(v45);
    u32 v67 = (u32)((u64)v45 ^ (u64)0x80000000ull);
    r64 = v45; } else {
    u16 v68 = (u16)((u64)v41 & (u64)0x80ull);
    u16 v69 = (u16)((u64)v46 - (u64)0xffffull);
    r64 = v45; }
    u8 v70 = (u8)((u64)v38 - (u64)0xfeull);
    ST(u16, d, 13, v46);
    u16 v73 = (u16)((u64)v41 & (u64)0xffull);
    u32 v74 = (u32)((u64)r64 * (u64)r64);
    u16 v75 = (u16)((u64)r55 | (u64)0xffffull);
    u64 z0 = 7;
    u64 e0 = (u64)(v42);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int32_t)v45);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int16_t)v46);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v50);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(r55);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(r64);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v70);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v73);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v74);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v75);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_9(const void *, void *, intptr_t);
static int64_t ref_na_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v3 = (u64)(LD(u64, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u64 v9 = (u64)(LD(u64, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u64 v16 = (u64)((u64)v3 | (u64)0x80000000ull);
    u16 t17 = (u16)v9;
    ST(u16, d, 14, t17);
    int c20 = (u16)v15 <= (u16)0xffffull;
    u32 v21 = (u32)(c20);
    u16 v22 = (u16)(v12);
    ST(u16, d, n + 22, 0x8ull);
    u64 v26 = (u64)(v6);
    u16 v27 = (u16)((u64)v22 ^ (u64)0x80ull);
    ST(u64, d, n + 23, 0xffffffff80000000ull);
    u16 v31 = (u16)((u64)v27 * (u64)v27);
    int c32 = (u16)v22 < (u16)v27;
    u64 r36; if (c32) {
    u64 v37 = (u64)((u64)v26 & (u64)0x30ull);
    r36 = v16; } else {
    r36 = v16; }
    u8 t38 = (u8)r36;
    ST(u8, d, 14, t38);
    u16 v41 = (u16)((u64)v15 * (u64)v22);
    u64 v42 = (u64)(v41);
    int c43 = (int16_t)v31 <= (int16_t)0x8000ull;
    u64 r47; if (c43) {
    u64 v48 = (u64)((u64)v26 & (u64)v42);
    u16 v49 = (u16)((u64)v41 & (u64)0xb0ull);
    r47 = v42; } else {
    u16 v50 = (u16)((u64)v27 & (u64)0xffffull);
    r47 = v42; }
    u64 v51 = (u64)((u64)r36 - (u64)r47);
    u32 v52 = (u32)(v26);
    u64 z0 = 7;
    u64 e0 = (u64)(v22);
    u64 g0 = (z0 * 31) ^ e0;
    u64 g1 = (g0 * 31) ^ v26;
    u64 e2 = (u64)(v27);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int16_t)v31);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ r36;
    u64 e5 = (u64)(v41);
    u64 g5 = (g4 * 31) ^ e5;
    u64 g6 = (g5 * 31) ^ v42;
    u64 g7 = (g6 * 31) ^ r47;
    u64 g8 = (g7 * 31) ^ v51;
    u64 e9 = (u64)(v52);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_10(const void *, void *, intptr_t);
static int64_t ref_na_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v3 = (u64)(LD(u64, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u64 v15 = (u64)(LD(u64, a, n + 4));
    u64 v16 = (u64)((u64)v3 ^ (u64)0x8000000000000000ull);
    u16 v17 = (u16)((int16_t)(int8_t)v6);
    ST(u8, d, n + 19, v6);
    ST(u8, d, n + 21, 0x8cull);
    u64 v23 = (u64)((u64)v16 - (u64)0xffull);
    ST(u32, d, 13, 0x100ull);
    u16 v27 = (u16)(v3);
    u64 v28 = (u64)(v9);
    u32 v29 = (u32)(v28);
    int c30 = (u8)v9 <= (u8)0x0ull;
    u32 v31 = (u32)(c30);
    int c32 = (int16_t)v27 <= (int16_t)0x0ull;
    int c33 = c32 ^ c32;
    u8 v34 = (u8)(c33 ? v12 : v12);
    u8 t35 = (u8)v28;
    ST(u8, d, 15, t35);
    ST(u8, d, 4, t35);
    u8 t40 = (u8)v17;
    ST(u8, d, 21, t40);
    u64 v43 = (u64)((int64_t)(int8_t)v34);
    u64 z0 = 7;
    u64 g0 = (z0 * 31) ^ v15;
    u64 g1 = (g0 * 31) ^ v16;
    u64 e2 = (u64)((int64_t)(int16_t)v17);
    u64 g2 = (g1 * 31) ^ e2;
    u64 g3 = (g2 * 31) ^ v23;
    u64 e4 = (u64)((int64_t)(int16_t)v27);
    u64 g4 = (g3 * 31) ^ e4;
    u64 g5 = (g4 * 31) ^ v28;
    u64 e6 = (u64)((int64_t)(int32_t)v29);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v31);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v34);
    u64 g8 = (g7 * 31) ^ e8;
    u64 g9 = (g8 * 31) ^ v43;
    return (int64_t)g9;
}
int64_t na_11(const void *, void *, intptr_t);
static int64_t ref_na_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u32 v15 = (u32)(LD(u32, a, n + 4));
    int c16 = (u16)v9 >= (u16)0xffffull;
    u16 v17 = (u16)(c16 ? v9 : v9);
    u16 v18 = (u16)((u64)v17 + (u64)v3);
    u16 v19 = (u16)(v15);
    ST(u8, d, 12, 0x1ull);
    u16 v23 = (u16)((u64)v19 ^ (u64)v3);
    ST(u16, d, 19, v23);
    u16 v26 = (u16)((u64)v6 - (u64)0xffull);
    u8 t27 = (u8)v12;
    ST(u8, d, n + 5, t27);
    ST(u8, d, n + 13, t27);
    int c32 = (int16_t)v6 > (int16_t)0x2381ull;
    int c33 = c32 | c32;
    u16 v34 = (u16)(c33 ? v12 : v19);
    u16 v35 = (u16)((u64)v9 | (u64)0xffffull);
    ST(u16, d, n + 18, v26);
    u8 v38 = (u8)(v15);
    u8 t39 = (u8)v18;
    ST(u8, d, 17, t39);
    u8 t42 = (u8)v19;
    ST(u8, d, 0, t42);
    ST(u8, d, n + 0, t42);
    u16 v47 = (u16)((u64)v17 - (u64)v9);
    u64 v48 = (u64)((int64_t)(int16_t)v26);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int16_t)v17);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v18);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v19);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int16_t)v23);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v26);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v34);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int16_t)v35);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v38);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int16_t)v47);
    u64 g8 = (g7 * 31) ^ e8;
    u64 g9 = (g8 * 31) ^ v48;
    return (int64_t)g9;
}
int64_t na_12(const void *, void *, intptr_t);
static int64_t ref_na_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u64 v15 = (u64)(LD(u64, a, n + 4));
    u16 v16 = (u16)((u64)v3 & (u64)0x2ull);
    u64 v17 = (u64)((int64_t)(int16_t)v9);
    int c18 = (int64_t)v17 >= (int64_t)0xffffffffffff8000ull;
    u16 r22; if (c18) {
    u8 t23 = (u8)v6;
    ST(u8, d, 20, t23);
    ST(u8, d, n + 12, v12);
    r22 = v9; } else {
    ST(u64, d, 10, v15);
    r22 = v3; }
    u8 t30 = (u8)v16;
    ST(u8, d, n + 19, t30);
    ST(u16, d, 12, 0xffffull);
    ST(u8, d, 14, v12);
    u64 v38 = (u64)((u64)v15 & (u64)0x8000000000000000ull);
    int c39 = (int16_t)v3 < (int16_t)0x8000ull;
    int c40 = c39 | c39;
    u64 v41 = (u64)(c40 ? v38 : v38);
    u64 z0 = 7;
    u64 e0 = (u64)(v3);
    u64 g0 = (z0 * 31) ^ e0;
    u64 g1 = (g0 * 31) ^ v6;
    u64 e2 = (u64)((int64_t)(int16_t)v9);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v12);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v15;
    u64 e5 = (u64)(v16);
    u64 g5 = (g4 * 31) ^ e5;
    u64 g6 = (g5 * 31) ^ v17;
    u64 e7 = (u64)((int64_t)(int16_t)r22);
    u64 g7 = (g6 * 31) ^ e7;
    u64 g8 = (g7 * 31) ^ v38;
    u64 g9 = (g8 * 31) ^ v41;
    return (int64_t)g9;
}
int64_t na_13(const void *, void *, intptr_t);
static int64_t ref_na_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v3 = (u64)(LD(u64, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    ST(u8, d, 12, 0x0ull);
    ST(u64, d, 7, v3);
    ST(u32, d, 16, 0xffff8000ull);
    u16 v24 = (u16)((u64)v6 - (u64)0x0ull);
    u8 v25 = (u8)((u64)v15 ^ (u64)0xffull);
    int c26 = (u16)v6 < (u16)0x80ull;
    u8 v27 = (u8)(c26 ? v25 : v25);
    ST(u16, d, n + 10, v9);
    u64 v30 = (u64)((u64)v3 + (u64)0xffffffffffff8000ull);
    u16 v31 = (u16)(v12);
    int c32 = (int16_t)v24 <= (int16_t)v9;
    u64 r36; if (c32) {
    u64 v37 = (u64)((u64)v12 | (u64)0x8000ull);
    r36 = v30; } else {
    u64 v38 = (u64)((int64_t)(int16_t)v9);
    r36 = v38; }
    int c39 = (int8_t)v25 > (int8_t)0x2ull;
    u64 r43; if (c39) {
    u32 v44 = (u32)((int32_t)(int8_t)v15);
    r43 = r36; } else {
    r43 = v12; }
    u8 v45 = (u8)((u64)v27 & (u64)0x0ull);
    int c46 = (int8_t)v15 < (int8_t)0xffull;
    u64 v47 = (u64)(c46 ? r43 : v30);
    u16 v48 = (u16)((u64)v24 - (u64)0x8000ull);
    ST(u8, d, 15, 0x80ull);
    u64 v52 = (u64)((u64)v47 | (u64)0xfffffffffffffffeull);
    u64 z0 = 7;
    u64 e0 = (u64)(v25);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v27);
    u64 g1 = (g0 * 31) ^ e1;
    u64 g2 = (g1 * 31) ^ v30;
    u64 e3 = (u64)((int64_t)(int16_t)v31);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ r36;
    u64 g5 = (g4 * 31) ^ r43;
    u64 e6 = (u64)(v45);
    u64 g6 = (g5 * 31) ^ e6;
    u64 g7 = (g6 * 31) ^ v47;
    u64 e8 = (u64)(v48);
    u64 g8 = (g7 * 31) ^ e8;
    u64 g9 = (g8 * 31) ^ v52;
    return (int64_t)g9;
}
int64_t na_14(const void *, void *, intptr_t);
static int64_t ref_na_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u32 v9 = (u32)(LD(u32, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u64 v15 = (u64)(LD(u64, a, n + 4));
    ST(u8, d, n + 12, v3);
    u8 t18 = (u8)v12;
    ST(u8, d, 7, t18);
    u8 v21 = (u8)((u64)v3 - (u64)v3);
    u32 v22 = (u32)(v6);
    u8 v23 = (u8)((u64)v3 & (u64)0x7full);
    ST(u64, d, 15, v15);
    u16 v26 = (u16)(v23);
    u64 z0 = 7;
    u64 e0 = (u64)(v3);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v6);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v9);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v12);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v15;
    u64 e5 = (u64)(v21);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v22);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int8_t)v23);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v26);
    u64 g8 = (g7 * 31) ^ e8;
    return (int64_t)g8;
}
int64_t na_15(const void *, void *, intptr_t);
static int64_t ref_na_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u16 v16 = (u16)((u64)v6 + (u64)v6);
    u16 v17 = (u16)((u64)v16 + (u64)0x7full);
    u16 v18 = (u16)((int16_t)(int8_t)v12);
    int c19 = (u8)v15 <= (u8)0x7full;
    u8 r23; if (c19) {
    u8 v24 = (u8)((u64)v9 ^ (u64)v15);
    u16 v25 = (u16)((u64)v6 * (u64)0xffffull);
    u8 v26 = (u8)(v16);
    r23 = v12; } else {
    r23 = v15; }
    ST(u16, d, 0, 0x7fffull);
    u64 v30 = (u64)((int64_t)(int16_t)v3);
    u8 v31 = (u8)((u64)r23 + (u64)0x80ull);
    u8 v32 = (u8)(v17);
    u8 v33 = (u8)((u64)r23 + (u64)0x0ull);
    ST(u8, d, n + 11, 0xffull);
    u64 v37 = (u64)((u64)v30 & (u64)0x7full);
    ST(u8, d, n + 18, v32);
    u16 v40 = (u16)((u64)v17 & (u64)0x0ull);
    ST(u16, d, 0, 0x10ull);
    ST(u16, d, 3, 0x0ull);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int16_t)v16);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v17);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v18);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int8_t)r23);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v30;
    u64 e5 = (u64)(v31);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v32);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int8_t)v33);
    u64 g7 = (g6 * 31) ^ e7;
    u64 g8 = (g7 * 31) ^ v37;
    u64 e9 = (u64)((int64_t)(int16_t)v40);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_16(const void *, void *, intptr_t);
static int64_t ref_na_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u64 v16 = (u64)((u64)v12 | (u64)0xffffffffffffffffull);
    u64 v17 = (u64)((u64)v12 - (u64)0x10ull);
    u8 v18 = (u8)((u64)v15 | (u64)v3);
    int c19 = (int8_t)v3 <= (int8_t)0xffull;
    u8 r23; if (c19) {
    ST(u64, d, 12, v16);
    r23 = v15; } else {
    u16 v26 = (u16)(v16);
    int c27 = (int8_t)v3 > (int8_t)0x0ull;
    u32 v28 = (u32)(c27);
    r23 = v18; }
    u8 t29 = (u8)v16;
    ST(u8, d, 5, t29);
    ST(u8, d, 13, t29);
    u8 t34 = (u8)v12;
    ST(u8, d, n + 12, t34);
    int c37 = (u8)v3 < (u8)v18;
    u8 r41; if (c37) {
    r41 = v3; } else {
    u64 v42 = (u64)((u64)v12 + (u64)0x7fffffffull);
    u16 v43 = (u16)((u64)v6 ^ (u64)v6);
    r41 = v9; }
    u16 v44 = (u16)(r41);
    u64 z0 = 7;
    u64 e0 = (u64)(v6);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v9);
    u64 g1 = (g0 * 31) ^ e1;
    u64 g2 = (g1 * 31) ^ v12;
    u64 e3 = (u64)(v15);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v16;
    u64 g5 = (g4 * 31) ^ v17;
    u64 e6 = (u64)(v18);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int8_t)r23);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(r41);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v44);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_17(const void *, void *, intptr_t);
static int64_t ref_na_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u32 v6 = (u32)(LD(u32, a, n + 1));
    u64 v9 = (u64)(LD(u64, a, n + 2));
    u32 v12 = (u32)(LD(u32, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u64 v16 = (u64)(v15);
    int c17 = (u64)v9 != (u64)0x0ull;
    u32 v18 = (u32)(c17 ? v6 : v6);
    u64 v19 = (u64)(v12);
    int c20 = (u64)v9 >= (u64)0x30ull;
    u8 r24; if (c20) {
    u16 v25 = (u16)((u64)v3 - (u64)0x80ull);
    u64 v26 = (u64)(v3);
    r24 = v15; } else {
    u8 t27 = (u8)v6;
    ST(u8, d, n + 23, t27);
    ST(u8, d, 13, t27);
    r24 = v15; }
    u32 v32 = (u32)((u64)v12 ^ (u64)0x7fffull);
    u8 v33 = (u8)((u64)r24 & (u64)v15);
    u8 v34 = (u8)(v12);
    u64 v35 = (u64)(v34);
    u16 v36 = (u16)(v18);
    int c37 = (u32)v32 != (u32)0xffull;
    u32 v38 = (u32)(c37);
    u64 v39 = (u64)((u64)v35 ^ (u64)0x7full);
    u32 v40 = (u32)((u64)v38 | (u64)0x8000ull);
    u8 v41 = (u8)((u64)v33 | (u64)0x10ull);
    u32 v42 = (u32)((u64)v38 & (u64)v38);
    int c43 = (u64)v39 >= (u64)0x0ull;
    int c44 = c37 ^ c43;
    u8 v45 = (u8)(c44 ? v41 : v41);
    ST(u8, d, n + 19, v45);
    u64 v48 = (u64)((int64_t)(int8_t)v45);
    u16 v49 = (u16)((int16_t)(int8_t)v41);
    u16 v50 = (u16)((u64)v36 & (u64)0xffffull);
    u32 v51 = (u32)((int32_t)(int16_t)v50);
    int c52 = (u8)v41 >= (u8)0x80ull;
    u16 r56; if (c52) {
    ST(u8, d, 5, 0x2ull);
    int c60 = (u32)v51 <= (u32)v18;
    u32 v61 = (u32)(c60);
    u64 v62 = (u64)(v42);
    r56 = v49; } else {
    int c63 = (u16)v49 <= (u16)v50;
    u32 v64 = (u32)(c63);
    u16 t65 = (u16)v40;
    ST(u16, d, 0, t65);
    r56 = v49; }
    int c68 = (u16)v50 > (u16)0x0ull;
    int c69 = c43 ^ c68;
    u32 v70 = (u32)(c69);
    int c71 = (u32)v70 <= (u32)0xffffull;
    int c72 = c37 ^ c71;
    u32 v73 = (u32)(c72 ? v70 : v42);
    u32 v74 = (u32)((u64)v73 | (u64)v73);
    u64 v75 = (u64)(v45);
    ST(u32, d, n + 4, v70);
    u16 v78 = (u16)((u64)v50 + (u64)0x8000ull);
    u16 v79 = (u16)((u64)r56 | (u64)0x1ull);
    u64 v80 = (u64)((u64)v75 ^ (u64)v9);
    u8 v81 = (u8)(v73);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int32_t)v51);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int16_t)r56);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v70);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int32_t)v73);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int32_t)v74);
    u64 g4 = (g3 * 31) ^ e4;
    u64 g5 = (g4 * 31) ^ v75;
    u64 e6 = (u64)(v78);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)v79);
    u64 g7 = (g6 * 31) ^ e7;
    u64 g8 = (g7 * 31) ^ v80;
    u64 e9 = (u64)((int64_t)(int8_t)v81);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_18(const void *, void *, intptr_t);
static int64_t ref_na_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u32 v16 = (u32)(v12);
    u16 v17 = (u16)(v6);
    u8 v18 = (u8)((u64)v6 + (u64)v9);
    u8 v19 = (u8)(v16);
    u16 v20 = (u16)((u64)v17 & (u64)0xffffull);
    u64 v21 = (u64)(v17);
    u16 v22 = (u16)((u64)v17 & (u64)0x30ull);
    ST(u16, d, 22, v17);
    u16 v25 = (u16)((u64)v22 * (u64)v22);
    u16 v26 = (u16)(v18);
    u16 v27 = (u16)((u64)v22 | (u64)0x8ull);
    u16 v28 = (u16)((u64)v26 ^ (u64)0xffull);
    u8 t29 = (u8)v22;
    ST(u8, d, n + 11, t29);
    ST(u8, d, n + 12, t29);
    u8 v34 = (u8)((u64)v19 & (u64)0x30ull);
    u8 t35 = (u8)v27;
    ST(u8, d, n + 22, t35);
    ST(u8, d, 9, t35);
    u8 t40 = (u8)v21;
    ST(u8, d, n + 6, t40);
    u8 v43 = (u8)((u64)v34 & (u64)v18);
    u16 v44 = (u16)((u64)v26 + (u64)0x0ull);
    u32 v45 = (u32)((int32_t)(int16_t)v28);
    u32 v46 = (u32)(v26);
    u8 v47 = (u8)((u64)v43 | (u64)0x0ull);
    u16 v48 = (u16)(v45);
    int c49 = (u16)v28 <= (u16)v22;
    u32 v50 = (u32)(c49);
    u16 v51 = (u16)((u64)v28 ^ (u64)0x8000ull);
    u16 v52 = (u16)((u64)v48 & (u64)0xffffull);
    u8 t53 = (u8)v45;
    ST(u8, d, n + 15, t53);
    ST(u8, d, n + 8, t53);
    u8 t58 = (u8)v48;
    ST(u8, d, 20, t58);
    u8 v61 = (u8)((u64)v43 - (u64)0x9ull);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int8_t)v43);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v44);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int32_t)v45);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v46);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int8_t)v47);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v48);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v50);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v51);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int16_t)v52);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v61);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_19(const void *, void *, intptr_t);
static int64_t ref_na_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u32 v15 = (u32)(LD(u32, a, n + 4));
    u8 t16 = (u8)v12;
    ST(u8, d, 22, t16);
    ST(u8, d, n + 21, t16);
    int c21 = (int16_t)v6 >= (int16_t)0x0ull;
    u32 r25; if (c21) {
    ST(u16, d, 17, 0x1ull);
    r25 = v15; } else {
    u16 v29 = (u16)((u64)v3 - (u64)0xfffeull);
    r25 = v15; }
    u8 t30 = (u8)v6;
    ST(u8, d, n + 16, t30);
    u32 v33 = (u32)((u64)r25 & (u64)0x80000000ull);
    u32 v34 = (u32)((u64)v15 - (u64)0xffffffffull);
    ST(u16, d, n + 21, 0xffull);
    int c38 = (u32)v33 >= (u32)r25;
    int c39 = c38 & c38;
    u16 v40 = (u16)(c39 ? v3 : v6);
    u16 v41 = (u16)((u64)v6 & (u64)0xffffull);
    u16 v42 = (u16)((u64)v40 | (u64)0x4ull);
    ST(u8, d, 0, 0x80ull);
    u64 v46 = (u64)((int64_t)(int32_t)v34);
    u16 v47 = (u16)((u64)v42 | (u64)0x8000ull);
    u16 v48 = (u16)((u64)v41 + (u64)0xffffull);
    int c49 = (u16)v41 >= (u16)v47;
    u32 r53; if (c49) {
    int c54 = (int16_t)v41 > (int16_t)v47;
    u32 v55 = (u32)(c54 ? v34 : v34);
    int c56 = (int64_t)v46 <= (int64_t)v12;
    int c57 = c39 & c56;
    u32 v58 = (u32)(c57);
    r53 = v55; } else {
    r53 = r25; }
    u16 v59 = (u16)((u64)v47 + (u64)v48);
    u32 v60 = (u32)((int32_t)(int16_t)v41);
    u8 t61 = (u8)v42;
    ST(u8, d, 4, t61);
    int c64 = (u16)v41 < (u16)0x8ull;
    u64 r68; if (c64) {
    u32 v69 = (u32)((u64)v60 | (u64)0x80000000ull);
    r68 = v46; } else {
    u8 t70 = (u8)v48;
    ST(u8, d, n + 0, t70);
    int c73 = (int16_t)v42 <= (int16_t)v59;
    u32 v74 = (u32)(c73);
    r68 = v46; }
    u32 v75 = (u32)((u64)r53 ^ (u64)0x8000ull);
    int c76 = (int16_t)v47 <= (int16_t)0x2ull;
    u32 v77 = (u32)(c76);
    u16 v78 = (u16)((u64)v59 ^ (u64)0x80ull);
    u16 v79 = (u16)(r53);
    int c80 = (u16)v79 < (u16)0x0ull;
    u32 v81 = (u32)(c80 ? r53 : v75);
    ST(u64, d, n + 11, 0xffffffffffffff80ull);
    u64 v85 = (u64)((u64)r68 - (u64)v12);
    ST(u8, d, n + 7, 0xffull);
    u64 v89 = (u64)((u64)v85 & (u64)0x8000ull);
    u32 v90 = (u32)(v89);
    u8 t91 = (u8)v90;
    ST(u8, d, 21, t91);
    u64 v94 = (u64)((int64_t)(int32_t)v90);
    u64 z0 = 7;
    u64 g0 = (z0 * 31) ^ r68;
    u64 e1 = (u64)(v75);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v77);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v78);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v79);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v81);
    u64 g5 = (g4 * 31) ^ e5;
    u64 g6 = (g5 * 31) ^ v85;
    u64 g7 = (g6 * 31) ^ v89;
    u64 e8 = (u64)((int64_t)(int32_t)v90);
    u64 g8 = (g7 * 31) ^ e8;
    u64 g9 = (g8 * 31) ^ v94;
    return (int64_t)g9;
}
int64_t na_20(const void *, void *, intptr_t);
static int64_t ref_na_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v3 = (u32)(LD(u32, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u32 v12 = (u32)(LD(u32, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u16 v16 = (u16)((u64)v15 + (u64)0x80ull);
    u16 v17 = (u16)((u64)v16 ^ (u64)v16);
    u16 v18 = (u16)((u64)v16 - (u64)0x2ull);
    u8 t19 = (u8)v12;
    ST(u8, d, 11, t19);
    ST(u8, d, n + 23, t19);
    ST(u32, d, 8, v3);
    u16 v26 = (u16)((u64)v16 & (u64)0xffffull);
    u16 v27 = (u16)((u64)v16 ^ (u64)0xffffull);
    u16 v28 = (u16)((u64)v15 & (u64)0xffull);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int8_t)v6);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v9);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int32_t)v12);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v15);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int16_t)v16);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int16_t)v17);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int16_t)v18);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)v26);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v27);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v28);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_21(const void *, void *, intptr_t);
static int64_t ref_na_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u32 v6 = (u32)(LD(u32, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u32 v12 = (u32)(LD(u32, a, n + 3));
    u64 v15 = (u64)(LD(u64, a, n + 4));
    int c16 = (u8)v3 < (u8)0xfeull;
    u32 r20; if (c16) {
    ST(u8, d, 2, v3);
    r20 = v12; } else {
    r20 = v12; }
    u32 v23 = (u32)(v15);
    u16 v24 = (u16)((u64)v9 ^ (u64)0xfffeull);
    ST(u8, d, 6, 0xffull);
    u32 v28 = (u32)((int32_t)(int16_t)v24);
    u32 v29 = (u32)((u64)r20 ^ (u64)0x0ull);
    u32 v30 = (u32)((u64)v6 & (u64)0xfffffffeull);
    u32 v31 = (u32)((u64)v23 + (u64)0x80ull);
    ST(u16, d, 22, 0x8000ull);
    u32 v35 = (u32)((u64)v23 * (u64)0x7fffffffull);
    u32 v36 = (u32)((u64)v28 * (u64)r20);
    u16 t37 = (u16)v29;
    ST(u16, d, n + 11, t37);
    ST(u16, d, 20, t37);
    int c42 = (int32_t)v31 > (int32_t)v29;
    u32 v43 = (u32)(c42);
    int c44 = (int32_t)v29 > (int32_t)v23;
    int c45 = c44 | c44;
    u32 v46 = (u32)(c45 ? v35 : v31);
    int c47 = (u32)v28 <= (u32)0x30ull;
    u32 r51; if (c47) {
    r51 = v29; } else {
    u32 v52 = (u32)((u64)v35 | (u64)0x80000000ull);
    u16 v53 = (u16)(v29);
    r51 = v43; }
    int c54 = (int32_t)v35 < (int32_t)0x4ull;
    u32 v55 = (u32)(c54);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int32_t)v28);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int32_t)v29);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int32_t)v30);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v31);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v35);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v36);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int32_t)v43);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v46);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(r51);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v55);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_22(const void *, void *, intptr_t);
static int64_t ref_na_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u32 v6 = (u32)(LD(u32, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u8 v16 = (u8)((u64)v15 & (u64)v15);
    int c17 = (int32_t)v6 > (int32_t)0xffffffffull;
    u8 r21; if (c17) {
    u32 v22 = (u32)(v16);
    int c23 = (u32)v22 < (u32)v6;
    u8 v24 = (u8)(c23 ? v15 : v15);
    r21 = v3; } else {
    r21 = v15; }
    ST(u32, d, 1, 0xffffffffull);
    int c28 = (u32)v6 > (u32)0xfffffffeull;
    int c29 = c17 | c28;
    u8 v30 = (u8)(c29 ? r21 : v16);
    ST(u16, d, n + 21, 0x7full);
    u8 v34 = (u8)((u64)v15 * (u64)v3);
    ST(u8, d, n + 20, v15);
    int c37 = (u8)v30 == (u8)v34;
    u8 r41; if (c37) {
    u8 v42 = (u8)((u64)v34 | (u64)0x80ull);
    r41 = r21; } else {
    r41 = v34; }
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int8_t)v3);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v6);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int16_t)v9);
    u64 g2 = (g1 * 31) ^ e2;
    u64 g3 = (g2 * 31) ^ v12;
    u64 e4 = (u64)((int64_t)(int8_t)v15);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int8_t)v16);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int8_t)r21);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v30);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v34);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int8_t)r41);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_23(const void *, void *, intptr_t);
static int64_t ref_na_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v3 = (u64)(LD(u64, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u8 v16 = (u8)((u64)v6 | (u64)v9);
    u8 v17 = (u8)((u64)v9 * (u64)0x7full);
    ST(u64, d, n + 3, v3);
    u8 v20 = (u8)((u64)v17 & (u64)v15);
    u8 v21 = (u8)((u64)v17 | (u64)v16);
    int c22 = (u64)v12 < (u64)v3;
    u8 r26; if (c22) {
    u8 v27 = (u8)((u64)v16 * (u64)0x61ull);
    r26 = v27; } else {
    r26 = v17; }
    ST(u8, d, n + 8, v21);
    u8 v30 = (u8)((u64)v16 & (u64)0x0ull);
    int c31 = (u8)v16 <= (u8)0xffull;
    u32 v32 = (u32)(c31);
    int c33 = (int8_t)v17 > (int8_t)v30;
    int c34 = c22 | c33;
    u32 v35 = (u32)(c34);
    u8 v36 = (u8)((u64)v15 - (u64)v15);
    u16 v37 = (u16)((int16_t)(int8_t)v30);
    u8 v38 = (u8)(v35);
    u32 v39 = (u32)((int32_t)(int8_t)v36);
    u32 v40 = (u32)((u64)v32 - (u64)v39);
    u32 v41 = (u32)((u64)v32 ^ (u64)0xffffff7full);
    u8 v42 = (u8)((u64)v38 + (u64)v9);
    int c43 = (u8)v36 == (u8)0x10ull;
    u8 r47; if (c43) {
    ST(u64, d, 2, 0x10ull);
    r47 = v42; } else {
    r47 = v38; }
    u16 t51 = (u16)v35;
    ST(u16, d, n + 2, t51);
    u32 v54 = (u32)((u64)v35 | (u64)v39);
    u32 v55 = (u32)((u64)v41 & (u64)0x8000ull);
    u8 v56 = (u8)((u64)v42 & (u64)0xffull);
    u16 t57 = (u16)v54;
    ST(u16, d, 17, t57);
    int c60 = (int32_t)v54 <= (int32_t)0xfffffffeull;
    u8 r64; if (c60) {
    u64 v65 = (u64)((int64_t)(int8_t)v42);
    u8 v66 = (u8)((u64)v42 * (u64)0x2ull);
    int c67 = (u32)v40 < (u32)0x7full;
    u32 v68 = (u32)(c67);
    r64 = v56; } else {
    r64 = v38; }
    u64 v69 = (u64)(v56);
    ST(u64, d, n + 7, 0xffffffffffffff80ull);
    u32 v73 = (u32)((u64)v41 | (u64)v39);
    ST(u32, d, n + 2, 0x80000000ull);
    u32 v77 = (u32)((u64)v55 & (u64)v73);
    u64 z0 = 7;
    u64 e0 = (u64)(v41);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int8_t)v42);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(r47);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v54);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v55);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int8_t)v56);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(r64);
    u64 g6 = (g5 * 31) ^ e6;
    u64 g7 = (g6 * 31) ^ v69;
    u64 e8 = (u64)((int64_t)(int32_t)v73);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int32_t)v77);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_24(const void *, void *, intptr_t);
static int64_t ref_na_24(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u64 v9 = (u64)(LD(u64, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u32 v16 = (u32)(v3);
    int c17 = (u8)v12 > (u8)0x30ull;
    u8 v18 = (u8)(c17 ? v12 : v12);
    ST(u64, d, 21, 0xffull);
    u8 t22 = (u8)v16;
    ST(u8, d, 4, t22);
    ST(u8, d, 4, t22);
    ST(u16, d, 19, 0x5710ull);
    u64 v30 = (u64)(v3);
    ST(u8, d, 18, 0x0ull);
    u32 v34 = (u32)((u64)v16 & (u64)0xffull);
    u64 v35 = (u64)((u64)v30 * (u64)0x6c53461d20d84c9eull);
    u8 v36 = (u8)((u64)v18 + (u64)v18);
    u8 v37 = (u8)((u64)v18 | (u64)0x9bull);
    u8 v38 = (u8)((u64)v18 | (u64)v12);
    int c39 = (u64)v30 != (u64)0x7full;
    u32 r43; if (c39) {
    u8 v44 = (u8)((u64)v38 | (u64)0xffull);
    u8 t45 = (u8)v16;
    ST(u8, d, 18, t45);
    ST(u8, d, n + 14, t45);
    r43 = v34; } else {
    r43 = v16; }
    int c50 = (int8_t)v38 <= (int8_t)0x80ull;
    u32 v51 = (u32)(c50);
    u64 v52 = (u64)(v18);
    u32 v53 = (u32)((u64)r43 * (u64)0x10ull);
    int c54 = (u32)v34 > (u32)0x80000000ull;
    int c55 = c54 & c54;
    u32 v56 = (u32)(c55);
    u32 v57 = (u32)(v35);
    u8 t58 = (u8)v53;
    ST(u8, d, n + 1, t58);
    u64 v61 = (u64)((u64)v52 - (u64)0x8000ull);
    u64 v62 = (u64)((u64)v52 + (u64)0x61ull);
    ST(u64, d, 21, 0xffffffffffffff80ull);
    ST(u64, d, 8, v62);
    u64 v68 = (u64)((u64)v52 ^ (u64)0xffffffff80000000ull);
    u16 v69 = (u16)(v52);
    int c70 = (u64)v61 >= (u64)0xffffffff80000000ull;
    u32 r74; if (c70) {
    ST(u64, d, n + 18, 0x10ull);
    r74 = v57; } else {
    u32 v78 = (u32)((u64)v56 * (u64)v53);
    r74 = v78; }
    u8 v79 = (u8)(v69);
    int c80 = (u32)v53 <= (u32)0xffffffffull;
    int c81 = c80 & c80;
    u32 v82 = (u32)(c81 ? r74 : v56);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int32_t)v53);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v56);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v57);
    u64 g2 = (g1 * 31) ^ e2;
    u64 g3 = (g2 * 31) ^ v61;
    u64 g4 = (g3 * 31) ^ v62;
    u64 g5 = (g4 * 31) ^ v68;
    u64 e6 = (u64)((int64_t)(int16_t)v69);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int32_t)r74);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v79);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int32_t)v82);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_25(const void *, void *, intptr_t);
static int64_t ref_na_25(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v3 = (u32)(LD(u32, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    int c16 = (u8)v12 >= (u8)0x0ull;
    u8 r20; if (c16) {
    u32 v21 = (u32)((u64)v3 & (u64)0xffull);
    u8 v22 = (u8)((u64)v6 * (u64)0x0ull);
    r20 = v12; } else {
    int c23 = (u16)v9 == (u16)0x8ull;
    int c24 = c16 | c23;
    u32 v25 = (u32)(c24 ? v3 : v3);
    r20 = v15; }
    u8 v26 = (u8)((u64)r20 ^ (u64)0xffull);
    u8 v27 = (u8)((u64)v6 | (u64)0xffull);
    u8 v28 = (u8)((u64)r20 + (u64)0xffull);
    int c29 = (u8)v28 > (u8)v15;
    u32 r33; if (c29) {
    u8 v34 = (u8)((u64)v15 * (u64)0x0ull);
    r33 = v3; } else {
    r33 = v3; }
    u64 v35 = (u64)((int64_t)(int8_t)v15);
    u8 v36 = (u8)((u64)v12 + (u64)0xfeull);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int16_t)v9);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int8_t)v12);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int8_t)v15);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int8_t)r20);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int8_t)v26);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int8_t)v27);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v28);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(r33);
    u64 g7 = (g6 * 31) ^ e7;
    u64 g8 = (g7 * 31) ^ v35;
    u64 e9 = (u64)(v36);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_26(const void *, void *, intptr_t);
static int64_t ref_na_26(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u32 v9 = (u32)(LD(u32, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u16 v16 = (u16)(v3);
    ST(u64, d, n + 20, 0x80ull);
    u16 v20 = (u16)((u64)v16 & (u64)v16);
    u8 v21 = (u8)((u64)v3 & (u64)0x0ull);
    u8 v22 = (u8)((u64)v15 + (u64)0xffull);
    u8 v23 = (u8)((u64)v15 ^ (u64)0xffull);
    u8 v24 = (u8)((u64)v23 + (u64)0x8ull);
    u8 v25 = (u8)((u64)v24 - (u64)v12);
    u16 v26 = (u16)(v15);
    u8 v27 = (u8)((u64)v21 & (u64)v12);
    int c28 = (int16_t)v16 <= (int16_t)0xffffull;
    u32 v29 = (u32)(c28);
    u8 v30 = (u8)((u64)v23 - (u64)0xc6ull);
    u16 v31 = (u16)(v21);
    u8 v32 = (u8)((u64)v23 + (u64)0x0ull);
    u8 v33 = (u8)((u64)v27 & (u64)0xffull);
    ST(u16, d, 0, 0xff7full);
    ST(u8, d, n + 2, v24);
    u8 v39 = (u8)((u64)v33 & (u64)0x80ull);
    ST(u32, d, n + 6, v29);
    u8 t42 = (u8)v26;
    ST(u8, d, 1, t42);
    ST(u16, d, n + 19, v26);
    u8 v47 = (u8)((u64)v25 * (u64)0x2ull);
    ST(u64, d, n + 21, 0x30ull);
    int c51 = (u16)v31 < (u16)0xd51bull;
    u32 v52 = (u32)(c51 ? v29 : v29);
    u8 t53 = (u8)v52;
    ST(u8, d, n + 8, t53);
    int c56 = (u16)v31 >= (u16)0x10ull;
    u8 v57 = (u8)(c56 ? v27 : v33);
    ST(u8, d, 12, v39);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int8_t)v27);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v29);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v30);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int16_t)v31);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v32);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v33);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v39);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int8_t)v47);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int32_t)v52);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int8_t)v57);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_27(const void *, void *, intptr_t);
static int64_t ref_na_27(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u32 v12 = (u32)(LD(u32, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u16 v16 = (u16)((u64)v15 - (u64)0xffull);
    ST(u32, d, 10, 0x4ull);
    u16 t20 = (u16)v12;
    ST(u16, d, n + 17, t20);
    ST(u16, d, 3, t20);
    u8 t25 = (u8)v12;
    ST(u8, d, 8, t25);
    u16 v28 = (u16)((u64)v6 - (u64)0xffffull);
    int c29 = (int32_t)v12 < (int32_t)0x7full;
    u32 v30 = (u32)(c29);
    ST(u16, d, n + 12, 0x4ull);
    u32 v34 = (u32)((u64)v12 | (u64)0x30ull);
    u8 t35 = (u8)v6;
    ST(u8, d, n + 8, t35);
    u16 v38 = (u16)((u64)v16 | (u64)0x80ull);
    u32 v39 = (u32)((u64)v30 ^ (u64)v12);
    int c40 = (int16_t)v38 >= (int16_t)0x0ull;
    int c41 = c29 ^ c40;
    u32 v42 = (u32)(c41 ? v34 : v30);
    u8 t43 = (u8)v39;
    ST(u8, d, 15, t43);
    int c46 = (u32)v30 <= (u32)v12;
    u16 r50; if (c46) {
    ST(u32, d, n + 20, 0x80000000ull);
    ST(u64, d, n + 17, 0x1595f16ea617ad4dull);
    r50 = v38; } else {
    r50 = v28; }
    u16 t57 = (u16)v34;
    ST(u16, d, 18, t57);
    u16 v60 = (u16)((u64)r50 & (u64)v15);
    u64 z0 = 7;
    u64 e0 = (u64)(v15);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v16);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int16_t)v28);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v30);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int32_t)v34);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int16_t)v38);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int32_t)v39);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int32_t)v42);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int16_t)r50);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v60);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_28(const void *, void *, intptr_t);
static int64_t ref_na_28(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u32 v15 = (u32)(LD(u32, a, n + 4));
    int c16 = (u8)v12 > (u8)0x30ull;
    u16 r20; if (c16) {
    u32 v21 = (u32)(v12);
    r20 = v9; } else {
    u64 v22 = (u64)(v12);
    r20 = v6; }
    u16 v23 = (u16)((u64)v9 * (u64)0x8000ull);
    int c24 = (u8)v12 > (u8)0x80ull;
    int c25 = c24 ^ c24;
    u16 v26 = (u16)(c25 ? v23 : v3);
    u16 v27 = (u16)((u64)v3 + (u64)0x8000ull);
    u16 v28 = (u16)((u64)r20 & (u64)v3);
    int c29 = (u16)v9 != (u16)0x69a8ull;
    u16 v30 = (u16)(c29 ? r20 : v9);
    int c31 = (int8_t)v12 <= (int8_t)0x64ull;
    u16 r35; if (c31) {
    u32 v36 = (u32)((int32_t)(int16_t)v26);
    u8 t37 = (u8)r20;
    ST(u8, d, 9, t37);
    ST(u8, d, n + 10, t37);
    r35 = v27; } else {
    r35 = v27; }
    u16 v42 = (u16)((u64)v23 ^ (u64)0x8000ull);
    u8 t43 = (u8)v23;
    ST(u8, d, n + 21, t43);
    u16 v46 = (u16)((u64)r20 & (u64)v42);
    u8 v47 = (u8)(v28);
    u8 t48 = (u8)v42;
    ST(u8, d, n + 2, t48);
    ST(u8, d, n + 19, t48);
    u16 v53 = (u16)((u64)v28 - (u64)0x0ull);
    ST(u8, d, 11, 0x2ull);
    u16 v57 = (u16)((u64)v42 - (u64)0x8000ull);
    u16 v58 = (u16)((u64)v42 ^ (u64)0x8000ull);
    u64 z0 = 7;
    u64 e0 = (u64)(v27);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v28);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int16_t)v30);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(r35);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int16_t)v42);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int16_t)v46);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v47);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)v53);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int16_t)v57);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v58);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_29(const void *, void *, intptr_t);
static int64_t ref_na_29(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v3 = (u32)(LD(u32, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u32 v12 = (u32)(LD(u32, a, n + 3));
    u32 v15 = (u32)(LD(u32, a, n + 4));
    u8 v16 = (u8)((u64)v6 + (u64)v6);
    u64 v17 = (u64)(v3);
    u32 v18 = (u32)((u64)v3 | (u64)0xffff8000ull);
    u16 v19 = (u16)(v3);
    int c20 = (int8_t)v16 < (int8_t)v6;
    u16 r24; if (c20) {
    int c25 = (u32)v18 >= (u32)0xffffffffull;
    u32 v26 = (u32)(c25);
    r24 = v9; } else {
    int c27 = (int32_t)v3 >= (int32_t)0x80000000ull;
    u32 v28 = (u32)(c27 ? v15 : v15);
    r24 = v9; }
    u32 v29 = (u32)((u64)v15 | (u64)0x7fffffffull);
    u16 t30 = (u16)v29;
    ST(u16, d, n + 11, t30);
    ST(u16, d, n + 18, t30);
    int c35 = (u64)v17 > (u64)0x4ull;
    u32 r39; if (c35) {
    ST(u16, d, 3, r24);
    r39 = v15; } else {
    ST(u16, d, n + 15, r24);
    r39 = v18; }
    ST(u32, d, n + 4, v29);
    ST(u32, d, 16, 0x30ull);
    u16 t49 = (u16)v17;
    ST(u16, d, n + 13, t49);
    ST(u16, d, 23, t49);
    ST(u16, d, 4, r24);
    u32 v56 = (u32)((u64)r39 | (u64)0xd02e0a39ull);
    u32 v57 = (u32)((u64)v15 - (u64)v29);
    int c58 = (int32_t)v29 > (int32_t)0xffull;
    u16 v59 = (u16)(c58 ? v19 : v19);
    int c60 = (u32)v56 > (u32)v12;
    u32 v61 = (u32)(c60 ? v57 : v57);
    int c62 = (u16)v59 > (u16)0x1ull;
    u16 r66; if (c62) {
    u16 t67 = (u16)v29;
    ST(u16, d, n + 15, t67);
    ST(u16, d, n + 3, t67);
    ST(u8, d, 22, 0x10ull);
    r66 = v19; } else {
    ST(u16, d, n + 20, 0x1ull);
    r66 = v19; }
    u32 v78 = (u32)((u64)r39 * (u64)0x1ull);
    u64 v79 = (u64)(v56);
    ST(u64, d, 8, 0x100ull);
    u8 t83 = (u8)r39;
    ST(u8, d, n + 4, t83);
    u64 v86 = (u64)((u64)v79 & (u64)0xffffffffffffff80ull);
    int c87 = (u32)r39 > (u32)0x7fffffffull;
    u32 v88 = (u32)(c87);
    ST(u8, d, 22, 0xffull);
    u64 v92 = (u64)((u64)v79 & (u64)0x0ull);
    u64 v93 = (u64)((u64)v92 * (u64)v79);
    u32 v94 = (u32)((u64)v78 & (u64)0xffffull);
    int c95 = (u32)v94 == (u32)0x2ull;
    u64 r99; if (c95) {
    u64 v100 = (u64)((u64)v86 & (u64)v79);
    r99 = v93; } else {
    ST(u32, d, 6, 0x1ull);
    u64 v104 = (u64)((u64)v79 ^ (u64)0xffffull);
    r99 = v104; }
    u8 t105 = (u8)v78;
    ST(u8, d, n + 22, t105);
    u16 t108 = (u16)v79;
    ST(u16, d, n + 5, t108);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int32_t)v61);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int16_t)r66);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int32_t)v78);
    u64 g2 = (g1 * 31) ^ e2;
    u64 g3 = (g2 * 31) ^ v79;
    u64 g4 = (g3 * 31) ^ v86;
    u64 e5 = (u64)(v88);
    u64 g5 = (g4 * 31) ^ e5;
    u64 g6 = (g5 * 31) ^ v92;
    u64 g7 = (g6 * 31) ^ v93;
    u64 e8 = (u64)(v94);
    u64 g8 = (g7 * 31) ^ e8;
    u64 g9 = (g8 * 31) ^ r99;
    return (int64_t)g9;
}
int64_t na_30(const void *, void *, intptr_t);
static int64_t ref_na_30(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    int c16 = (u8)v12 != (u8)0x80ull;
    u8 r20; if (c16) {
    u16 v21 = (u16)((u64)v15 + (u64)0x80ull);
    r20 = v12; } else {
    r20 = v9; }
    int c22 = (u16)v3 == (u16)v6;
    u8 v23 = (u8)(c22 ? v9 : v12);
    u16 v24 = (u16)((u64)v15 + (u64)v3);
    u16 v25 = (u16)((u64)v3 & (u64)0xff7full);
    int c26 = (u16)v25 > (u16)0x61ull;
    u16 r30; if (c26) {
    ST(u16, d, n + 22, 0x8000ull);
    r30 = v24; } else {
    r30 = v15; }
    u16 v34 = (u16)((u64)v6 + (u64)0xffffull);
    u16 v35 = (u16)((u64)v15 & (u64)0x0ull);
    u8 v36 = (u8)(v15);
    u64 z0 = 7;
    u64 e0 = (u64)(v12);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v15);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int8_t)r20);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int8_t)v23);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v24);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v25);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(r30);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v34);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v35);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v36);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_31(const void *, void *, intptr_t);
static int64_t ref_na_31(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u32 v16 = (u32)(v3);
    int c17 = (int8_t)v3 <= (int8_t)0xffull;
    u32 v18 = (u32)(c17);
    u8 t19 = (u8)v9;
    ST(u8, d, n + 2, t19);
    u32 v22 = (u32)((u64)v16 & (u64)0x30ull);
    u16 v23 = (u16)((u64)v9 | (u64)0x1ull);
    u64 v24 = (u64)((int64_t)(int8_t)v6);
    u32 v25 = (u32)((u64)v16 + (u64)0xfffffffeull);
    int c26 = (int32_t)v22 > (int32_t)0xfffffffeull;
    u32 r30; if (c26) {
    u32 v31 = (u32)((u64)v25 & (u64)0x3f901472ull);
    u64 v32 = (u64)((u64)v24 * (u64)0x10ull);
    r30 = v25; } else {
    u64 v33 = (u64)((u64)v24 & (u64)v24);
    r30 = v16; }
    u8 t34 = (u8)v23;
    ST(u8, d, 0, t34);
    u32 v37 = (u32)((int32_t)(int16_t)v15);
    u8 v38 = (u8)(v25);
    u8 v39 = (u8)(v22);
    u8 v40 = (u8)(v18);
    u32 v41 = (u32)((u64)r30 & (u64)0x7full);
    ST(u8, d, 16, 0x8ull);
    u64 z0 = 7;
    u64 e0 = (u64)(v22);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v23);
    u64 g1 = (g0 * 31) ^ e1;
    u64 g2 = (g1 * 31) ^ v24;
    u64 e3 = (u64)(v25);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(r30);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int32_t)v37);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v38);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v39);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int8_t)v40);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int32_t)v41);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_32(const void *, void *, intptr_t);
static int64_t ref_na_32(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    int c16 = (u16)v12 <= (u16)v15;
    u8 r20; if (c16) {
    u8 v21 = (u8)((u64)v9 + (u64)0x0ull);
    r20 = v21; } else {
    u8 v22 = (u8)((u64)v3 & (u64)0x0ull);
    r20 = v22; }
    ST(u16, d, n + 15, 0xffffull);
    u16 v26 = (u16)((u64)v12 * (u64)v15);
    u8 t27 = (u8)v26;
    ST(u8, d, 20, t27);
    ST(u8, d, 7, t27);
    u16 v32 = (u16)(r20);
    int c33 = (int16_t)v15 >= (int16_t)0x8ull;
    int c34 = c33 ^ c33;
    u32 v35 = (u32)(c34);
    u16 v36 = (u16)(v9);
    u32 v37 = (u32)(v9);
    int c38 = (u16)v36 >= (u16)0x8ull;
    u8 v39 = (u8)(c38 ? r20 : r20);
    u32 v40 = (u32)((u64)v35 + (u64)0xffffff7full);
    u8 t41 = (u8)v15;
    ST(u8, d, n + 7, t41);
    u32 v44 = (u32)((u64)v35 ^ (u64)0x8000ull);
    u8 t45 = (u8)v32;
    ST(u8, d, 17, t45);
    int c48 = (u16)v32 <= (u16)0x8000ull;
    u32 r52; if (c48) {
    u16 v53 = (u16)((u64)v32 + (u64)0x73d1ull);
    r52 = v44; } else {
    int c54 = (u32)v35 <= (u32)0x80000000ull;
    u8 v55 = (u8)(c54 ? r20 : r20);
    r52 = v35; }
    int c56 = (int16_t)v32 < (int16_t)0xfffeull;
    u32 v57 = (u32)(c56 ? r52 : v40);
    u64 z0 = 7;
    u64 e0 = (u64)(v26);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v32);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v35);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int16_t)v36);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int32_t)v37);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v39);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v40);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v44);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(r52);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v57);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_33(const void *, void *, intptr_t);
static int64_t ref_na_33(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u32 v9 = (u32)(LD(u32, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u32 v15 = (u32)(LD(u32, a, n + 4));
    u32 v16 = (u32)((u64)v9 & (u64)0x7fffull);
    u16 v17 = (u16)((u64)v3 & (u64)v12);
    u32 v18 = (u32)((u64)v9 * (u64)v15);
    u16 v19 = (u16)(v9);
    int c20 = (int16_t)v12 <= (int16_t)v3;
    u16 r24; if (c20) {
    int c25 = (int16_t)v12 > (int16_t)0xff80ull;
    u32 v26 = (u32)(c25 ? v16 : v15);
    r24 = v19; } else {
    r24 = v17; }
    u16 v27 = (u16)((u64)r24 - (u64)r24);
    u32 v28 = (u32)((int32_t)(int16_t)v12);
    int c29 = (int32_t)v28 > (int32_t)0xffffff7full;
    u16 r33; if (c29) {
    u16 t34 = (u16)v16;
    ST(u16, d, n + 3, t34);
    ST(u32, d, 20, v28);
    r33 = v17; } else {
    ST(u16, d, n + 11, 0xffffull);
    u32 v42 = (u32)((u64)v15 ^ (u64)0x80000000ull);
    r33 = v17; }
    u32 v43 = (u32)((u64)v15 ^ (u64)0x8000ull);
    u16 v44 = (u16)((u64)v17 * (u64)0x2ull);
    u8 t45 = (u8)v17;
    ST(u8, d, 5, t45);
    u8 t48 = (u8)r24;
    ST(u8, d, 3, t48);
    u16 v51 = (u16)((u64)r24 - (u64)0x7fffull);
    u32 v52 = (u32)((u64)v28 | (u64)v16);
    u16 v53 = (u16)((u64)r24 & (u64)0x2ull);
    u8 t54 = (u8)v43;
    ST(u8, d, 10, t54);
    ST(u8, d, 15, t54);
    u64 z0 = 7;
    u64 e0 = (u64)(v19);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(r24);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v27);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v28);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(r33);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int32_t)v43);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int16_t)v44);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)v51);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int32_t)v52);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int16_t)v53);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_34(const void *, void *, intptr_t);
static int64_t ref_na_34(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u32 v9 = (u32)(LD(u32, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u16 v16 = (u16)((int16_t)(int8_t)v12);
    int c17 = (u8)v12 != (u8)0x8ull;
    u8 v18 = (u8)(c17 ? v15 : v15);
    u32 v19 = (u32)((u64)v9 ^ (u64)0x7full);
    u8 v20 = (u8)((u64)v3 - (u64)0xffull);
    u8 t21 = (u8)v19;
    ST(u8, d, n + 6, t21);
    int c24 = (u8)v15 <= (u8)v6;
    u32 r28; if (c24) {
    u64 v29 = (u64)(v20);
    ST(u8, d, 2, v18);
    r28 = v19; } else {
    u32 v32 = (u32)((u64)v9 & (u64)v19);
    u8 v33 = (u8)((u64)v18 + (u64)v20);
    r28 = v32; }
    int c34 = (u8)v20 == (u8)0xffull;
    u32 v35 = (u32)(c34 ? v19 : v9);
    u32 v36 = (u32)((u64)v35 - (u64)0x100ull);
    int c37 = (int32_t)r28 > (int32_t)0xffffffffull;
    u8 r41; if (c37) {
    ST(u8, d, n + 20, v15);
    r41 = v15; } else {
    r41 = v15; }
    u8 v44 = (u8)((u64)v15 & (u64)0x80ull);
    u16 t45 = (u16)v35;
    ST(u16, d, 2, t45);
    ST(u16, d, 22, t45);
    int c50 = (u16)v16 < (u16)0x8000ull;
    u32 r54; if (c50) {
    u32 v55 = (u32)((u64)v19 * (u64)0xffffff7full);
    u8 v56 = (u8)((u64)v20 | (u64)r41);
    r54 = v19; } else {
    r54 = v36; }
    int c57 = (u32)v19 > (u32)v36;
    u8 r61; if (c57) {
    ST(u32, d, 14, 0xffffffffull);
    r61 = v20; } else {
    u8 v65 = (u8)((u64)v44 + (u64)v20);
    ST(u32, d, n + 8, v19);
    r61 = r41; }
    int c68 = (int8_t)r41 > (int8_t)v20;
    u32 r72; if (c68) {
    int c73 = (u32)v35 != (u32)0x80000000ull;
    int c74 = c17 & c73;
    u8 v75 = (u8)(c74 ? r41 : v44);
    r72 = v36; } else {
    u8 v76 = (u8)((u64)r41 | (u64)0x10ull);
    r72 = r28; }
    int c77 = (u32)r54 != (u32)0x7fffffffull;
    u32 v78 = (u32)(c77);
    ST(u8, d, n + 16, v44);
    u16 v81 = (u16)(v44);
    u16 t82 = (u16)v35;
    ST(u16, d, n + 10, t82);
    u16 v85 = (u16)((u64)v81 & (u64)v81);
    int c86 = (int16_t)v81 >= (int16_t)0x8ull;
    u32 r90; if (c86) {
    u8 v91 = (u8)((u64)r41 & (u64)v3);
    r90 = r54; } else {
    u8 v92 = (u8)((u64)r41 | (u64)v15);
    r90 = r72; }
    u16 t93 = (u16)r72;
    ST(u16, d, n + 9, t93);
    int c96 = (int16_t)v85 > (int16_t)0x61ull;
    u32 v97 = (u32)(c96);
    u32 v98 = (u32)((u64)v97 + (u64)0x0ull);
    int c99 = (u32)v78 >= (u32)v97;
    int c100 = c99 ^ c99;
    u32 v101 = (u32)(c100);
    ST(u64, d, n + 18, 0xfffffffffffffffeull);
    u8 v105 = (u8)(r72);
    ST(u32, d, 3, 0xffffull);
    ST(u16, d, n + 11, v85);
    int c111 = (u32)v98 <= (u32)0x2ull;
    u32 r115; if (c111) {
    u32 v116 = (u32)((u64)v97 ^ (u64)r28);
    u8 v117 = (u8)(v116);
    r115 = v97; } else {
    r115 = v98; }
    u64 z0 = 7;
    u64 e0 = (u64)(r72);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int32_t)v78);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int16_t)v81);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v85);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(r90);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int32_t)v97);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v98);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int32_t)v101);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int8_t)v105);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(r115);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_35(const void *, void *, intptr_t);
static int64_t ref_na_35(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v3 = (u32)(LD(u32, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u32 v12 = (u32)(LD(u32, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u32 v16 = (u32)((u64)v12 * (u64)0xffffull);
    u32 v17 = (u32)((u64)v12 - (u64)0x1ull);
    u32 v18 = (u32)((u64)v3 * (u64)0x4ull);
    u16 t19 = (u16)v12;
    ST(u16, d, n + 16, t19);
    u8 v22 = (u8)((u64)v9 * (u64)0xffull);
    u8 t23 = (u8)v18;
    ST(u8, d, n + 13, t23);
    u32 v26 = (u32)((u64)v3 | (u64)v3);
    u64 z0 = 7;
    u64 e0 = (u64)(v3);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v6);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int8_t)v9);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int32_t)v12);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int8_t)v15);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int32_t)v16);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v17);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int32_t)v18);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v22);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v26);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_36(const void *, void *, intptr_t);
static int64_t ref_na_36(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u32 v12 = (u32)(LD(u32, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u16 v16 = (u16)((u64)v6 | (u64)0x8000ull);
    u16 v17 = (u16)((u64)v15 & (u64)0xffull);
    ST(u16, d, 15, v15);
    u16 v20 = (u16)((u64)v15 - (u64)0xfffeull);
    u8 v21 = (u8)(v12);
    u16 v22 = (u16)((u64)v17 + (u64)0xffffull);
    u64 v23 = (u64)((int64_t)(int16_t)v17);
    u32 v24 = (u32)((int32_t)(int16_t)v15);
    ST(u8, d, n + 1, 0x0ull);
    u16 v28 = (u16)((u64)v22 | (u64)0x8000ull);
    u8 t29 = (u8)v15;
    ST(u8, d, n + 11, t29);
    ST(u8, d, n + 12, t29);
    ST(u16, d, n + 10, 0x8000ull);
    ST(u16, d, 9, 0xe5c4ull);
    int c40 = (int16_t)v22 >= (int16_t)0x80ull;
    u16 r44; if (c40) {
    ST(u32, d, n + 20, 0x7full);
    u8 v48 = (u8)((u64)v21 + (u64)0x2ull);
    r44 = v20; } else {
    ST(u32, d, 10, 0x4ull);
    r44 = v20; }
    u8 v52 = (u8)((u64)v21 - (u64)0xfeull);
    u16 v53 = (u16)((u64)v22 - (u64)0xffffull);
    u64 z0 = 7;
    u64 e0 = (u64)(v17);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v20);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v21);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v22);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v23;
    u64 e5 = (u64)(v24);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v28);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)r44);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v52);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int16_t)v53);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_37(const void *, void *, intptr_t);
static int64_t ref_na_37(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u64 v12 = (u64)(LD(u64, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u64 v16 = (u64)((u64)v6 ^ (u64)0x2ull);
    u8 v17 = (u8)((u64)v3 + (u64)0x0ull);
    u16 v18 = (u16)(v3);
    u64 v19 = (u64)((u64)v12 & (u64)0x7full);
    u32 v20 = (u32)(v15);
    int c21 = (u64)v12 <= (u64)v6;
    u8 r25; if (c21) {
    ST(u8, d, n + 14, 0x0ull);
    u64 v29 = (u64)((u64)v19 + (u64)0xffffffffffffff80ull);
    r25 = v17; } else {
    r25 = v17; }
    u8 v30 = (u8)(v19);
    u8 t31 = (u8)v12;
    ST(u8, d, n + 13, t31);
    u32 v34 = (u32)((u64)v20 & (u64)0x100ull);
    int c35 = (int8_t)v17 > (int8_t)0x30ull;
    u16 r39; if (c35) {
    u16 t40 = (u16)v20;
    ST(u16, d, 10, t40);
    ST(u16, d, 17, t40);
    u64 v45 = (u64)((u64)v16 | (u64)v6);
    u8 v46 = (u8)((u64)v17 ^ (u64)0x0ull);
    r39 = v18; } else {
    u8 v47 = (u8)((u64)v17 + (u64)0xffull);
    r39 = v18; }
    u8 v48 = (u8)(v20);
    u16 v49 = (u16)((u64)r39 * (u64)v15);
    u8 v50 = (u8)((u64)v30 & (u64)v17);
    int c51 = (u8)v50 == (u8)0x0ull;
    u32 v52 = (u32)(c51 ? v34 : v34);
    u64 z0 = 7;
    u64 g0 = (z0 * 31) ^ v19;
    u64 e1 = (u64)((int64_t)(int32_t)v20);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(r25);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int8_t)v30);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int32_t)v34);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(r39);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int8_t)v48);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v49);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int8_t)v50);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v52);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_38(const void *, void *, intptr_t);
static int64_t ref_na_38(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u8 v16 = (u8)((u64)v12 + (u64)0xd9ull);
    int c17 = (u16)v3 >= (u16)0x0ull;
    u32 v18 = (u32)(c17);
    u16 v19 = (u16)((u64)v15 - (u64)v15);
    ST(u64, d, 20, v6);
    u16 v22 = (u16)(v16);
    int c23 = (u16)v19 >= (u16)v3;
    u8 r27; if (c23) {
    u64 v28 = (u64)((u64)v6 & (u64)0xffull);
    u16 v29 = (u16)((u64)v19 | (u64)v3);
    r27 = v16; } else {
    int c30 = (int8_t)v12 < (int8_t)v16;
    u32 v31 = (u32)(c30);
    r27 = v12; }
    int c32 = (int16_t)v22 >= (int16_t)0x80ull;
    int c33 = c23 ^ c32;
    u32 v34 = (u32)(c33 ? v18 : v18);
    u8 v35 = (u8)((u64)v12 - (u64)0x7full);
    u16 v36 = (u16)(v35);
    u16 v37 = (u16)((u64)v19 | (u64)0xffull);
    u16 t38 = (u16)v34;
    ST(u16, d, n + 6, t38);
    ST(u16, d, n + 21, t38);
    u16 v43 = (u16)((u64)v22 & (u64)0x10ull);
    u8 t44 = (u8)v19;
    ST(u8, d, n + 6, t44);
    u16 v47 = (u16)((u64)v43 & (u64)0x10ull);
    int c48 = (u32)v34 != (u32)0x30ull;
    u16 r52; if (c48) {
    r52 = v36; } else {
    u8 t53 = (u8)v47;
    ST(u8, d, n + 22, t53);
    int c56 = (u16)v19 != (u16)v15;
    u32 v57 = (u32)(c56 ? v34 : v34);
    r52 = v37; }
    ST(u32, d, n + 21, 0x80000000ull);
    u16 v61 = (u16)((u64)v43 + (u64)v22);
    u32 v62 = (u32)((int32_t)(int16_t)v47);
    u32 v63 = (u32)((u64)v34 + (u64)v62);
    ST(u64, d, 5, 0xfffffffffffffffeull);
    u16 v67 = (u16)((u64)r52 & (u64)0x4ull);
    u16 v68 = (u16)((u64)v37 ^ (u64)v9);
    u16 v69 = (u16)((u64)v68 ^ (u64)0x100ull);
    u8 v70 = (u8)(v69);
    u16 t71 = (u16)v62;
    ST(u16, d, n + 7, t71);
    u16 v74 = (u16)((u64)v67 - (u64)v69);
    u32 v75 = (u32)(v69);
    ST(u16, d, n + 21, v67);
    u32 v78 = (u32)((u64)v75 - (u64)v75);
    u64 z0 = 7;
    u64 e0 = (u64)(v61);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int32_t)v62);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int32_t)v63);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v67);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v68);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int16_t)v69);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int8_t)v70);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v74);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int32_t)v75);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v78);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_39(const void *, void *, intptr_t);
static int64_t ref_na_39(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u8 v16 = (u8)((u64)v3 & (u64)0x4ull);
    ST(u64, d, n + 3, 0xffffffffffffffffull);
    u8 v20 = (u8)((u64)v16 * (u64)0x1ull);
    u8 v21 = (u8)((u64)v3 ^ (u64)v9);
    u16 v22 = (u16)((int16_t)(int8_t)v9);
    u16 v23 = (u16)(v21);
    u64 v24 = (u64)(v15);
    u8 v25 = (u8)((u64)v12 ^ (u64)0x80ull);
    u8 v26 = (u8)((u64)v21 & (u64)0x1ull);
    u8 v27 = (u8)(v24);
    u8 v28 = (u8)((u64)v20 + (u64)0x30ull);
    int c29 = (int8_t)v21 <= (int8_t)0x30ull;
    u16 v30 = (u16)(c29 ? v23 : v23);
    ST(u64, d, 9, 0x100ull);
    u16 v34 = (u16)((u64)v22 | (u64)0x0ull);
    u64 v35 = (u64)((u64)v24 ^ (u64)v6);
    ST(u64, d, n + 3, v24);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int16_t)v22);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int16_t)v23);
    u64 g1 = (g0 * 31) ^ e1;
    u64 g2 = (g1 * 31) ^ v24;
    u64 e3 = (u64)(v25);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int8_t)v26);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int8_t)v27);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v28);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)v30);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v34);
    u64 g8 = (g7 * 31) ^ e8;
    u64 g9 = (g8 * 31) ^ v35;
    return (int64_t)g9;
}
int64_t na_40(const void *, void *, intptr_t);
static int64_t ref_na_40(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    ST(u64, d, n + 7, 0x30ull);
    u8 t19 = (u8)v3;
    ST(u8, d, 21, t19);
    u8 v22 = (u8)((u64)v9 + (u64)v15);
    u8 v23 = (u8)((u64)v22 * (u64)0x0ull);
    u64 v24 = (u64)((int64_t)(int8_t)v22);
    u8 v25 = (u8)((u64)v12 | (u64)v12);
    u8 v26 = (u8)((u64)v25 ^ (u64)0xffull);
    u8 v27 = (u8)((u64)v26 - (u64)0x7full);
    u64 z0 = 7;
    u64 e0 = (u64)(v6);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int8_t)v9);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v12);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int8_t)v15);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v22);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v23);
    u64 g5 = (g4 * 31) ^ e5;
    u64 g6 = (g5 * 31) ^ v24;
    u64 e7 = (u64)(v25);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v26);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int8_t)v27);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_41(const void *, void *, intptr_t);
static int64_t ref_na_41(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v3 = (u32)(LD(u32, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u64 v15 = (u64)(LD(u64, a, n + 4));
    ST(u16, d, n + 10, v12);
    u16 v18 = (u16)((u64)v12 * (u64)0xffull);
    u16 v19 = (u16)((u64)v9 & (u64)0x10ull);
    int c20 = (int16_t)v12 < (int16_t)0x0ull;
    u16 r24; if (c20) {
    u16 v25 = (u16)((u64)v12 + (u64)0x7fffull);
    r24 = v25; } else {
    ST(u16, d, 10, v6);
    r24 = v6; }
    u8 t28 = (u8)v9;
    ST(u8, d, 11, t28);
    int c31 = (u32)v3 <= (u32)0x7full;
    u16 v32 = (u16)(c31 ? r24 : v9);
    u16 v33 = (u16)((u64)v9 & (u64)0x1ull);
    int c34 = (int64_t)v15 > (int64_t)0x4ull;
    u16 r38; if (c34) {
    u16 v39 = (u16)((u64)v19 ^ (u64)0x30ull);
    u64 v40 = (u64)((int64_t)(int16_t)v32);
    r38 = v12; } else {
    u8 v41 = (u8)(r24);
    r38 = v32; }
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int16_t)v6);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v9);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int16_t)v12);
    u64 g2 = (g1 * 31) ^ e2;
    u64 g3 = (g2 * 31) ^ v15;
    u64 e4 = (u64)(v18);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(v19);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int16_t)r24);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)v32);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v33);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(r38);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_42(const void *, void *, intptr_t);
static int64_t ref_na_42(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u64 v9 = (u64)(LD(u64, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    ST(u32, d, 3, 0x7fffull);
    u8 v19 = (u8)((u64)v12 + (u64)0x61ull);
    int c20 = (u64)v9 < (u64)0xffffffffffffffffull;
    u64 r24; if (c20) {
    r24 = v9; } else {
    ST(u64, d, 20, 0x8cd52c09cbe0d777ull);
    r24 = v9; }
    u64 v28 = (u64)((u64)r24 & (u64)0x1ull);
    u8 t29 = (u8)v28;
    ST(u8, d, 19, t29);
    ST(u8, d, n + 19, t29);
    ST(u64, d, n + 5, 0x30ull);
    u8 t37 = (u8)v28;
    ST(u8, d, n + 14, t37);
    u8 v40 = (u8)((u64)v6 - (u64)0x7full);
    u64 v41 = (u64)(v15);
    u8 v42 = (u8)((u64)v12 + (u64)0xffull);
    u8 v43 = (u8)((u64)v42 - (u64)0x80ull);
    int c44 = (u8)v43 != (u8)v42;
    int c45 = c44 & c44;
    u32 v46 = (u32)(c45);
    ST(u32, d, 4, 0xffffffffull);
    u8 v50 = (u8)((u64)v42 + (u64)v40);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int8_t)v15);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int8_t)v19);
    u64 g1 = (g0 * 31) ^ e1;
    u64 g2 = (g1 * 31) ^ r24;
    u64 g3 = (g2 * 31) ^ v28;
    u64 e4 = (u64)(v40);
    u64 g4 = (g3 * 31) ^ e4;
    u64 g5 = (g4 * 31) ^ v41;
    u64 e6 = (u64)((int64_t)(int8_t)v42);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v43);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)((int64_t)(int32_t)v46);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)((int64_t)(int8_t)v50);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_43(const void *, void *, intptr_t);
static int64_t ref_na_43(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v3 = (u64)(LD(u64, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u64 v15 = (u64)(LD(u64, a, n + 4));
    u16 v16 = (u16)((u64)v6 & (u64)0x1ull);
    u8 v17 = (u8)(v12);
    ST(u8, d, 20, 0x30ull);
    ST(u64, d, n + 4, v15);
    ST(u16, d, n + 16, v16);
    u64 v25 = (u64)((u64)v15 - (u64)v3);
    u64 v26 = (u64)((u64)v15 & (u64)0xffffull);
    ST(u16, d, 21, v12);
    u64 z0 = 7;
    u64 g0 = (z0 * 31) ^ v3;
    u64 e1 = (u64)(v6);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v9);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v12);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v15;
    u64 e5 = (u64)((int64_t)(int16_t)v16);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int8_t)v17);
    u64 g6 = (g5 * 31) ^ e6;
    u64 g7 = (g6 * 31) ^ v25;
    u64 g8 = (g7 * 31) ^ v26;
    return (int64_t)g8;
}
int64_t na_44(const void *, void *, intptr_t);
static int64_t ref_na_44(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u8 v3 = (u8)(LD(u8, a, n + 0));
    u64 v6 = (u64)(LD(u64, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u8 v12 = (u8)(LD(u8, a, n + 3));
    u32 v15 = (u32)(LD(u32, a, n + 4));
    u32 v16 = (u32)((u64)v15 & (u64)0x2ull);
    u32 v17 = (u32)((u64)v15 + (u64)0x10ull);
    u64 v18 = (u64)(v17);
    u8 v19 = (u8)((u64)v9 - (u64)0x7full);
    ST(u16, d, 10, 0x2ull);
    u64 v23 = (u64)((u64)v6 + (u64)0x30ull);
    u8 v24 = (u8)((u64)v9 * (u64)0xffull);
    ST(u32, d, n + 17, 0x1ull);
    u16 t28 = (u16)v16;
    ST(u16, d, n + 21, t28);
    ST(u16, d, n + 12, 0xff80ull);
    ST(u64, d, n + 6, v23);
    u32 v36 = (u32)((u64)v17 & (u64)v17);
    u64 v37 = (u64)((u64)v18 | (u64)0xffull);
    int c38 = (int64_t)v23 >= (int64_t)0x0ull;
    u64 r42; if (c38) {
    u32 v43 = (u32)((u64)v36 & (u64)v36);
    r42 = v18; } else {
    ST(u8, d, 5, v24);
    u32 v46 = (u32)(v18);
    r42 = v37; }
    u32 v47 = (u32)((u64)v17 & (u64)0xffffffffull);
    u32 v48 = (u32)(v37);
    ST(u16, d, 10, 0x7cull);
    u64 v52 = (u64)((u64)v23 ^ (u64)0xfffffffffffffffeull);
    u64 v53 = (u64)((u64)v23 * (u64)v37);
    ST(u32, d, n + 21, v48);
    u16 v56 = (u16)(v24);
    u16 v57 = (u16)(v37);
    u64 v58 = (u64)((u64)v53 | (u64)0xffffffffffffffffull);
    ST(u16, d, 5, 0x8ull);
    u16 v62 = (u16)(v58);
    int c63 = (u64)r42 >= (u64)0x7fffffffull;
    u16 v64 = (u16)(c63 ? v62 : v57);
    u8 t65 = (u8)v53;
    ST(u8, d, 11, t65);
    ST(u8, d, n + 15, t65);
    int c70 = (int64_t)v52 < (int64_t)r42;
    u32 r74; if (c70) {
    int c75 = (u32)v47 >= (u32)v15;
    int c76 = c38 | c75;
    u16 v77 = (u16)(c76 ? v62 : v56);
    u16 v78 = (u16)((u64)v64 - (u64)0xffffull);
    u8 v79 = (u8)(v57);
    r74 = v15; } else {
    u8 t80 = (u8)v62;
    ST(u8, d, 7, t80);
    r74 = v47; }
    u16 v83 = (u16)((u64)v62 | (u64)0xff80ull);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int32_t)v48);
    u64 g0 = (z0 * 31) ^ e0;
    u64 g1 = (g0 * 31) ^ v52;
    u64 g2 = (g1 * 31) ^ v53;
    u64 e3 = (u64)((int64_t)(int16_t)v56);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)(v57);
    u64 g4 = (g3 * 31) ^ e4;
    u64 g5 = (g4 * 31) ^ v58;
    u64 e6 = (u64)(v62);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v64);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(r74);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v83);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_45(const void *, void *, intptr_t);
static int64_t ref_na_45(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u16 v3 = (u16)(LD(u16, a, n + 0));
    u8 v6 = (u8)(LD(u8, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u8 v15 = (u8)(LD(u8, a, n + 4));
    u8 v16 = (u8)((u64)v6 | (u64)v6);
    int c17 = (u8)v15 > (u8)v16;
    u16 r21; if (c17) {
    u16 v22 = (u16)((u64)v12 & (u64)0x100ull);
    r21 = v9; } else {
    u64 v23 = (u64)((int64_t)(int8_t)v16);
    r21 = v3; }
    u16 v24 = (u16)((u64)v9 + (u64)0x7full);
    u32 v25 = (u32)(v12);
    u8 v26 = (u8)((u64)v6 & (u64)0x61ull);
    ST(u16, d, 3, v12);
    u16 v29 = (u16)((u64)r21 & (u64)0xffffull);
    u8 v30 = (u8)(v25);
    u16 v31 = (u16)((u64)v29 & (u64)0xff80ull);
    u16 v32 = (u16)((u64)v24 | (u64)v12);
    u32 v33 = (u32)((int32_t)(int8_t)v30);
    ST(u8, d, 18, 0x30ull);
    int c37 = (u8)v26 <= (u8)0xffull;
    int c38 = c17 ^ c37;
    u32 v39 = (u32)(c38 ? v33 : v25);
    int c40 = (u16)v29 > (u16)0x2ull;
    u16 r44; if (c40) {
    int c45 = (u8)v30 != (u8)0x2ull;
    int c46 = c17 | c45;
    u32 v47 = (u32)(c46);
    ST(u32, d, 11, v33);
    u8 v50 = (u8)(v25);
    r44 = v29; } else {
    u32 v51 = (u32)((u64)v25 * (u64)0xffffull);
    u32 v52 = (u32)((int32_t)(int16_t)v29);
    r44 = v31; }
    u32 v53 = (u32)((int32_t)(int8_t)v30);
    u16 v54 = (u16)((u64)v29 ^ (u64)v31);
    u16 v55 = (u16)((u64)v29 * (u64)0x2ull);
    ST(u16, d, n + 18, 0x30ull);
    u8 t59 = (u8)v39;
    ST(u8, d, 13, t59);
    ST(u8, d, n + 14, t59);
    u32 v64 = (u32)((u64)v39 & (u64)0xffffffffull);
    ST(u16, d, 10, v55);
    u32 v67 = (u32)((u64)v64 * (u64)0x61ull);
    u16 v68 = (u16)((u64)v55 ^ (u64)0xffffull);
    int c69 = (int32_t)v64 >= (int32_t)v67;
    u32 v70 = (u32)(c69);
    u8 t71 = (u8)v70;
    ST(u8, d, n + 8, t71);
    u16 v74 = (u16)((u64)v55 & (u64)0xff80ull);
    u16 v75 = (u16)(v53);
    u8 t76 = (u8)v54;
    ST(u8, d, n + 20, t76);
    u64 z0 = 7;
    u64 e0 = (u64)(r44);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)((int64_t)(int32_t)v53);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int16_t)v54);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)(v55);
    u64 g3 = (g2 * 31) ^ e3;
    u64 e4 = (u64)((int64_t)(int32_t)v64);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)((int64_t)(int32_t)v67);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)((int64_t)(int16_t)v68);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)(v70);
    u64 g7 = (g6 * 31) ^ e7;
    u64 e8 = (u64)(v74);
    u64 g8 = (g7 * 31) ^ e8;
    u64 e9 = (u64)(v75);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_46(const void *, void *, intptr_t);
static int64_t ref_na_46(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u64 v3 = (u64)(LD(u64, a, n + 0));
    u32 v6 = (u32)(LD(u32, a, n + 1));
    u16 v9 = (u16)(LD(u16, a, n + 2));
    u32 v12 = (u32)(LD(u32, a, n + 3));
    u16 v15 = (u16)(LD(u16, a, n + 4));
    u64 v16 = (u64)((int64_t)(int32_t)v6);
    int c17 = (u32)v12 < (u32)0x80000000ull;
    u64 r21; if (c17) {
    ST(u16, d, n + 11, 0x4485ull);
    u32 v25 = (u32)((int32_t)(int16_t)v9);
    r21 = v3; } else {
    u8 t26 = (u8)v6;
    ST(u8, d, n + 18, t26);
    u32 v29 = (u32)(v3);
    r21 = v3; }
    u16 v30 = (u16)((u64)v15 - (u64)v15);
    int c31 = (int16_t)v15 < (int16_t)v9;
    u64 r35; if (c31) {
    u16 v36 = (u16)((u64)v30 + (u64)0xff80ull);
    ST(u32, d, 7, v6);
    r35 = v3; } else {
    r35 = r21; }
    u64 v39 = (u64)((u64)r21 ^ (u64)0xffull);
    u32 v40 = (u32)((u64)v6 & (u64)0xffffffffull);
    ST(u16, d, n + 20, v9);
    ST(u64, d, 17, v39);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int32_t)v6);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v9);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)((int64_t)(int32_t)v12);
    u64 g2 = (g1 * 31) ^ e2;
    u64 e3 = (u64)((int64_t)(int16_t)v15);
    u64 g3 = (g2 * 31) ^ e3;
    u64 g4 = (g3 * 31) ^ v16;
    u64 g5 = (g4 * 31) ^ r21;
    u64 e6 = (u64)((int64_t)(int16_t)v30);
    u64 g6 = (g5 * 31) ^ e6;
    u64 g7 = (g6 * 31) ^ r35;
    u64 g8 = (g7 * 31) ^ v39;
    u64 e9 = (u64)((int64_t)(int32_t)v40);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
int64_t na_47(const void *, void *, intptr_t);
static int64_t ref_na_47(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    u32 v3 = (u32)(LD(u32, a, n + 0));
    u16 v6 = (u16)(LD(u16, a, n + 1));
    u8 v9 = (u8)(LD(u8, a, n + 2));
    u16 v12 = (u16)(LD(u16, a, n + 3));
    u32 v15 = (u32)(LD(u32, a, n + 4));
    u32 v16 = (u32)((u64)v15 & (u64)0x7full);
    u32 v17 = (u32)((u64)v16 & (u64)0xffffff7full);
    ST(u16, d, 14, v12);
    int c20 = (u32)v16 != (u32)v3;
    u32 v21 = (u32)(c20);
    u16 v22 = (u16)((u64)v12 | (u64)0x7full);
    int c23 = (int32_t)v21 >= (int32_t)0x4ull;
    u32 r27; if (c23) {
    u32 v28 = (u32)((u64)v21 + (u64)0xffffffffull);
    u32 v29 = (u32)(v9);
    r27 = v16; } else {
    r27 = v21; }
    u16 v30 = (u16)(v17);
    u8 t31 = (u8)v22;
    ST(u8, d, n + 20, t31);
    u8 v34 = (u8)((u64)v9 ^ (u64)v9);
    u16 v35 = (u16)((u64)v22 + (u64)0x1ull);
    int c36 = (int8_t)v34 >= (int8_t)0xffull;
    u32 v37 = (u32)(c36 ? r27 : v21);
    u16 t38 = (u16)v17;
    ST(u16, d, 16, t38);
    ST(u16, d, 15, t38);
    u8 t43 = (u8)v35;
    ST(u8, d, 19, t43);
    ST(u8, d, n + 23, t43);
    int c48 = (u32)r27 < (u32)0x80000000ull;
    u32 v49 = (u32)(c48);
    int c50 = (int32_t)r27 > (int32_t)0xffffffffull;
    int c51 = c50 ^ c50;
    u32 v52 = (u32)(c51 ? v17 : v49);
    u32 v53 = (u32)((u64)v37 ^ (u64)v3);
    u64 v54 = (u64)((int64_t)(int32_t)v53);
    int c55 = (int32_t)v53 < (int32_t)0x1ull;
    u32 r59; if (c55) {
    u32 v60 = (u32)((u64)r27 * (u64)v3);
    r59 = v49; } else {
    u32 v61 = (u32)((u64)v52 * (u64)0x80000000ull);
    r59 = v61; }
    int c62 = (u32)v52 != (u32)0xf456cce0ull;
    u8 r66; if (c62) {
    u16 v67 = (u16)(v53);
    u32 v68 = (u32)((u64)r59 - (u64)v21);
    r66 = v34; } else {
    r66 = v34; }
    ST(u8, d, 3, v34);
    int c71 = (u64)v54 == (u64)0xffffffffffffffffull;
    int c72 = c51 & c71;
    u32 v73 = (u32)(c72 ? v37 : v52);
    ST(u8, d, n + 18, 0xdaull);
    u16 v77 = (u16)(v49);
    int c78 = (u32)v49 >= (u32)0x27617f4bull;
    int c79 = c20 & c78;
    u64 v80 = (u64)(c79 ? v54 : v54);
    ST(u64, d, n + 10, v80);
    u32 v83 = (u32)((u64)v53 & (u64)v37);
    u16 t84 = (u16)v80;
    ST(u16, d, n + 19, t84);
    u64 z0 = 7;
    u64 e0 = (u64)((int64_t)(int32_t)v49);
    u64 g0 = (z0 * 31) ^ e0;
    u64 e1 = (u64)(v52);
    u64 g1 = (g0 * 31) ^ e1;
    u64 e2 = (u64)(v53);
    u64 g2 = (g1 * 31) ^ e2;
    u64 g3 = (g2 * 31) ^ v54;
    u64 e4 = (u64)((int64_t)(int32_t)r59);
    u64 g4 = (g3 * 31) ^ e4;
    u64 e5 = (u64)(r66);
    u64 g5 = (g4 * 31) ^ e5;
    u64 e6 = (u64)(v73);
    u64 g6 = (g5 * 31) ^ e6;
    u64 e7 = (u64)((int64_t)(int16_t)v77);
    u64 g7 = (g6 * 31) ^ e7;
    u64 g8 = (g7 * 31) ^ v80;
    u64 e9 = (u64)(v83);
    u64 g9 = (g8 * 31) ^ e9;
    return (int64_t)g9;
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"na_0", na_0, ref_na_0},
    {"na_1", na_1, ref_na_1},
    {"na_2", na_2, ref_na_2},
    {"na_3", na_3, ref_na_3},
    {"na_4", na_4, ref_na_4},
    {"na_5", na_5, ref_na_5},
    {"na_6", na_6, ref_na_6},
    {"na_7", na_7, ref_na_7},
    {"na_8", na_8, ref_na_8},
    {"na_9", na_9, ref_na_9},
    {"na_10", na_10, ref_na_10},
    {"na_11", na_11, ref_na_11},
    {"na_12", na_12, ref_na_12},
    {"na_13", na_13, ref_na_13},
    {"na_14", na_14, ref_na_14},
    {"na_15", na_15, ref_na_15},
    {"na_16", na_16, ref_na_16},
    {"na_17", na_17, ref_na_17},
    {"na_18", na_18, ref_na_18},
    {"na_19", na_19, ref_na_19},
    {"na_20", na_20, ref_na_20},
    {"na_21", na_21, ref_na_21},
    {"na_22", na_22, ref_na_22},
    {"na_23", na_23, ref_na_23},
    {"na_24", na_24, ref_na_24},
    {"na_25", na_25, ref_na_25},
    {"na_26", na_26, ref_na_26},
    {"na_27", na_27, ref_na_27},
    {"na_28", na_28, ref_na_28},
    {"na_29", na_29, ref_na_29},
    {"na_30", na_30, ref_na_30},
    {"na_31", na_31, ref_na_31},
    {"na_32", na_32, ref_na_32},
    {"na_33", na_33, ref_na_33},
    {"na_34", na_34, ref_na_34},
    {"na_35", na_35, ref_na_35},
    {"na_36", na_36, ref_na_36},
    {"na_37", na_37, ref_na_37},
    {"na_38", na_38, ref_na_38},
    {"na_39", na_39, ref_na_39},
    {"na_40", na_40, ref_na_40},
    {"na_41", na_41, ref_na_41},
    {"na_42", na_42, ref_na_42},
    {"na_43", na_43, ref_na_43},
    {"na_44", na_44, ref_na_44},
    {"na_45", na_45, ref_na_45},
    {"na_46", na_46, ref_na_46},
    {"na_47", na_47, ref_na_47},
};
enum { SIZE = 4096 };
static _Alignas(16) unsigned char x[SIZE], y[SIZE], in[SIZE];
static u64 s = 88172645463325252ull;
static u64 rnd(void) { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s; }
/* 0: random bits; 1: small and special integers; 2: doubles; 3: floats. */
static void fill(int kind) {
    static const u64 sp[] = {0, 1, 2, ~0ull, ~0ull - 1, 1ull << 63, (1ull << 63) - 1, 1ull << 32, 1200000000000ull, 0xffffffffull};
    static const double fs[] = {0.0, -0.0, 1.0, -1.5, 3.25, 1e10, -1e-3, 7.0};
    for (int i = 0; i < SIZE; i += 8) {
        u64 v = rnd(), w = rnd();
        if (kind == 1) v = v & 1 ? sp[(v >> 8) % 10] : v >> (v >> 58);
        if (kind == 2) { double q = v & 7 ? (double)(int)(v >> 40) / 16 : fs[(v >> 8) & 7]; memcpy(&v, &q, 8); if ((w & 63) == 0) v = 0x7ff8000000000000ull; }
        if (kind == 3) { float q[2] = {(float)((int)(v >> 48) - 30000) / 8, (float)fs[v & 7]}; memcpy(&v, q, 8); }
        memcpy(x + i, &v, 8); w = kind == 1 ? sp[w % 10] : v ^ (kind == 0 ? w : 0); memcpy(in + i, &w, 8);
    }
    memcpy(y, x, SIZE);
}
int main(void) {
    static const int ns[] = {0, 1, 2, 3, 4, 5, 7, 8, 11, 16, 17, 23, 31};
    int bad = 0; long checks = 0;
    for (unsigned f = 0; f < sizeof fns / sizeof *fns; f++) {
        const char *nm = fns[f].name; int w = nm[0] == 'w';
        for (unsigned q = 0; q < (w ? 96 : 13 * 4); q++) {
            int n = w ? (int)q : ns[q % 13], kind = w ? (int)(q % 3 != 0) : (int)(q / 13);
            fill(kind);
            int64_t g = fns[f].f(in, x + 1024, n), e = fns[f].ref(in, y + 1024, n);
            checks++;
            if (g != e || memcmp(x, y, SIZE)) {
                if (bad++ < 10) printf("FAIL %s n=%d fill=%d: %llx, want %llx%s\n", nm, n, kind, (unsigned long long)g, (unsigned long long)e, memcmp(x, y, SIZE) ? ", memory differs" : "");
            }
        }
    }
    printf("narrow_const: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
