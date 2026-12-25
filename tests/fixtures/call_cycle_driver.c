/* Reference functions and checks of call_cycle.hir (generated file). */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
typedef unsigned __int128 u128; typedef __int128 s128; typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32; typedef uint64_t u64;
#define LD(t, p, i) ({ t v_; memcpy(&v_, (const char *)(p) + (i) * (intptr_t)sizeof(t), sizeof(t)); v_; })
static inline float BF32(u32 v) { float r; memcpy(&r, &v, 4); return r; }
static inline double BF64(u64 v) { double r; memcpy(&r, &v, 8); return r; }
#define CN(v) ({ __typeof__(v) q_ = (v); q_ != q_ ? (__typeof__(v))__builtin_nan("") : q_; }) /* HIR NaN results have one encoding */
#define ST(t, p, i, x) do { t v_ = (t)(x); memcpy((char *)(p) + (i) * (intptr_t)sizeof(t), &v_, sizeof(t)); } while (0)
#define MM(T, p, q, mx, num) ({ T a_ = (p), b_ = (q), r_; if (a_ != a_ || b_ != b_) r_ = !(num) || (a_ != a_ && b_ != b_) ? (T)__builtin_nan("") : a_ != a_ ? b_ : a_; else if (a_ == b_) r_ = (mx) ? (__builtin_signbit(a_) ? b_ : a_) : (__builtin_signbit(a_) ? a_ : b_); else r_ = (mx) ? (a_ > b_ ? a_ : b_) : (a_ < b_ ? a_ : b_); r_; })
static u64 ref_cy0_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, double x);
static u64 ref_cy0_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, double x);
static u64 ref_cy0_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, double x);
static u64 ref_cy0_3(const void *a, void *d, intptr_t n, u64 s, u64 e0, double x);
static u64 ref_cy0_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((v & 7) == 0) {
    if ((s & 128) == 0) {
    u64 v9 = s & s;
    u64 v10 = e0 ^ 31ull;
    intptr_t n11 = n - 1;
    return ref_cy0_1(a, d, n11, s, e0, x);
    } else {
    u64 v13 = s | s;
    u64 v14 = v + s;
    intptr_t n15 = n - 2;
    double f17 = CN(x - 1.5);
    return ref_cy0_1(a, d, n15, s, s, f17);
    }
    } else {
    u64 v18 = v & 31ull;
    if ((e0 & 128) == 0) {
    u64 v23 = s + s;
    intptr_t n24 = n - 2;
    return ref_cy0_3(a, d, n24, v18, e0, x);
    } else {
    u64 v26 = s * s;
    u64 v27 = v18 + 5ull;
    return s;
    }
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return (s + e0) ^ bx;
}
static u64 ref_cy0_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v28 = s - 1000003ull;
    if ((e0 & 2) == 0) {
    intptr_t n33 = n - 3;
    double f35 = CN(x * 0.5);
    return ref_cy0_2(a, d, n33, s, v28, f35);
    } else {
    u64 v36 = s + s;
    ST(u64, d, n & 63, s);
    intptr_t n38 = n - 3;
    return ref_cy0_2(a, d, n38, s, v28, x);
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return (s + e0) ^ bx;
}
static u64 ref_cy0_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v40 = e0 & 2ull;
    if ((v & 128) == 0) {
    u64 v45 = v40 & v40;
    u64 v46 = v | v40;
    if ((v46 & 3) == 0) {
    if ((s & 2) == 0) {
    u64 v55 = v46 - s;
    intptr_t n56 = n - 1;
    double f58 = CN(x - 1.5);
    return ref_cy0_3(a, d, n56, s, e0, f58);
    } else {
    u64 v59 = e0 ^ 31ull;
    u64 v60 = v45 * 100ull;
    u64 v61 = v45 ^ e0;
    return v;
    }
    } else {
    u64 v62 = v40 + v45;
    u64 v63 = v62 + e0;
    intptr_t n64 = n - 2;
    return ref_cy0_1(a, d, n64, e0, v62, x);
    }
    } else {
    u64 v66 = e0 ^ v;
    ST(u64, d, n & 63, v66);
    intptr_t n68 = n - 1;
    return ref_cy0_3(a, d, n68, v66, e0, x);
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return (s + e0) ^ bx;
}
static u64 ref_cy0_3(const void *a, void *d, intptr_t n, u64 s, u64 e0, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((e0 & 128) == 0) {
    u64 v74 = s ^ e0;
    u64 v75 = e0 | 3ull;
    if ((v74 & 3) == 0) {
    u64 v80 = v74 | e0;
    if ((v80 & 1) == 0) {
    u64 v85 = v + e0;
    u64 v86 = v74 & v74;
    u64 v87 = v85 + v85;
    intptr_t n88 = n - 3;
    double f90 = CN(x - 0.5);
    return ref_cy0_3(a, d, n88, v87, v75, f90);
    } else {
    u64 v91 = v74 * v75;
    intptr_t n92 = n - 2;
    return ref_cy0_0(a, d, n92, e0, v80, x);
    }
    } else {
    u64 v94 = v ^ v;
    u64 v95 = v94 - 5ull;
    intptr_t n96 = n - 3;
    double f98 = CN(x * 1.5);
    return ref_cy0_0(a, d, n96, s, v74, f98);
    }
    } else {
    u64 v99 = e0 * 31ull;
    u64 v100 = s & 2ull;
    return v100;
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return (s + e0) ^ bx;
}
int64_t cy_0(const void *, void *, intptr_t);
static int64_t ref_cy_0(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy0_0(a, d, n, 1, 2, 1.0);
}
static u64 ref_cy1_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy1_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy1_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy1_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = e0 | e1;
    u64 v2 = v - 5ull;
    if ((v1 & 64) == 0) {
    u64 v7 = v2 ^ 100ull;
    u64 v8 = e2 & e3;
    intptr_t n9 = n - 2;
    return ref_cy1_1(a, d, n9, s, v7, v8, e2, e0);
    } else {
    u64 v11 = v1 & e2;
    u64 v12 = e2 ^ 1000003ull;
    intptr_t n13 = n - 1;
    return ref_cy1_1(a, d, n13, s, s, e1, s, e3);
    }
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
static u64 ref_cy1_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v15 = e3 & s;
    if ((e0 & 3) == 0) {
    u64 v20 = v15 + e0;
    if ((e3 & 128) == 0) {
    u64 v25 = e0 & 2ull;
    u64 v26 = e3 - v20;
    intptr_t n27 = n >> 2;
    u64 v28 = ref_cy1_0(a, d, n27, v20, e0, s, e2, v15);
    u64 v29 = v28 - v15;
    intptr_t n30 = n - 2;
    return ref_cy1_1(a, d, n30, s, v26, e2, v28, e1);
    } else {
    intptr_t n32 = n >> 2;
    u64 v33 = ref_cy1_1(a, d, n32, v20, e1, e1, e2, e3);
    u64 v34 = v - v33;
    intptr_t n35 = n - 3;
    return ref_cy1_0(a, d, n35, s, e0, v15, v33, v34);
    }
    } else {
    u64 v37 = e3 & e3;
    if ((e1 & 3) == 0) {
    u64 v42 = e1 & 1ull;
    u64 v43 = e3 ^ 31ull;
    ST(u64, d, n & 63, v37);
    intptr_t n45 = n - 3;
    return ref_cy1_2(a, d, n45, s, e0, e3, v43, e3);
    } else {
    u64 v47 = e0 * 5ull;
    u64 v48 = e0 ^ s;
    return e3;
    }
    }
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
static u64 ref_cy1_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v49 = e3 + e2;
    if ((e2 & 128) == 0) {
    u64 v54 = s & v;
    u64 v55 = v49 - e3;
    u64 v56 = e1 + 5ull;
    u64 v57 = s | v49;
    intptr_t n58 = n - 1;
    return ref_cy1_2(a, d, n58, s, v55, e1, e2, v);
    } else {
    u64 v60 = v & 100ull;
    u64 v61 = s | v49;
    return s;
    }
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
int64_t cy_1(const void *, void *, intptr_t);
static int64_t ref_cy_1(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy1_0(a, d, n, 1, 2, 5, 8, 11);
}
static u64 ref_cy2_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy2_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy2_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy2_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = e0 ^ e1;
    if ((e0 & 4) == 0) {
    if ((v & 2) == 0) {
    u64 v10 = v1 & s;
    u64 v11 = v | 31ull;
    intptr_t n12 = n >> 2;
    u64 v13 = ref_cy2_1(a, d, n12, e0, v10, v10, x);
    u64 v14 = v11 | 1000003ull;
    intptr_t n15 = n - 3;
    double f17 = CN(x + 1.5);
    return ref_cy2_2(a, d, n15, s, s, e1, f17);
    } else {
    u64 v18 = e0 + 1ull;
    u64 v19 = v18 + v;
    ST(u64, d, n & 63, s);
    intptr_t n21 = n - 2;
    return ref_cy2_1(a, d, n21, s, v18, v18, x);
    }
    } else {
    u64 v23 = s + 1ull;
    u64 v24 = v & s;
    intptr_t n25 = n - 3;
    return ref_cy2_1(a, d, n25, s, e0, e0, x);
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
static u64 ref_cy2_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v27 = e0 ^ e0;
    if ((v & 1) == 0) {
    u64 v32 = e1 - 1000003ull;
    if ((v27 & 2) == 0) {
    u64 v37 = s ^ v32;
    u64 v38 = e0 ^ 3ull;
    u64 v39 = s & s;
    u64 v40 = s - s;
    intptr_t n41 = n >> 2;
    u64 v42 = ref_cy2_1(a, d, n41, v37, e0, e1, x);
    u64 v43 = e1 ^ e0;
    return v27;
    } else {
    u64 v44 = v32 - v27;
    u64 v45 = v | v27;
    intptr_t n46 = n - 3;
    double f48 = CN(x - 0.5);
    return ref_cy2_2(a, d, n46, v32, v32, v45, f48);
    }
    } else {
    u64 v49 = v27 - v27;
    u64 v50 = v27 | e1;
    if ((e1 & 2) == 0) {
    u64 v55 = v * e0;
    u64 v56 = s | 5ull;
    ST(u64, d, n & 63, v);
    intptr_t n58 = n - 1;
    return ref_cy2_2(a, d, n58, e1, v49, v55, x);
    } else {
    u64 v60 = e0 ^ v27;
    intptr_t n61 = n - 2;
    return ref_cy2_2(a, d, n61, s, e0, v27, x);
    }
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
static u64 ref_cy2_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((v & 128) == 0) {
    u64 v67 = s + v;
    u64 v68 = e0 ^ s;
    ST(u64, d, n & 63, v67);
    intptr_t n70 = n >> 2;
    double f72 = CN(x * 0.5);
    u64 v71 = ref_cy2_0(a, d, n70, v67, e0, e1, f72);
    u64 v73 = v67 & e0;
    intptr_t n74 = n - 2;
    return ref_cy2_1(a, d, n74, v73, v71, v67, x);
    } else {
    u64 v76 = s + e1;
    return v;
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
int64_t cy_2(const void *, void *, intptr_t);
static int64_t ref_cy_2(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy2_0(a, d, n, 1, 2, 5, 1.0);
}
static u64 ref_cy3_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy3_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy3_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy3_3(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy3_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = e0 - e1;
    u64 v2 = v ^ 100ull;
    u64 v3 = v & e0;
    intptr_t n4 = n - 2;
    return ref_cy3_1(a, d, n4, v1, e1, s);
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy3_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((e1 & 3) == 0) {
    u64 v10 = e1 - e1;
    intptr_t n11 = n - 1;
    return ref_cy3_0(a, d, n11, s, v10, e0);
    } else {
    u64 v13 = e0 ^ e1;
    u64 v14 = s ^ v;
    if ((s & 3) == 0) {
    u64 v19 = s - e1;
    u64 v20 = v19 * e1;
    intptr_t n21 = n - 1;
    return ref_cy3_0(a, d, n21, s, e0, s);
    } else {
    return e0;
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy3_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v23 = v & v;
    if ((s & 128) == 0) {
    u64 v28 = e0 ^ s;
    u64 v29 = v28 & s;
    if ((v28 & 1) == 0) {
    intptr_t n34 = n >> 2;
    u64 v35 = ref_cy3_2(a, d, n34, e1, e0, e1);
    u64 v36 = e0 + 1000003ull;
    intptr_t n37 = n - 1;
    return ref_cy3_3(a, d, n37, s, e0, e1);
    } else {
    u64 v39 = v * 5ull;
    u64 v40 = s * v23;
    intptr_t n41 = n - 1;
    return ref_cy3_3(a, d, n41, s, v23, e1);
    }
    } else {
    if ((v23 & 1) == 0) {
    u64 v47 = v23 * e0;
    u64 v48 = e1 + 3ull;
    ST(u64, d, n & 63, v23);
    intptr_t n50 = n - 1;
    return ref_cy3_3(a, d, n50, s, e1, e1);
    } else {
    u64 v52 = e1 + 31ull;
    ST(u64, d, n & 63, v52);
    return e1;
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy3_3(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v54 = v | e1;
    if ((s & 128) == 0) {
    if ((v54 & 7) == 0) {
    u64 v63 = e1 ^ e1;
    u64 v64 = e1 * s;
    intptr_t n65 = n >> 2;
    u64 v66 = ref_cy3_0(a, d, n65, s, e0, e1);
    u64 v67 = v66 + v66;
    intptr_t n68 = n - 2;
    return ref_cy3_0(a, d, n68, s, v66, e1);
    } else {
    u64 v70 = s ^ v54;
    u64 v71 = e1 * 100ull;
    u64 v72 = e1 - e0;
    intptr_t n73 = n >> 2;
    u64 v74 = ref_cy3_1(a, d, n73, v, e0, v70);
    u64 v75 = v70 | v74;
    intptr_t n76 = n - 3;
    return ref_cy3_0(a, d, n76, v71, e0, e1);
    }
    } else {
    if ((s & 3) == 0) {
    u64 v82 = e1 * 1ull;
    intptr_t n83 = n - 1;
    return ref_cy3_0(a, d, n83, s, v, e0);
    } else {
    u64 v85 = e0 + e0;
    intptr_t n86 = n - 2;
    return ref_cy3_2(a, d, n86, v54, e0, v);
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
int64_t cy_3(const void *, void *, intptr_t);
static int64_t ref_cy_3(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy3_0(a, d, n, 1, 2, 5);
}
static u64 ref_cy4_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy4_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy4_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy4_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = s * 31ull;
    u64 v2 = s + e1;
    intptr_t n3 = n - 1;
    return ref_cy4_2(a, d, n3, s, s, v);
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy4_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v5 = e1 * 1000003ull;
    u64 v6 = e1 ^ 100ull;
    if ((e1 & 1) == 0) {
    u64 v11 = v | 1ull;
    u64 v12 = e0 - 2ull;
    if ((v12 & 3) == 0) {
    u64 v17 = e0 ^ e0;
    u64 v18 = e1 + v;
    intptr_t n19 = n >> 2;
    u64 v20 = ref_cy4_2(a, d, n19, s, e0, v5);
    u64 v21 = v11 - v5;
    intptr_t n22 = n - 1;
    return ref_cy4_1(a, d, n22, e1, v5, e1);
    } else {
    u64 v24 = v5 & 1ull;
    u64 v25 = v5 + 1000003ull;
    ST(u64, d, n & 63, v6);
    intptr_t n27 = n - 2;
    return ref_cy4_2(a, d, n27, e0, v12, v12);
    }
    } else {
    u64 v29 = v5 + v5;
    u64 v30 = v5 * s;
    intptr_t n31 = n >> 2;
    u64 v32 = ref_cy4_1(a, d, n31, s, e0, e1);
    u64 v33 = e1 | 2ull;
    intptr_t n34 = n - 1;
    return ref_cy4_2(a, d, n34, v29, v, e1);
    }
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy4_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v36 = e0 ^ v;
    if ((e0 & 1) == 0) {
    u64 v41 = e0 & e0;
    u64 v42 = s ^ v;
    u64 v43 = v36 & 100ull;
    intptr_t n44 = n - 1;
    return ref_cy4_0(a, d, n44, s, v43, e0);
    } else {
    u64 v46 = v36 & 31ull;
    u64 v47 = v36 ^ v46;
    if ((v36 & 64) == 0) {
    u64 v52 = v ^ 31ull;
    u64 v53 = s & v36;
    u64 v54 = e0 | e1;
    intptr_t n55 = n - 1;
    return ref_cy4_0(a, d, n55, s, v46, v36);
    } else {
    intptr_t n57 = n - 1;
    return ref_cy4_0(a, d, n57, v46, e0, e0);
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
int64_t cy_4(const void *, void *, intptr_t);
static int64_t ref_cy_4(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy4_0(a, d, n, 1, 2, 5);
}
static u64 ref_cy5_0(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy5_1(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy5_2(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy5_0(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v1 = v + 2ull;
    u64 v2 = v1 * v1;
    if ((v & 4) == 0) {
    u64 v7 = v & 2ull;
    u64 v8 = s ^ v1;
    ST(u64, d, n & 63, v2);
    intptr_t n10 = n - 2;
    return ref_cy5_1(a, d, n10, v8);
    } else {
    u64 v12 = s | v1;
    u64 v13 = v1 | v;
    intptr_t n14 = n - 2;
    return ref_cy5_1(a, d, n14, v13);
    }
    }
out:;
    return s;
}
static u64 ref_cy5_1(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v16 = v ^ 100ull;
    u64 v17 = v & v;
    if ((v16 & 2) == 0) {
    if ((v17 & 4) == 0) {
    u64 v26 = v17 * 31ull;
    u64 v27 = v26 - 5ull;
    if ((v17 & 4) == 0) {
    u64 v32 = v17 - v;
    intptr_t n33 = n - 1;
    return ref_cy5_0(a, d, n33, s);
    } else {
    u64 v35 = v26 + 100ull;
    intptr_t n36 = n - 1;
    return ref_cy5_2(a, d, n36, v27);
    }
    } else {
    if ((s & 1) == 0) {
    u64 v42 = v17 * 5ull;
    u64 v43 = v + v16;
    u64 v44 = v42 + 100ull;
    intptr_t n45 = n - 2;
    return ref_cy5_2(a, d, n45, s);
    } else {
    u64 v47 = v17 | v;
    u64 v48 = v ^ v16;
    u64 v49 = v47 ^ 1000003ull;
    intptr_t n50 = n - 1;
    return ref_cy5_1(a, d, n50, v48);
    }
    }
    } else {
    if ((v17 & 2) == 0) {
    if ((v & 7) == 0) {
    u64 v60 = v17 | v;
    u64 v61 = v + s;
    intptr_t n62 = n - 3;
    return ref_cy5_2(a, d, n62, s);
    } else {
    u64 v64 = s - v17;
    intptr_t n65 = n - 1;
    return ref_cy5_2(a, d, n65, v16);
    }
    } else {
    u64 v67 = v17 * 3ull;
    if ((v16 & 128) == 0) {
    u64 v72 = s * v17;
    u64 v73 = v72 & 2ull;
    intptr_t n74 = n - 1;
    return ref_cy5_2(a, d, n74, v67);
    } else {
    u64 v76 = v17 ^ 1000003ull;
    u64 v77 = v + v16;
    u64 v78 = v77 * v;
    u64 v79 = v | 5ull;
    intptr_t n80 = n >> 2;
    u64 v81 = ref_cy5_2(a, d, n80, v78);
    u64 v82 = v79 ^ v17;
    intptr_t n83 = n - 3;
    return ref_cy5_2(a, d, n83, v77);
    }
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy5_2(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v85 = s * s;
    if ((v85 & 128) == 0) {
    u64 v90 = v - 5ull;
    intptr_t n91 = n - 1;
    return ref_cy5_0(a, d, n91, s);
    } else {
    u64 v93 = v | 2ull;
    u64 v94 = v85 - s;
    u64 v95 = s + s;
    u64 v96 = v94 * 2ull;
    ST(u64, d, n & 63, v);
    intptr_t n98 = n - 2;
    return ref_cy5_0(a, d, n98, v85);
    }
    }
out:;
    return s;
}
int64_t cy_5(const void *, void *, intptr_t);
static int64_t ref_cy_5(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy5_0(a, d, n, 1);
}
static u64 ref_cy6_0(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy6_1(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy6_2(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy6_3(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy6_4(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy6_0(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((v & 3) == 0) {
    u64 v5 = v | 3ull;
    u64 v6 = v5 | v;
    u64 v7 = v ^ 100ull;
    intptr_t n8 = n >> 2;
    u64 v9 = ref_cy6_4(a, d, n8, v6);
    u64 v10 = v5 * v9;
    intptr_t n11 = n - 1;
    return ref_cy6_0(a, d, n11, v7);
    } else {
    u64 v13 = v ^ v;
    u64 v14 = v13 | 31ull;
    u64 v15 = s + v;
    u64 v16 = v15 * v;
    ST(u64, d, n & 63, s);
    intptr_t n18 = n - 1;
    return ref_cy6_1(a, d, n18, s);
    }
    }
out:;
    return s;
}
static u64 ref_cy6_1(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v20 = s & 31ull;
    u64 v21 = v20 - 100ull;
    if ((v & 4) == 0) {
    u64 v26 = v21 ^ v20;
    u64 v27 = v21 * 1000003ull;
    if ((s & 64) == 0) {
    return v;
    } else {
    ST(u64, d, n & 63, v20);
    intptr_t n33 = n >> 2;
    u64 v34 = ref_cy6_1(a, d, n33, s);
    u64 v35 = v26 ^ v26;
    intptr_t n36 = n - 2;
    return ref_cy6_2(a, d, n36, s);
    }
    } else {
    if ((v20 & 128) == 0) {
    u64 v42 = v21 ^ 31ull;
    u64 v43 = v21 + 2ull;
    u64 v44 = v + v;
    intptr_t n45 = n - 3;
    return ref_cy6_2(a, d, n45, s);
    } else {
    u64 v47 = s - 100ull;
    u64 v48 = s & v20;
    u64 v49 = v21 + v48;
    intptr_t n50 = n - 1;
    return ref_cy6_2(a, d, n50, s);
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy6_2(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v52 = s | s;
    if ((v & 1) == 0) {
    u64 v57 = v52 ^ v52;
    u64 v58 = s & v57;
    if ((v52 & 64) == 0) {
    u64 v63 = s * v;
    u64 v64 = s | v;
    u64 v65 = v63 - 1000003ull;
    intptr_t n66 = n >> 2;
    u64 v67 = ref_cy6_0(a, d, n66, s);
    u64 v68 = s | v64;
    intptr_t n69 = n - 1;
    return ref_cy6_0(a, d, n69, s);
    } else {
    u64 v71 = v * 1000003ull;
    u64 v72 = s ^ v71;
    u64 v73 = v57 * v58;
    ST(u64, d, n & 63, v52);
    intptr_t n75 = n - 1;
    return ref_cy6_3(a, d, n75, v72);
    }
    } else {
    u64 v77 = v52 ^ v;
    if ((v52 & 64) == 0) {
    u64 v82 = v52 + 1000003ull;
    u64 v83 = v82 + s;
    intptr_t n84 = n - 2;
    return ref_cy6_3(a, d, n84, s);
    } else {
    u64 v86 = v52 & 100ull;
    u64 v87 = v | v52;
    intptr_t n88 = n - 3;
    return ref_cy6_0(a, d, n88, s);
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy6_3(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v90 = v - s;
    if ((v90 & 64) == 0) {
    u64 v95 = v - v90;
    u64 v96 = v95 & v;
    if ((v & 4) == 0) {
    u64 v101 = s + 3ull;
    u64 v102 = v90 * 2ull;
    u64 v103 = v96 - 1ull;
    intptr_t n104 = n >> 2;
    u64 v105 = ref_cy6_2(a, d, n104, v103);
    u64 v106 = s + 100ull;
    intptr_t n107 = n - 3;
    return ref_cy6_4(a, d, n107, v102);
    } else {
    u64 v109 = v90 | v95;
    intptr_t n110 = n - 1;
    return ref_cy6_4(a, d, n110, s);
    }
    } else {
    if ((s & 2) == 0) {
    u64 v116 = v90 - v;
    u64 v117 = v & v;
    u64 v118 = v ^ v;
    u64 v119 = v | 2ull;
    intptr_t n120 = n - 2;
    return ref_cy6_4(a, d, n120, v90);
    } else {
    u64 v122 = v - v;
    u64 v123 = v122 + v122;
    u64 v124 = v122 ^ 5ull;
    intptr_t n125 = n - 1;
    return ref_cy6_2(a, d, n125, v);
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy6_4(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((v & 2) == 0) {
    u64 v131 = v + v;
    u64 v132 = s & v131;
    u64 v133 = v131 | v132;
    u64 v134 = v131 & 1ull;
    intptr_t n135 = n - 2;
    return ref_cy6_0(a, d, n135, s);
    } else {
    u64 v137 = s + 31ull;
    u64 v138 = v137 | 31ull;
    u64 v139 = v138 * v137;
    intptr_t n140 = n >> 2;
    u64 v141 = ref_cy6_4(a, d, n140, s);
    u64 v142 = v139 | v138;
    intptr_t n143 = n - 1;
    return ref_cy6_0(a, d, n143, s);
    }
    }
out:;
    return s;
}
int64_t cy_6(const void *, void *, intptr_t);
static int64_t ref_cy_6(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy6_0(a, d, n, 1);
}
static u64 ref_cy7_0(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy7_1(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy7_2(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy7_3(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy7_0(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((v & 64) == 0) {
    if ((s & 2) == 0) {
    u64 v9 = e0 | e0;
    if ((v9 & 3) == 0) {
    u64 v14 = v + 1000003ull;
    u64 v15 = e0 | 3ull;
    u64 v16 = v9 - 2ull;
    intptr_t n17 = n - 2;
    return ref_cy7_1(a, d, n17, s, e0);
    } else {
    u64 v19 = v ^ 2ull;
    u64 v20 = e0 * 5ull;
    intptr_t n21 = n - 2;
    return ref_cy7_1(a, d, n21, v20, v9);
    }
    } else {
    u64 v23 = v & s;
    u64 v24 = s ^ e0;
    if ((e0 & 4) == 0) {
    u64 v29 = v24 * v23;
    intptr_t n30 = n - 1;
    return ref_cy7_1(a, d, n30, s, v23);
    } else {
    intptr_t n32 = n - 3;
    return ref_cy7_1(a, d, n32, v24, e0);
    }
    }
    } else {
    u64 v34 = s * v;
    u64 v35 = v34 + 3ull;
    if ((v & 1) == 0) {
    u64 v40 = v34 | 2ull;
    intptr_t n41 = n >> 2;
    u64 v42 = ref_cy7_1(a, d, n41, s, e0);
    u64 v43 = v42 + 100ull;
    intptr_t n44 = n - 2;
    return ref_cy7_1(a, d, n44, s, v34);
    } else {
    if ((v & 4) == 0) {
    u64 v50 = e0 * 1ull;
    intptr_t n51 = n - 3;
    return ref_cy7_1(a, d, n51, v, e0);
    } else {
    u64 v53 = v * 5ull;
    u64 v54 = v34 ^ 2ull;
    u64 v55 = s | 100ull;
    intptr_t n56 = n >> 2;
    u64 v57 = ref_cy7_0(a, d, n56, v54, v);
    u64 v58 = v53 | 3ull;
    intptr_t n59 = n - 1;
    return ref_cy7_0(a, d, n59, s, e0);
    }
    }
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy7_1(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v61 = s * v;
    if ((v & 3) == 0) {
    u64 v66 = s + 31ull;
    u64 v67 = e0 - v61;
    if ((v & 2) == 0) {
    u64 v72 = v66 ^ v61;
    u64 v73 = v67 + s;
    u64 v74 = v + v72;
    ST(u64, d, n & 63, e0);
    intptr_t n76 = n - 1;
    return ref_cy7_2(a, d, n76, v74, e0);
    } else {
    u64 v78 = v + e0;
    intptr_t n79 = n - 2;
    return ref_cy7_2(a, d, n79, v, e0);
    }
    } else {
    u64 v81 = v61 ^ v61;
    if ((v61 & 1) == 0) {
    intptr_t n86 = n - 1;
    return ref_cy7_2(a, d, n86, s, s);
    } else {
    u64 v88 = v ^ v61;
    u64 v89 = e0 | 1000003ull;
    u64 v90 = v89 ^ 2ull;
    u64 v91 = v * s;
    intptr_t n92 = n - 2;
    return ref_cy7_2(a, d, n92, s, v91);
    }
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy7_2(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v94 = s * e0;
    if ((e0 & 2) == 0) {
    u64 v99 = s & e0;
    u64 v100 = v94 * v99;
    u64 v101 = v100 | s;
    ST(u64, d, n & 63, v100);
    intptr_t n103 = n - 1;
    return ref_cy7_3(a, d, n103, s, v99);
    } else {
    if ((v94 & 4) == 0) {
    u64 v109 = v94 * v94;
    u64 v110 = e0 * v;
    u64 v111 = v ^ 5ull;
    intptr_t n112 = n - 2;
    return ref_cy7_3(a, d, n112, v110, s);
    } else {
    u64 v114 = s - 5ull;
    u64 v115 = v114 + v114;
    u64 v116 = v114 + 1ull;
    intptr_t n117 = n - 3;
    return ref_cy7_3(a, d, n117, v94, v116);
    }
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy7_3(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v119 = e0 * 31ull;
    u64 v120 = v | 100ull;
    if ((e0 & 64) == 0) {
    u64 v125 = v - v119;
    u64 v126 = v ^ e0;
    if ((s & 2) == 0) {
    u64 v131 = v119 * 1000003ull;
    intptr_t n132 = n - 3;
    return ref_cy7_0(a, d, n132, v119, v126);
    } else {
    u64 v134 = v ^ v126;
    u64 v135 = v126 - e0;
    u64 v136 = v120 + 1000003ull;
    u64 v137 = v136 ^ 1000003ull;
    intptr_t n138 = n - 1;
    return ref_cy7_0(a, d, n138, v135, e0);
    }
    } else {
    if ((v119 & 7) == 0) {
    u64 v144 = v | v120;
    ST(u64, d, n & 63, v144);
    intptr_t n146 = n - 3;
    return ref_cy7_2(a, d, n146, s, e0);
    } else {
    u64 v148 = s + e0;
    u64 v149 = v * s;
    ST(u64, d, n & 63, v119);
    intptr_t n151 = n >> 2;
    u64 v152 = ref_cy7_1(a, d, n151, s, e0);
    u64 v153 = v148 ^ 1000003ull;
    intptr_t n154 = n - 1;
    return ref_cy7_0(a, d, n154, s, e0);
    }
    }
    }
out:;
    return (s + e0);
}
int64_t cy_7(const void *, void *, intptr_t);
static int64_t ref_cy_7(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy7_0(a, d, n, 1, 2);
}
static u64 ref_cy8_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy8_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy8_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy8_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v1 = s | 1000003ull;
    if ((v & 3) == 0) {
    if ((e3 & 64) == 0) {
    u64 v10 = e2 & 31ull;
    u64 v11 = e2 + 1ull;
    u64 v12 = v11 ^ v10;
    intptr_t n13 = n - 1;
    return ref_cy8_1(a, d, n13, v, e0, e1, e2, e3);
    } else {
    if ((v & 64) == 0) {
    u64 v19 = v1 | 3ull;
    u64 v20 = v19 | 3ull;
    u64 v21 = e1 | s;
    u64 v22 = v19 * v1;
    intptr_t n23 = n - 3;
    return ref_cy8_1(a, d, n23, s, v21, v20, v1, e3);
    } else {
    u64 v25 = e3 | e1;
    u64 v26 = e2 + v1;
    u64 v27 = e3 & e2;
    u64 v28 = e1 & 3ull;
    intptr_t n29 = n - 1;
    return ref_cy8_1(a, d, n29, s, e0, e1, v28, s);
    }
    }
    } else {
    if ((s & 128) == 0) {
    intptr_t n35 = n - 1;
    return ref_cy8_1(a, d, n35, s, v1, e3, e2, e3);
    } else {
    if ((e3 & 64) == 0) {
    u64 v41 = v ^ 2ull;
    u64 v42 = v1 ^ 1ull;
    u64 v43 = v | v41;
    u64 v44 = e3 - v;
    intptr_t n45 = n - 2;
    return ref_cy8_1(a, d, n45, e0, v42, e1, e2, e3);
    } else {
    u64 v47 = v1 + e0;
    u64 v48 = v47 + e3;
    u64 v49 = v1 - s;
    intptr_t n50 = n - 1;
    return ref_cy8_1(a, d, n50, s, e0, v47, s, e3);
    }
    }
    }
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
static u64 ref_cy8_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((s & 1) == 0) {
    u64 v56 = v & 3ull;
    if ((e1 & 4) == 0) {
    u64 v61 = v + v;
    u64 v62 = e3 & e0;
    u64 v63 = v61 - 1ull;
    ST(u64, d, n & 63, e0);
    intptr_t n65 = n - 1;
    return ref_cy8_2(a, d, n65, s, e3, e1, v56, v63);
    } else {
    u64 v67 = e3 | e1;
    u64 v68 = e1 & e2;
    ST(u64, d, n & 63, s);
    intptr_t n70 = n - 2;
    return ref_cy8_2(a, d, n70, e1, e3, v68, e2, v);
    }
    } else {
    u64 v72 = e1 & 1ull;
    if ((e0 & 2) == 0) {
    u64 v77 = e1 - 100ull;
    u64 v78 = s ^ v72;
    u64 v79 = v | v78;
    intptr_t n80 = n >> 2;
    u64 v81 = ref_cy8_2(a, d, n80, s, e0, e0, e2, v77);
    u64 v82 = v79 | e2;
    intptr_t n83 = n - 2;
    return ref_cy8_2(a, d, n83, s, e3, e1, e2, e0);
    } else {
    u64 v85 = v ^ s;
    u64 v86 = e0 * e2;
    intptr_t n87 = n >> 2;
    u64 v88 = ref_cy8_1(a, d, n87, e1, v, e2, e2, e3);
    u64 v89 = v72 | e2;
    return v86;
    }
    }
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
static u64 ref_cy8_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v90 = e0 & e2;
    if ((v90 & 128) == 0) {
    if ((e2 & 3) == 0) {
    if ((e1 & 64) == 0) {
    u64 v103 = v * v;
    ST(u64, d, n & 63, v90);
    intptr_t n105 = n - 2;
    return ref_cy8_0(a, d, n105, s, v90, v90, e2, s);
    } else {
    u64 v107 = s - e1;
    u64 v108 = e2 & 100ull;
    intptr_t n109 = n - 3;
    return ref_cy8_0(a, d, n109, s, e0, e0, e0, v108);
    }
    } else {
    if ((e3 & 64) == 0) {
    u64 v115 = e1 ^ e0;
    u64 v116 = v - 100ull;
    u64 v117 = v * v90;
    intptr_t n118 = n - 1;
    return ref_cy8_0(a, d, n118, s, e2, e1, e2, v90);
    } else {
    u64 v120 = e1 - 1ull;
    u64 v121 = e0 + v90;
    intptr_t n122 = n - 2;
    return ref_cy8_0(a, d, n122, v120, e0, e0, s, v);
    }
    }
    } else {
    if ((v & 7) == 0) {
    u64 v128 = e3 & 100ull;
    if ((v & 4) == 0) {
    ST(u64, d, n & 63, e0);
    intptr_t n134 = n >> 2;
    u64 v135 = ref_cy8_1(a, d, n134, v, e0, v, e2, e3);
    u64 v136 = v + e2;
    intptr_t n137 = n - 1;
    return ref_cy8_1(a, d, n137, s, v136, v90, e2, e3);
    } else {
    u64 v139 = v * e2;
    u64 v140 = v90 & 3ull;
    u64 v141 = e2 | v90;
    ST(u64, d, n & 63, e2);
    intptr_t n143 = n - 1;
    return ref_cy8_0(a, d, n143, e1, e0, e1, s, e3);
    }
    } else {
    u64 v145 = s + 100ull;
    u64 v146 = v + v;
    if ((e2 & 1) == 0) {
    u64 v151 = v + v146;
    u64 v152 = v146 ^ e0;
    intptr_t n153 = n >> 2;
    u64 v154 = ref_cy8_1(a, d, n153, e2, e0, e1, e2, e1);
    u64 v155 = v145 | e1;
    intptr_t n156 = n - 3;
    return ref_cy8_0(a, d, n156, e3, e0, v, v151, e3);
    } else {
    u64 v158 = v146 | e2;
    u64 v159 = v158 | 1000003ull;
    intptr_t n160 = n - 3;
    return ref_cy8_0(a, d, n160, s, e0, v145, v159, e1);
    }
    }
    }
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
int64_t cy_8(const void *, void *, intptr_t);
static int64_t ref_cy_8(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy8_0(a, d, n, 1, 2, 5, 8, 11);
}
static u64 ref_cy9_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy9_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy9_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy9_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v1 = e1 + v;
    if ((e1 & 4) == 0) {
    u64 v6 = e1 - v;
    ST(u64, d, n & 63, v6);
    intptr_t n8 = n >> 2;
    u64 v9 = ref_cy9_0(a, d, n8, s, e1, e1);
    u64 v10 = v6 + e0;
    intptr_t n11 = n - 1;
    return ref_cy9_1(a, d, n11, v, e0, e1);
    } else {
    if ((v & 3) == 0) {
    if ((v & 4) == 0) {
    u64 v21 = v - v;
    ST(u64, d, n & 63, v);
    intptr_t n23 = n - 1;
    return ref_cy9_1(a, d, n23, s, e0, e1);
    } else {
    u64 v25 = s | 100ull;
    u64 v26 = s + s;
    ST(u64, d, n & 63, s);
    intptr_t n28 = n - 1;
    return ref_cy9_1(a, d, n28, v26, e1, v);
    }
    } else {
    if ((v1 & 3) == 0) {
    ST(u64, d, n & 63, v);
    intptr_t n35 = n - 1;
    return ref_cy9_1(a, d, n35, e1, e0, v1);
    } else {
    u64 v37 = e1 + v;
    u64 v38 = v1 * 2ull;
    u64 v39 = v38 - 1000003ull;
    ST(u64, d, n & 63, v);
    intptr_t n41 = n >> 2;
    u64 v42 = ref_cy9_2(a, d, n41, s, e0, v1);
    u64 v43 = v42 & 1000003ull;
    intptr_t n44 = n - 2;
    return ref_cy9_2(a, d, n44, v39, e0, e1);
    }
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy9_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v46 = v * 2ull;
    u64 v47 = e1 - v46;
    if ((v46 & 4) == 0) {
    u64 v52 = e1 & v47;
    u64 v53 = e1 * 3ull;
    if ((s & 1) == 0) {
    u64 v58 = e0 | s;
    u64 v59 = v46 & e1;
    ST(u64, d, n & 63, v52);
    intptr_t n61 = n - 3;
    return ref_cy9_0(a, d, n61, v59, v46, e1);
    } else {
    u64 v63 = v * v46;
    ST(u64, d, n & 63, v53);
    intptr_t n65 = n >> 2;
    u64 v66 = ref_cy9_2(a, d, n65, s, v46, v46);
    u64 v67 = v63 & v66;
    intptr_t n68 = n - 2;
    return ref_cy9_2(a, d, n68, s, s, v66);
    }
    } else {
    u64 v70 = e0 * 3ull;
    if ((v & 128) == 0) {
    u64 v75 = v47 + s;
    u64 v76 = v46 + e1;
    u64 v77 = e1 + v;
    intptr_t n78 = n - 1;
    return ref_cy9_2(a, d, n78, s, v75, e1);
    } else {
    u64 v80 = e0 - s;
    u64 v81 = e1 * v46;
    intptr_t n82 = n - 3;
    return ref_cy9_1(a, d, n82, v81, e1, e1);
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy9_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v84 = e1 + s;
    if ((s & 128) == 0) {
    u64 v89 = v * 100ull;
    u64 v90 = v & 1ull;
    u64 v91 = e0 & 1000003ull;
    return e1;
    } else {
    u64 v92 = v * e1;
    u64 v93 = e1 - e0;
    ST(u64, d, n & 63, v92);
    intptr_t n95 = n - 3;
    return ref_cy9_0(a, d, n95, e0, v84, v84);
    }
    }
out:;
    return ((s + e0) ^ e1);
}
int64_t cy_9(const void *, void *, intptr_t);
static int64_t ref_cy_9(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy9_0(a, d, n, 1, 2, 5);
}
static u64 ref_cy10_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy10_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy10_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3);
static u64 ref_cy10_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v1 = e0 - 1ull;
    u64 v2 = v1 ^ 3ull;
    u64 v3 = v ^ v1;
    u64 v4 = v | 31ull;
    intptr_t n5 = n - 1;
    return ref_cy10_1(a, d, n5, v3, v, v2, v2, e3);
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
static u64 ref_cy10_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((e0 & 3) == 0) {
    u64 v11 = e3 & 1000003ull;
    if ((e3 & 4) == 0) {
    intptr_t n16 = n >> 2;
    u64 v17 = ref_cy10_0(a, d, n16, s, s, e0, e1, e0);
    u64 v18 = e2 & v;
    intptr_t n19 = n - 1;
    return ref_cy10_1(a, d, n19, s, e3, e3, e2, e3);
    } else {
    u64 v21 = e1 - e3;
    u64 v22 = e1 * 1ull;
    u64 v23 = e0 - v22;
    u64 v24 = e2 - 1ull;
    ST(u64, d, n & 63, v11);
    intptr_t n26 = n - 1;
    return ref_cy10_0(a, d, n26, v24, e0, e1, s, v24);
    }
    } else {
    u64 v28 = e1 * e2;
    if ((v & 3) == 0) {
    u64 v33 = e2 - 1ull;
    u64 v34 = v28 - e0;
    intptr_t n35 = n - 3;
    return ref_cy10_2(a, d, n35, e1, e0, e0, v33, e2);
    } else {
    u64 v37 = e3 - s;
    u64 v38 = e2 & v;
    intptr_t n39 = n - 3;
    return ref_cy10_2(a, d, n39, v38, e0, s, e2, e3);
    }
    }
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
static u64 ref_cy10_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, u64 e2, u64 e3) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((e0 & 2) == 0) {
    u64 v45 = v | v;
    u64 v46 = v45 | e1;
    return s;
    } else {
    u64 v47 = e1 ^ e0;
    if ((v & 64) == 0) {
    u64 v52 = e1 & e2;
    u64 v53 = e3 ^ 1000003ull;
    u64 v54 = e2 ^ 100ull;
    intptr_t n55 = n - 1;
    return ref_cy10_2(a, d, n55, s, s, e1, e2, s);
    } else {
    u64 v57 = e3 & v47;
    ST(u64, d, n & 63, s);
    intptr_t n59 = n - 1;
    return ref_cy10_0(a, d, n59, s, e0, e1, e2, e3);
    }
    }
    }
out:;
    return ((((s + e0) ^ e1) + e2) ^ e3);
}
int64_t cy_10(const void *, void *, intptr_t);
static int64_t ref_cy_10(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy10_0(a, d, n, 1, 2, 5, 8, 11);
}
static u64 ref_cy11_0(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy11_1(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy11_2(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy11_0(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((v & 2) == 0) {
    u64 v5 = s * v;
    if ((v & 1) == 0) {
    u64 v10 = s - v5;
    intptr_t n11 = n >> 2;
    u64 v12 = ref_cy11_2(a, d, n11, s, v10);
    u64 v13 = v10 - s;
    intptr_t n14 = n - 2;
    return ref_cy11_1(a, d, n14, v10, v5);
    } else {
    u64 v16 = s - 2ull;
    u64 v17 = v16 - v;
    u64 v18 = v16 ^ v;
    intptr_t n19 = n - 1;
    return ref_cy11_1(a, d, n19, s, e0);
    }
    } else {
    u64 v21 = s - e0;
    u64 v22 = v21 * 3ull;
    if ((v22 & 1) == 0) {
    u64 v27 = v21 & 1000003ull;
    u64 v28 = v - v21;
    ST(u64, d, n & 63, v27);
    intptr_t n30 = n - 1;
    return ref_cy11_1(a, d, n30, e0, v21);
    } else {
    u64 v32 = e0 * v;
    u64 v33 = v22 ^ s;
    u64 v34 = v22 * 2ull;
    intptr_t n35 = n - 1;
    return ref_cy11_1(a, d, n35, v, s);
    }
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy11_1(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((s & 4) == 0) {
    u64 v41 = e0 - 1ull;
    ST(u64, d, n & 63, v41);
    intptr_t n43 = n - 1;
    return ref_cy11_2(a, d, n43, e0, v41);
    } else {
    u64 v45 = s & 2ull;
    u64 v46 = v45 * v;
    u64 v47 = e0 & s;
    ST(u64, d, n & 63, e0);
    intptr_t n49 = n >> 2;
    u64 v50 = ref_cy11_1(a, d, n49, s, v45);
    u64 v51 = v50 & 1ull;
    intptr_t n52 = n - 1;
    return ref_cy11_2(a, d, n52, s, v50);
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy11_2(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v54 = e0 + v;
    u64 v55 = s & s;
    if ((e0 & 4) == 0) {
    if ((e0 & 4) == 0) {
    intptr_t n64 = n >> 2;
    u64 v65 = ref_cy11_0(a, d, n64, v54, e0);
    u64 v66 = v55 + 5ull;
    intptr_t n67 = n - 1;
    return ref_cy11_0(a, d, n67, v65, v65);
    } else {
    u64 v69 = v - v;
    u64 v70 = v55 + 31ull;
    u64 v71 = e0 | e0;
    intptr_t n72 = n - 2;
    return ref_cy11_0(a, d, n72, s, e0);
    }
    } else {
    u64 v74 = v55 ^ v54;
    u64 v75 = e0 | 100ull;
    if ((e0 & 7) == 0) {
    intptr_t n80 = n - 1;
    return ref_cy11_0(a, d, n80, s, e0);
    } else {
    u64 v82 = v75 ^ v54;
    u64 v83 = s ^ 5ull;
    u64 v84 = v54 ^ v;
    intptr_t n85 = n >> 2;
    u64 v86 = ref_cy11_0(a, d, n85, s, e0);
    u64 v87 = v84 * v83;
    intptr_t n88 = n - 2;
    return ref_cy11_0(a, d, n88, v87, e0);
    }
    }
    }
out:;
    return (s + e0);
}
int64_t cy_11(const void *, void *, intptr_t);
static int64_t ref_cy_11(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy11_0(a, d, n, 1, 2);
}
static u64 ref_cy12_0(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy12_1(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy12_2(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy12_3(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy12_4(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy12_0(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = v + v;
    if ((v1 & 4) == 0) {
    u64 v6 = v * 2ull;
    u64 v7 = s - v1;
    u64 v8 = v1 - v1;
    intptr_t n9 = n >> 2;
    u64 v10 = ref_cy12_3(a, d, n9, s);
    u64 v11 = v6 * s;
    intptr_t n12 = n - 1;
    return ref_cy12_1(a, d, n12, v6);
    } else {
    u64 v14 = v1 ^ s;
    u64 v15 = v1 | v;
    if ((s & 4) == 0) {
    u64 v20 = v ^ 3ull;
    u64 v21 = v1 + 100ull;
    ST(u64, d, n & 63, v1);
    intptr_t n23 = n - 1;
    return ref_cy12_1(a, d, n23, s);
    } else {
    u64 v25 = v14 & s;
    u64 v26 = s + s;
    if ((v26 & 7) == 0) {
    u64 v31 = v14 | 2ull;
    u64 v32 = v26 ^ 3ull;
    u64 v33 = s * 31ull;
    u64 v34 = v14 + v14;
    intptr_t n35 = n - 3;
    return ref_cy12_1(a, d, n35, v32);
    } else {
    ST(u64, d, n & 63, v1);
    intptr_t n38 = n - 1;
    return ref_cy12_1(a, d, n38, v26);
    }
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy12_1(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((v & 1) == 0) {
    if ((s & 4) == 0) {
    u64 v48 = v + s;
    intptr_t n49 = n - 2;
    return ref_cy12_1(a, d, n49, s);
    } else {
    u64 v51 = s - s;
    u64 v52 = v51 * v51;
    if ((s & 4) == 0) {
    u64 v57 = v52 ^ v51;
    u64 v58 = v52 | v;
    ST(u64, d, n & 63, v);
    intptr_t n60 = n - 3;
    return ref_cy12_2(a, d, n60, v);
    } else {
    u64 v62 = v51 + v52;
    u64 v63 = s | v62;
    intptr_t n64 = n - 3;
    return ref_cy12_4(a, d, n64, v51);
    }
    }
    } else {
    u64 v66 = s | s;
    u64 v67 = s ^ s;
    if ((v67 & 64) == 0) {
    u64 v72 = v - v;
    if ((v72 & 2) == 0) {
    u64 v77 = v66 & 1ull;
    return v72;
    } else {
    u64 v78 = v66 | 1ull;
    u64 v79 = v66 * v72;
    intptr_t n80 = n - 3;
    return ref_cy12_2(a, d, n80, v72);
    }
    } else {
    if ((v67 & 7) == 0) {
    intptr_t n86 = n >> 2;
    u64 v87 = ref_cy12_4(a, d, n86, v66);
    u64 v88 = v67 ^ 1000003ull;
    intptr_t n89 = n - 1;
    return ref_cy12_2(a, d, n89, s);
    } else {
    u64 v91 = v & v66;
    u64 v92 = v91 - 5ull;
    ST(u64, d, n & 63, v);
    intptr_t n94 = n >> 2;
    u64 v95 = ref_cy12_2(a, d, n94, s);
    u64 v96 = v92 | v67;
    intptr_t n97 = n - 2;
    return ref_cy12_2(a, d, n97, s);
    }
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy12_2(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v99 = s + 1ull;
    if ((s & 7) == 0) {
    if ((v99 & 1) == 0) {
    u64 v108 = v99 + 31ull;
    u64 v109 = v108 ^ v;
    u64 v110 = v109 ^ 1ull;
    intptr_t n111 = n >> 2;
    u64 v112 = ref_cy12_4(a, d, n111, v110);
    u64 v113 = v109 | v110;
    intptr_t n114 = n - 1;
    return ref_cy12_3(a, d, n114, s);
    } else {
    u64 v116 = s & v99;
    u64 v117 = s | 31ull;
    u64 v118 = v99 & 1ull;
    intptr_t n119 = n - 2;
    return ref_cy12_0(a, d, n119, v118);
    }
    } else {
    u64 v121 = s | v;
    intptr_t n122 = n - 2;
    return ref_cy12_3(a, d, n122, s);
    }
    }
out:;
    return s;
}
static u64 ref_cy12_3(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((s & 4) == 0) {
    if ((s & 1) == 0) {
    intptr_t n132 = n >> 2;
    u64 v133 = ref_cy12_3(a, d, n132, s);
    u64 v134 = v - v133;
    return v133;
    } else {
    u64 v135 = s ^ v;
    u64 v136 = v ^ 5ull;
    u64 v137 = s + s;
    intptr_t n138 = n - 3;
    return ref_cy12_4(a, d, n138, s);
    }
    } else {
    if ((s & 3) == 0) {
    u64 v144 = v | 2ull;
    ST(u64, d, n & 63, v);
    intptr_t n146 = n >> 2;
    u64 v147 = ref_cy12_3(a, d, n146, s);
    u64 v148 = v144 - 31ull;
    intptr_t n149 = n - 2;
    return ref_cy12_2(a, d, n149, s);
    } else {
    u64 v151 = v * v;
    intptr_t n152 = n - 2;
    return ref_cy12_4(a, d, n152, v151);
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy12_4(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v154 = s * s;
    u64 v155 = s + v;
    if ((v & 128) == 0) {
    u64 v160 = v + 31ull;
    intptr_t n161 = n >> 2;
    u64 v162 = ref_cy12_1(a, d, n161, v154);
    u64 v163 = v ^ 1000003ull;
    intptr_t n164 = n - 2;
    return ref_cy12_3(a, d, n164, s);
    } else {
    u64 v166 = s ^ 100ull;
    u64 v167 = v155 ^ v166;
    ST(u64, d, n & 63, v155);
    intptr_t n169 = n >> 2;
    u64 v170 = ref_cy12_4(a, d, n169, v167);
    u64 v171 = v154 ^ 31ull;
    return v166;
    }
    }
out:;
    return s;
}
int64_t cy_12(const void *, void *, intptr_t);
static int64_t ref_cy_12(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy12_0(a, d, n, 1);
}
static u64 ref_cy13_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy13_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy13_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy13_3(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1);
static u64 ref_cy13_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((v & 3) == 0) {
    u64 v5 = e0 ^ 1ull;
    if ((s & 3) == 0) {
    u64 v10 = v - v5;
    u64 v11 = v10 ^ 2ull;
    intptr_t n12 = n - 1;
    return ref_cy13_1(a, d, n12, s, e0, e1);
    } else {
    u64 v14 = v ^ 1ull;
    u64 v15 = v14 - e0;
    return s;
    }
    } else {
    u64 v16 = v - 3ull;
    u64 v17 = e0 + v;
    if ((v & 64) == 0) {
    u64 v22 = v17 - v16;
    u64 v23 = v17 + 3ull;
    u64 v24 = e0 & v23;
    intptr_t n25 = n - 1;
    return ref_cy13_2(a, d, n25, v16, v, e1);
    } else {
    u64 v27 = e0 * 2ull;
    u64 v28 = e1 ^ v;
    intptr_t n29 = n >> 2;
    u64 v30 = ref_cy13_1(a, d, n29, e1, e1, v);
    u64 v31 = v27 & v28;
    intptr_t n32 = n - 3;
    return ref_cy13_0(a, d, n32, v31, v, v16);
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy13_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((e1 & 128) == 0) {
    if ((e0 & 1) == 0) {
    u64 v42 = e1 - e0;
    intptr_t n43 = n >> 2;
    u64 v44 = ref_cy13_1(a, d, n43, e1, e0, v);
    u64 v45 = s & s;
    intptr_t n46 = n - 1;
    return ref_cy13_2(a, d, n46, v45, e0, v44);
    } else {
    u64 v48 = e1 + v;
    intptr_t n49 = n >> 2;
    u64 v50 = ref_cy13_0(a, d, n49, e1, v, v);
    u64 v51 = v48 & 2ull;
    intptr_t n52 = n - 1;
    return ref_cy13_3(a, d, n52, s, e1, e1);
    }
    } else {
    u64 v54 = v + 100ull;
    u64 v55 = v - s;
    if ((e0 & 128) == 0) {
    u64 v60 = e0 * 1000003ull;
    u64 v61 = e1 & 5ull;
    intptr_t n62 = n - 1;
    return ref_cy13_3(a, d, n62, s, v55, v54);
    } else {
    u64 v64 = v54 & e1;
    u64 v65 = s & v64;
    u64 v66 = v55 | v;
    intptr_t n67 = n - 1;
    return ref_cy13_0(a, d, n67, e1, v, v65);
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy13_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((s & 128) == 0) {
    if ((e1 & 7) == 0) {
    u64 v77 = s + 31ull;
    u64 v78 = v - v77;
    intptr_t n79 = n - 3;
    return ref_cy13_3(a, d, n79, v77, v, v);
    } else {
    u64 v81 = e1 & e0;
    intptr_t n82 = n - 1;
    return ref_cy13_2(a, d, n82, e1, e0, e1);
    }
    } else {
    u64 v84 = v * v;
    if ((v & 4) == 0) {
    u64 v89 = v84 | e1;
    u64 v90 = v89 ^ s;
    ST(u64, d, n & 63, v);
    intptr_t n92 = n - 1;
    return ref_cy13_3(a, d, n92, s, v, v84);
    } else {
    u64 v94 = v ^ s;
    u64 v95 = v84 & 2ull;
    u64 v96 = s + e0;
    intptr_t n97 = n >> 2;
    u64 v98 = ref_cy13_1(a, d, n97, v96, v, v);
    u64 v99 = v & e0;
    return v96;
    }
    }
    }
out:;
    return ((s + e0) ^ e1);
}
static u64 ref_cy13_3(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v100 = v | 100ull;
    u64 v101 = s - 5ull;
    ST(u64, d, n & 63, v101);
    intptr_t n103 = n - 2;
    return ref_cy13_3(a, d, n103, s, e0, v);
    }
out:;
    return ((s + e0) ^ e1);
}
int64_t cy_13(const void *, void *, intptr_t);
static int64_t ref_cy_13(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy13_0(a, d, n, 1, 2, 5);
}
static u64 ref_cy14_0(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy14_1(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy14_2(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy14_3(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy14_4(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy14_0(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((s & 3) == 0) {
    u64 v5 = s - s;
    u64 v6 = v - 100ull;
    u64 v7 = s * v;
    intptr_t n8 = n - 1;
    return ref_cy14_1(a, d, n8, v);
    } else {
    u64 v10 = s | s;
    u64 v11 = v10 - s;
    intptr_t n12 = n - 3;
    return ref_cy14_1(a, d, n12, s);
    }
    }
out:;
    return s;
}
static u64 ref_cy14_1(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v14 = s & s;
    u64 v15 = s - s;
    if ((v15 & 128) == 0) {
    u64 v20 = v ^ s;
    u64 v21 = s + 1000003ull;
    if ((v20 & 2) == 0) {
    u64 v26 = v15 - s;
    u64 v27 = v20 - 1000003ull;
    u64 v28 = v21 - v14;
    intptr_t n29 = n >> 2;
    u64 v30 = ref_cy14_2(a, d, n29, v14);
    u64 v31 = v & 1ull;
    intptr_t n32 = n - 2;
    return ref_cy14_2(a, d, n32, v20);
    } else {
    intptr_t n34 = n >> 2;
    u64 v35 = ref_cy14_0(a, d, n34, v);
    u64 v36 = v20 + v;
    intptr_t n37 = n - 2;
    return ref_cy14_3(a, d, n37, s);
    }
    } else {
    u64 v39 = s + 31ull;
    u64 v40 = v15 * v14;
    if ((s & 2) == 0) {
    u64 v45 = v15 ^ 5ull;
    intptr_t n46 = n - 1;
    return ref_cy14_2(a, d, n46, v39);
    } else {
    u64 v48 = v40 ^ 2ull;
    u64 v49 = v40 - v14;
    u64 v50 = v15 | 5ull;
    intptr_t n51 = n >> 2;
    u64 v52 = ref_cy14_4(a, d, n51, v);
    u64 v53 = v15 - v40;
    intptr_t n54 = n - 1;
    return ref_cy14_4(a, d, n54, v48);
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy14_2(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v56 = v + s;
    if ((v56 & 1) == 0) {
    u64 v61 = s - v56;
    u64 v62 = v56 * v56;
    intptr_t n63 = n - 3;
    return ref_cy14_1(a, d, n63, v61);
    } else {
    u64 v65 = v56 * 2ull;
    u64 v66 = v56 + 100ull;
    u64 v67 = v56 * v;
    u64 v68 = v65 - 31ull;
    intptr_t n69 = n - 1;
    return ref_cy14_3(a, d, n69, v67);
    }
    }
out:;
    return s;
}
static u64 ref_cy14_3(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v71 = v + 1000003ull;
    u64 v72 = v | v71;
    if ((v & 3) == 0) {
    u64 v77 = v72 - v71;
    ST(u64, d, n & 63, v71);
    intptr_t n79 = n - 1;
    return ref_cy14_4(a, d, n79, s);
    } else {
    u64 v81 = v72 - v72;
    ST(u64, d, n & 63, v81);
    intptr_t n83 = n - 3;
    return ref_cy14_4(a, d, n83, s);
    }
    }
out:;
    return s;
}
static u64 ref_cy14_4(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v85 = s - s;
    u64 v86 = s - 5ull;
    if ((v85 & 3) == 0) {
    u64 v91 = v86 + s;
    u64 v92 = v91 | 1ull;
    if ((v85 & 64) == 0) {
    u64 v97 = v91 - s;
    u64 v98 = v | 1000003ull;
    u64 v99 = v98 - 2ull;
    intptr_t n100 = n - 2;
    return ref_cy14_3(a, d, n100, s);
    } else {
    intptr_t n102 = n - 3;
    return ref_cy14_1(a, d, n102, s);
    }
    } else {
    u64 v104 = v85 + v;
    u64 v105 = v104 * s;
    if ((v105 & 7) == 0) {
    u64 v110 = v86 | 1000003ull;
    u64 v111 = v85 & v86;
    intptr_t n112 = n - 3;
    return ref_cy14_0(a, d, n112, v105);
    } else {
    u64 v114 = v86 & 5ull;
    u64 v115 = v105 ^ v114;
    ST(u64, d, n & 63, v115);
    intptr_t n117 = n - 3;
    return ref_cy14_1(a, d, n117, s);
    }
    }
    }
out:;
    return s;
}
int64_t cy_14(const void *, void *, intptr_t);
static int64_t ref_cy_14(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy14_0(a, d, n, 1);
}
static u64 ref_cy15_0(const void *a, void *d, intptr_t n, u64 s, double x);
static u64 ref_cy15_1(const void *a, void *d, intptr_t n, u64 s, double x);
static u64 ref_cy15_2(const void *a, void *d, intptr_t n, u64 s, double x);
static u64 ref_cy15_0(const void *a, void *d, intptr_t n, u64 s, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    intptr_t n1 = n - 1;
    double f3 = CN(x * 1.5);
    return ref_cy15_2(a, d, n1, v, f3);
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return s ^ bx;
}
static u64 ref_cy15_1(const void *a, void *d, intptr_t n, u64 s, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v4 = v * 31ull;
    if ((s & 2) == 0) {
    if ((s & 128) == 0) {
    intptr_t n13 = n - 1;
    return ref_cy15_1(a, d, n13, s, x);
    } else {
    intptr_t n15 = n - 1;
    double f17 = CN(x * 0.5);
    return ref_cy15_2(a, d, n15, s, f17);
    }
    } else {
    u64 v18 = v * 1000003ull;
    if ((s & 2) == 0) {
    u64 v23 = s - v;
    u64 v24 = v4 + v;
    intptr_t n25 = n >> 2;
    double f27 = CN(x - 0.5);
    u64 v26 = ref_cy15_2(a, d, n25, v, f27);
    u64 v28 = v24 + 31ull;
    intptr_t n29 = n - 3;
    return ref_cy15_2(a, d, n29, v28, x);
    } else {
    u64 v31 = v * 5ull;
    u64 v32 = v31 - v;
    intptr_t n33 = n - 1;
    return ref_cy15_2(a, d, n33, s, x);
    }
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return s ^ bx;
}
static u64 ref_cy15_2(const void *a, void *d, intptr_t n, u64 s, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v35 = v & 1ull;
    u64 v36 = v * v;
    u64 v37 = v36 - v;
    u64 v38 = s & v36;
    return v38;
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return s ^ bx;
}
int64_t cy_15(const void *, void *, intptr_t);
static int64_t ref_cy_15(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy15_0(a, d, n, 1, 1.0);
}
static u64 ref_cy16_0(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy16_1(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy16_2(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy16_0(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = v ^ v;
    if ((v1 & 4) == 0) {
    u64 v6 = v + s;
    u64 v7 = v6 ^ s;
    ST(u64, d, n & 63, v);
    intptr_t n9 = n - 3;
    return ref_cy16_1(a, d, n9, s);
    } else {
    u64 v11 = v ^ 1ull;
    ST(u64, d, n & 63, v11);
    intptr_t n13 = n - 3;
    return ref_cy16_0(a, d, n13, s);
    }
    }
out:;
    return s;
}
static u64 ref_cy16_1(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v15 = s + 1000003ull;
    u64 v16 = s + 2ull;
    ST(u64, d, n & 63, v16);
    intptr_t n18 = n - 3;
    return ref_cy16_2(a, d, n18, v15);
    }
out:;
    return s;
}
static u64 ref_cy16_2(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v20 = v | 100ull;
    if ((v & 128) == 0) {
    if ((v20 & 2) == 0) {
    u64 v29 = v20 ^ 5ull;
    if ((v20 & 64) == 0) {
    u64 v34 = v20 + v;
    u64 v35 = v29 * v20;
    intptr_t n36 = n >> 2;
    u64 v37 = ref_cy16_0(a, d, n36, v35);
    u64 v38 = v29 * s;
    intptr_t n39 = n - 3;
    return ref_cy16_0(a, d, n39, s);
    } else {
    u64 v41 = v20 * v29;
    u64 v42 = v - v41;
    intptr_t n43 = n - 2;
    return ref_cy16_2(a, d, n43, s);
    }
    } else {
    if ((s & 7) == 0) {
    u64 v49 = s ^ v20;
    ST(u64, d, n & 63, v20);
    intptr_t n51 = n - 1;
    return ref_cy16_0(a, d, n51, v49);
    } else {
    ST(u64, d, n & 63, s);
    intptr_t n54 = n - 3;
    return ref_cy16_0(a, d, n54, v20);
    }
    }
    } else {
    if ((v20 & 1) == 0) {
    intptr_t n60 = n - 3;
    return ref_cy16_1(a, d, n60, s);
    } else {
    u64 v62 = v20 ^ v;
    u64 v63 = v20 * s;
    if ((v & 2) == 0) {
    u64 v68 = s - 1ull;
    u64 v69 = v - v62;
    ST(u64, d, n & 63, s);
    intptr_t n71 = n >> 2;
    u64 v72 = ref_cy16_0(a, d, n71, s);
    u64 v73 = v72 & v68;
    intptr_t n74 = n - 2;
    return ref_cy16_0(a, d, n74, v62);
    } else {
    intptr_t n76 = n - 2;
    return ref_cy16_2(a, d, n76, s);
    }
    }
    }
    }
out:;
    return s;
}
int64_t cy_16(const void *, void *, intptr_t);
static int64_t ref_cy_16(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy16_0(a, d, n, 1);
}
static u64 ref_cy17_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy17_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy17_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy17_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = e0 * 2ull;
    u64 v2 = s - 2ull;
    u64 v3 = v2 ^ 100ull;
    u64 v4 = e1 * e0;
    intptr_t n5 = n >> 2;
    double f7 = CN(x + 1.5);
    u64 v6 = ref_cy17_2(a, d, n5, v2, e1, v3, f7);
    u64 v8 = s - v;
    intptr_t n9 = n - 3;
    double f11 = CN(x + -1.0);
    return ref_cy17_1(a, d, n9, v3, v1, e1, f11);
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
static u64 ref_cy17_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((v & 1) == 0) {
    u64 v16 = v * e1;
    if ((e0 & 128) == 0) {
    u64 v21 = v - 1ull;
    if ((e0 & 2) == 0) {
    ST(u64, d, n & 63, v21);
    intptr_t n27 = n - 3;
    return ref_cy17_2(a, d, n27, e1, e0, v, x);
    } else {
    u64 v29 = e0 | v;
    u64 v30 = v & v29;
    u64 v31 = s * 31ull;
    return v29;
    }
    } else {
    u64 v32 = v16 * s;
    if ((e0 & 4) == 0) {
    u64 v37 = v16 * v;
    intptr_t n38 = n - 2;
    double f40 = CN(x * -1.0);
    return ref_cy17_2(a, d, n38, e1, e1, v16, f40);
    } else {
    u64 v41 = v32 - 3ull;
    intptr_t n42 = n - 2;
    return ref_cy17_0(a, d, n42, v41, e0, v16, x);
    }
    }
    } else {
    intptr_t n44 = n - 1;
    double f46 = CN(x + -1.0);
    return ref_cy17_2(a, d, n44, s, e1, v, f46);
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
static u64 ref_cy17_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((v & 2) == 0) {
    u64 v51 = e0 ^ e0;
    u64 v52 = s ^ v;
    if ((v51 & 4) == 0) {
    u64 v57 = e1 + 1ull;
    intptr_t n58 = n >> 2;
    u64 v59 = ref_cy17_2(a, d, n58, v57, e0, v, x);
    u64 v60 = v57 ^ 1ull;
    intptr_t n61 = n - 1;
    double f63 = CN(x * 1.5);
    return ref_cy17_0(a, d, n61, v, e0, v57, f63);
    } else {
    u64 v64 = v52 - e0;
    u64 v65 = e0 * e0;
    ST(u64, d, n & 63, v);
    intptr_t n67 = n - 1;
    return ref_cy17_0(a, d, n67, s, e1, e1, x);
    }
    } else {
    u64 v69 = v - 5ull;
    if ((s & 2) == 0) {
    u64 v74 = e0 * v;
    ST(u64, d, n & 63, v74);
    intptr_t n76 = n - 3;
    double f78 = CN(x * -1.0);
    return ref_cy17_0(a, d, n76, s, v, e1, f78);
    } else {
    u64 v79 = v69 & s;
    intptr_t n80 = n - 1;
    double f82 = CN(x + 1.5);
    return ref_cy17_0(a, d, n80, e1, e0, e0, f82);
    }
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
int64_t cy_17(const void *, void *, intptr_t);
static int64_t ref_cy_17(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy17_0(a, d, n, 1, 2, 5, 1.0);
}
static u64 ref_cy18_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy18_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy18_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy18_3(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy18_4(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x);
static u64 ref_cy18_0(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = e1 ^ 2ull;
    if ((e0 & 64) == 0) {
    u64 v6 = v1 | 2ull;
    u64 v7 = s * v6;
    u64 v8 = v1 * 5ull;
    ST(u64, d, n & 63, v8);
    intptr_t n10 = n >> 2;
    u64 v11 = ref_cy18_1(a, d, n10, e1, v6, v7, x);
    u64 v12 = v7 | s;
    intptr_t n13 = n - 3;
    double f15 = CN(x + 1.5);
    return ref_cy18_0(a, d, n13, v1, e0, e1, f15);
    } else {
    u64 v16 = v & s;
    intptr_t n17 = n >> 2;
    u64 v18 = ref_cy18_0(a, d, n17, v1, s, e1, x);
    u64 v19 = v18 - e0;
    intptr_t n20 = n - 1;
    return ref_cy18_1(a, d, n20, e0, e0, v, x);
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
static u64 ref_cy18_1(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((v & 7) == 0) {
    if ((v & 64) == 0) {
    u64 v30 = e0 | s;
    u64 v31 = s & v;
    intptr_t n32 = n - 3;
    return ref_cy18_2(a, d, n32, e1, v, e1, x);
    } else {
    u64 v34 = v - e1;
    ST(u64, d, n & 63, v);
    intptr_t n36 = n - 3;
    return ref_cy18_2(a, d, n36, s, e0, e1, x);
    }
    } else {
    u64 v38 = v + 1ull;
    u64 v39 = e0 - 3ull;
    if ((v & 1) == 0) {
    u64 v44 = v39 + 31ull;
    u64 v45 = e0 - 3ull;
    intptr_t n46 = n - 1;
    return ref_cy18_2(a, d, n46, v45, s, e1, x);
    } else {
    u64 v48 = e0 * e0;
    u64 v49 = v38 | 1000003ull;
    u64 v50 = v39 | e1;
    ST(u64, d, n & 63, v);
    intptr_t n52 = n - 1;
    return ref_cy18_2(a, d, n52, v38, e1, v48, x);
    }
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
static u64 ref_cy18_2(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v54 = e0 ^ s;
    if ((v54 & 4) == 0) {
    u64 v59 = s * s;
    u64 v60 = v59 * v54;
    ST(u64, d, n & 63, e1);
    intptr_t n62 = n - 3;
    return ref_cy18_3(a, d, n62, s, e0, e1, x);
    } else {
    u64 v64 = v + s;
    ST(u64, d, n & 63, s);
    intptr_t n66 = n - 2;
    double f68 = CN(x + -1.0);
    return ref_cy18_3(a, d, n66, v, e0, v64, f68);
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
static u64 ref_cy18_3(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    intptr_t n69 = n >> 2;
    u64 v70 = ref_cy18_2(a, d, n69, s, e0, e0, x);
    u64 v71 = s - e1;
    return e0;
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
static u64 ref_cy18_4(const void *a, void *d, intptr_t n, u64 s, u64 e0, u64 e1, double x) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v72 = s * e1;
    u64 v73 = e0 & e1;
    if ((v73 & 128) == 0) {
    u64 v78 = e0 | s;
    u64 v79 = e0 & 5ull;
    u64 v80 = e0 ^ v72;
    u64 v81 = e1 ^ v79;
    intptr_t n82 = n - 1;
    return ref_cy18_0(a, d, n82, s, v78, e1, x);
    } else {
    u64 v84 = e0 + e0;
    u64 v85 = v72 + 1ull;
    intptr_t n86 = n - 1;
    return ref_cy18_0(a, d, n86, v85, v84, v84, x);
    }
    }
out:;
    u64 bx; memcpy(&bx, &x, 8); return ((s + e0) ^ e1) ^ bx;
}
int64_t cy_18(const void *, void *, intptr_t);
static int64_t ref_cy_18(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy18_0(a, d, n, 1, 2, 5, 1.0);
}
static u64 ref_cy19_0(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy19_1(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy19_2(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy19_0(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((s & 128) == 0) {
    u64 v5 = e0 & e0;
    u64 v6 = v5 - v;
    if ((v6 & 2) == 0) {
    intptr_t n11 = n >> 2;
    u64 v12 = ref_cy19_2(a, d, n11, s, s);
    u64 v13 = s * v5;
    return s;
    } else {
    u64 v14 = s & v6;
    u64 v15 = v6 ^ v14;
    ST(u64, d, n & 63, v);
    intptr_t n17 = n - 2;
    return ref_cy19_1(a, d, n17, v6, v6);
    }
    } else {
    u64 v19 = s & e0;
    u64 v20 = v19 * v19;
    u64 v21 = v20 + 31ull;
    intptr_t n22 = n >> 2;
    u64 v23 = ref_cy19_1(a, d, n22, s, v21);
    u64 v24 = v20 & 100ull;
    intptr_t n25 = n - 1;
    return ref_cy19_2(a, d, n25, s, v19);
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy19_1(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v27 = s ^ e0;
    u64 v28 = v27 | 2ull;
    if ((e0 & 3) == 0) {
    u64 v33 = e0 * v27;
    u64 v34 = v27 ^ v28;
    if ((v28 & 2) == 0) {
    u64 v39 = v34 + v28;
    u64 v40 = v33 ^ v27;
    ST(u64, d, n & 63, v34);
    return v27;
    } else {
    u64 v42 = s + 1000003ull;
    u64 v43 = v33 | v27;
    ST(u64, d, n & 63, v42);
    intptr_t n45 = n - 1;
    return ref_cy19_2(a, d, n45, s, s);
    }
    } else {
    u64 v47 = v27 & 31ull;
    u64 v48 = e0 ^ 100ull;
    if ((v48 & 4) == 0) {
    intptr_t n53 = n >> 2;
    u64 v54 = ref_cy19_2(a, d, n53, v47, v47);
    u64 v55 = v54 & v54;
    intptr_t n56 = n - 2;
    return ref_cy19_1(a, d, n56, s, e0);
    } else {
    u64 v58 = v47 + 1ull;
    intptr_t n59 = n >> 2;
    u64 v60 = ref_cy19_2(a, d, n59, v27, e0);
    u64 v61 = s & 2ull;
    intptr_t n62 = n - 3;
    return ref_cy19_0(a, d, n62, v60, v28);
    }
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy19_2(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v64 = s + e0;
    if ((v & 1) == 0) {
    if ((v & 7) == 0) {
    u64 v73 = s | 31ull;
    u64 v74 = s & 2ull;
    if ((e0 & 7) == 0) {
    u64 v79 = v74 * v73;
    u64 v80 = s ^ v79;
    u64 v81 = v73 & v80;
    intptr_t n82 = n - 2;
    return ref_cy19_0(a, d, n82, v81, e0);
    } else {
    u64 v84 = s * e0;
    u64 v85 = v73 ^ 1ull;
    u64 v86 = v74 + v64;
    intptr_t n87 = n - 1;
    return ref_cy19_0(a, d, n87, s, v64);
    }
    } else {
    if ((v & 128) == 0) {
    intptr_t n93 = n >> 2;
    u64 v94 = ref_cy19_1(a, d, n93, s, e0);
    u64 v95 = v | 1ull;
    intptr_t n96 = n - 3;
    return ref_cy19_0(a, d, n96, s, v64);
    } else {
    intptr_t n98 = n >> 2;
    u64 v99 = ref_cy19_1(a, d, n98, s, e0);
    u64 v100 = v | v64;
    intptr_t n101 = n - 1;
    return ref_cy19_0(a, d, n101, s, s);
    }
    }
    } else {
    u64 v103 = s + e0;
    u64 v104 = v | v;
    u64 v105 = v64 | s;
    u64 v106 = v ^ v104;
    intptr_t n107 = n - 2;
    return ref_cy19_2(a, d, n107, s, v64);
    }
    }
out:;
    return (s + e0);
}
int64_t cy_19(const void *, void *, intptr_t);
static int64_t ref_cy_19(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy19_0(a, d, n, 1, 2);
}
static u64 ref_cy20_0(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy20_1(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy20_2(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy20_0(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = s | 5ull;
    u64 v2 = e0 | v1;
    if ((v2 & 128) == 0) {
    if ((v2 & 4) == 0) {
    if ((v1 & 1) == 0) {
    u64 v15 = s ^ e0;
    intptr_t n16 = n - 2;
    return ref_cy20_2(a, d, n16, s, v);
    } else {
    u64 v18 = s ^ v1;
    u64 v19 = v1 & 2ull;
    u64 v20 = v19 | v19;
    ST(u64, d, n & 63, v19);
    intptr_t n22 = n - 2;
    return ref_cy20_0(a, d, n22, s, e0);
    }
    } else {
    u64 v24 = v & 2ull;
    if ((e0 & 3) == 0) {
    u64 v29 = e0 + 3ull;
    intptr_t n30 = n - 1;
    return ref_cy20_1(a, d, n30, s, v2);
    } else {
    u64 v32 = v24 * 1ull;
    u64 v33 = v2 ^ v;
    u64 v34 = v33 ^ 1ull;
    intptr_t n35 = n >> 2;
    u64 v36 = ref_cy20_0(a, d, n35, s, e0);
    u64 v37 = v32 | 2ull;
    intptr_t n38 = n - 1;
    return ref_cy20_2(a, d, n38, e0, e0);
    }
    }
    } else {
    u64 v40 = v1 * 31ull;
    u64 v41 = e0 | 1ull;
    intptr_t n42 = n - 3;
    return ref_cy20_1(a, d, n42, s, e0);
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy20_1(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((s & 1) == 0) {
    u64 v48 = v ^ e0;
    if ((e0 & 1) == 0) {
    intptr_t n53 = n - 1;
    return ref_cy20_0(a, d, n53, s, e0);
    } else {
    u64 v55 = e0 | e0;
    intptr_t n56 = n - 1;
    return ref_cy20_2(a, d, n56, v48, e0);
    }
    } else {
    if ((e0 & 7) == 0) {
    u64 v62 = v - 1000003ull;
    intptr_t n63 = n - 1;
    return ref_cy20_2(a, d, n63, s, e0);
    } else {
    u64 v65 = v + 1000003ull;
    u64 v66 = v65 - 31ull;
    intptr_t n67 = n - 3;
    return ref_cy20_0(a, d, n67, s, e0);
    }
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy20_2(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((e0 & 7) == 0) {
    u64 v73 = s - v;
    if ((e0 & 3) == 0) {
    u64 v78 = v73 & 2ull;
    u64 v79 = e0 & v78;
    intptr_t n80 = n >> 2;
    u64 v81 = ref_cy20_0(a, d, n80, v73, e0);
    u64 v82 = v79 & 3ull;
    intptr_t n83 = n - 3;
    return ref_cy20_0(a, d, n83, s, s);
    } else {
    u64 v85 = v73 - 5ull;
    u64 v86 = e0 - 31ull;
    u64 v87 = v + 3ull;
    intptr_t n88 = n - 1;
    return ref_cy20_1(a, d, n88, e0, v86);
    }
    } else {
    if ((v & 64) == 0) {
    intptr_t n94 = n - 1;
    return ref_cy20_0(a, d, n94, s, e0);
    } else {
    u64 v96 = e0 & v;
    u64 v97 = v96 + e0;
    u64 v98 = v * v96;
    intptr_t n99 = n - 2;
    return ref_cy20_1(a, d, n99, s, v);
    }
    }
    }
out:;
    return (s + e0);
}
int64_t cy_20(const void *, void *, intptr_t);
static int64_t ref_cy_20(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy20_0(a, d, n, 1, 2);
}
static u64 ref_cy21_0(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy21_1(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy21_2(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy21_3(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy21_0(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = s ^ v;
    intptr_t n2 = n - 2;
    return ref_cy21_1(a, d, n2, v1);
    }
out:;
    return s;
}
static u64 ref_cy21_1(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v4 = s & s;
    if ((s & 3) == 0) {
    if ((s & 64) == 0) {
    u64 v13 = v ^ 1ull;
    if ((v & 1) == 0) {
    ST(u64, d, n & 63, v);
    intptr_t n19 = n - 3;
    return ref_cy21_2(a, d, n19, s);
    } else {
    u64 v21 = s + 31ull;
    u64 v22 = v13 | s;
    intptr_t n23 = n - 2;
    return ref_cy21_2(a, d, n23, v22);
    }
    } else {
    u64 v25 = v | 3ull;
    u64 v26 = v4 - v;
    if ((v4 & 64) == 0) {
    u64 v31 = v25 | v4;
    u64 v32 = v31 + v26;
    intptr_t n33 = n - 2;
    return ref_cy21_2(a, d, n33, s);
    } else {
    return s;
    }
    }
    } else {
    u64 v35 = s & 5ull;
    if ((s & 2) == 0) {
    u64 v40 = v4 ^ v;
    u64 v41 = v - 100ull;
    if ((v4 & 3) == 0) {
    u64 v46 = v | v4;
    ST(u64, d, n & 63, v4);
    intptr_t n48 = n - 3;
    return ref_cy21_1(a, d, n48, s);
    } else {
    u64 v50 = v4 + 3ull;
    u64 v51 = v40 | v;
    intptr_t n52 = n >> 2;
    u64 v53 = ref_cy21_2(a, d, n52, v51);
    u64 v54 = v50 * v4;
    intptr_t n55 = n - 1;
    return ref_cy21_2(a, d, n55, s);
    }
    } else {
    u64 v57 = v35 - v35;
    if ((s & 1) == 0) {
    u64 v62 = v35 ^ 2ull;
    u64 v63 = v57 * 2ull;
    u64 v64 = v62 ^ 1ull;
    intptr_t n65 = n - 1;
    return ref_cy21_2(a, d, n65, s);
    } else {
    u64 v67 = s - v35;
    u64 v68 = v67 | 1ull;
    ST(u64, d, n & 63, v67);
    intptr_t n70 = n - 1;
    return ref_cy21_2(a, d, n70, v67);
    }
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy21_2(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v72 = s & s;
    if ((s & 1) == 0) {
    u64 v77 = v & s;
    u64 v78 = v * 3ull;
    u64 v79 = v77 - v;
    intptr_t n80 = n - 2;
    return ref_cy21_1(a, d, n80, v78);
    } else {
    u64 v82 = v72 | s;
    u64 v83 = v82 ^ v72;
    u64 v84 = v83 * v72;
    u64 v85 = v * 31ull;
    ST(u64, d, n & 63, s);
    intptr_t n87 = n - 2;
    return ref_cy21_3(a, d, n87, s);
    }
    }
out:;
    return s;
}
static u64 ref_cy21_3(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v89 = s * 1ull;
    if ((v & 2) == 0) {
    u64 v94 = s & v89;
    u64 v95 = v * 1000003ull;
    if ((v & 64) == 0) {
    u64 v100 = s & v89;
    u64 v101 = v89 + 100ull;
    intptr_t n102 = n - 2;
    return ref_cy21_0(a, d, n102, v101);
    } else {
    u64 v104 = v89 - 1000003ull;
    u64 v105 = v89 - v;
    ST(u64, d, n & 63, v);
    intptr_t n107 = n - 1;
    return ref_cy21_0(a, d, n107, s);
    }
    } else {
    u64 v109 = v89 + s;
    u64 v110 = s - 3ull;
    if ((v109 & 64) == 0) {
    u64 v115 = v109 * v;
    u64 v116 = v109 & v;
    ST(u64, d, n & 63, v115);
    intptr_t n118 = n >> 2;
    u64 v119 = ref_cy21_3(a, d, n118, s);
    u64 v120 = v110 & 2ull;
    intptr_t n121 = n - 1;
    return ref_cy21_1(a, d, n121, s);
    } else {
    u64 v123 = v110 - 2ull;
    u64 v124 = v109 | s;
    ST(u64, d, n & 63, v);
    intptr_t n126 = n >> 2;
    u64 v127 = ref_cy21_2(a, d, n126, s);
    u64 v128 = v123 - v110;
    intptr_t n129 = n - 1;
    return ref_cy21_0(a, d, n129, v124);
    }
    }
    }
out:;
    return s;
}
int64_t cy_21(const void *, void *, intptr_t);
static int64_t ref_cy_21(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy21_0(a, d, n, 1);
}
static u64 ref_cy22_0(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy22_1(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy22_2(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy22_3(const void *a, void *d, intptr_t n, u64 s, u64 e0);
static u64 ref_cy22_0(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v1 = e0 ^ e0;
    u64 v2 = e0 & v1;
    if ((v2 & 4) == 0) {
    u64 v7 = v1 + v;
    ST(u64, d, n & 63, v1);
    intptr_t n9 = n >> 2;
    u64 v10 = ref_cy22_2(a, d, n9, s, e0);
    u64 v11 = v10 * v7;
    intptr_t n12 = n - 2;
    return ref_cy22_1(a, d, n12, v11, v11);
    } else {
    u64 v14 = v + 2ull;
    u64 v15 = v2 | s;
    ST(u64, d, n & 63, v14);
    intptr_t n17 = n - 1;
    return ref_cy22_1(a, d, n17, v14, e0);
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy22_1(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v19 = s & 2ull;
    u64 v20 = s ^ 1ull;
    if ((s & 4) == 0) {
    intptr_t n25 = n - 3;
    return ref_cy22_2(a, d, n25, v19, v19);
    } else {
    u64 v27 = v19 | v;
    u64 v28 = v27 * 1000003ull;
    intptr_t n29 = n - 1;
    return ref_cy22_2(a, d, n29, s, e0);
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy22_2(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v31 = s ^ 3ull;
    if ((s & 1) == 0) {
    if ((e0 & 4) == 0) {
    intptr_t n40 = n - 1;
    return ref_cy22_3(a, d, n40, v31, s);
    } else {
    u64 v42 = v31 - 2ull;
    intptr_t n43 = n >> 2;
    u64 v44 = ref_cy22_2(a, d, n43, v42, e0);
    u64 v45 = e0 * s;
    intptr_t n46 = n - 3;
    return ref_cy22_3(a, d, n46, v42, e0);
    }
    } else {
    u64 v48 = v | v31;
    u64 v49 = v - 1000003ull;
    if ((e0 & 7) == 0) {
    u64 v54 = v49 & 100ull;
    intptr_t n55 = n >> 2;
    u64 v56 = ref_cy22_0(a, d, n55, s, e0);
    u64 v57 = s + v48;
    intptr_t n58 = n - 1;
    return ref_cy22_3(a, d, n58, s, v31);
    } else {
    u64 v60 = v | v48;
    u64 v61 = v60 ^ 1ull;
    intptr_t n62 = n >> 2;
    u64 v63 = ref_cy22_3(a, d, n62, v60, v61);
    u64 v64 = v63 ^ 1ull;
    intptr_t n65 = n - 1;
    return ref_cy22_3(a, d, n65, s, v63);
    }
    }
    }
out:;
    return (s + e0);
}
static u64 ref_cy22_3(const void *a, void *d, intptr_t n, u64 s, u64 e0) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v67 = v * s;
    if ((v67 & 2) == 0) {
    u64 v72 = e0 - v;
    u64 v73 = s ^ v;
    u64 v74 = v - e0;
    intptr_t n75 = n - 3;
    return ref_cy22_2(a, d, n75, s, e0);
    } else {
    u64 v77 = e0 * v;
    u64 v78 = v | 1000003ull;
    intptr_t n79 = n >> 2;
    u64 v80 = ref_cy22_1(a, d, n79, v77, e0);
    u64 v81 = e0 - v78;
    intptr_t n82 = n - 2;
    return ref_cy22_0(a, d, n82, e0, e0);
    }
    }
out:;
    return (s + e0);
}
int64_t cy_22(const void *, void *, intptr_t);
static int64_t ref_cy_22(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy22_0(a, d, n, 1, 2);
}
static u64 ref_cy23_0(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy23_1(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy23_2(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy23_3(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy23_4(const void *a, void *d, intptr_t n, u64 s);
static u64 ref_cy23_0(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    if ((s & 64) == 0) {
    if ((s & 2) == 0) {
    u64 v9 = s + s;
    u64 v10 = s + v9;
    ST(u64, d, n & 63, v10);
    intptr_t n12 = n - 3;
    return ref_cy23_1(a, d, n12, v10);
    } else {
    u64 v14 = v & 5ull;
    u64 v15 = v - 1000003ull;
    u64 v16 = v * 1ull;
    intptr_t n17 = n - 1;
    return ref_cy23_1(a, d, n17, s);
    }
    } else {
    u64 v19 = s | v;
    if ((s & 1) == 0) {
    intptr_t n24 = n - 1;
    return ref_cy23_1(a, d, n24, v19);
    } else {
    u64 v26 = s - v19;
    u64 v27 = v + v26;
    u64 v28 = v27 | v;
    intptr_t n29 = n >> 2;
    u64 v30 = ref_cy23_3(a, d, n29, s);
    u64 v31 = v19 ^ 3ull;
    intptr_t n32 = n - 1;
    return ref_cy23_0(a, d, n32, s);
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy23_1(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v34 = s | s;
    u64 v35 = s - v;
    intptr_t n36 = n - 3;
    return ref_cy23_0(a, d, n36, v);
    }
out:;
    return s;
}
static u64 ref_cy23_2(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    if ((v & 128) == 0) {
    if ((v & 1) == 0) {
    u64 v46 = s + v;
    intptr_t n47 = n - 2;
    return ref_cy23_4(a, d, n47, s);
    } else {
    u64 v49 = v * 31ull;
    u64 v50 = v49 | 5ull;
    intptr_t n51 = n >> 2;
    u64 v52 = ref_cy23_4(a, d, n51, v50);
    u64 v53 = v49 - 100ull;
    intptr_t n54 = n - 3;
    return ref_cy23_3(a, d, n54, v52);
    }
    } else {
    u64 v56 = v - s;
    if ((v & 128) == 0) {
    u64 v61 = v | 1ull;
    u64 v62 = v61 & v;
    intptr_t n63 = n - 1;
    return ref_cy23_2(a, d, n63, s);
    } else {
    u64 v65 = s | 3ull;
    ST(u64, d, n & 63, v);
    return v56;
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy23_3(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u64, a, n & 63);
    u64 v67 = s - 5ull;
    u64 v68 = v + 100ull;
    if ((v & 1) == 0) {
    u64 v73 = v & 5ull;
    u64 v74 = v - 5ull;
    if ((v74 & 1) == 0) {
    u64 v79 = v67 - v73;
    if ((v & 2) == 0) {
    u64 v84 = v68 ^ 1ull;
    u64 v85 = v68 - 2ull;
    u64 v86 = v85 | v68;
    u64 v87 = v68 ^ v84;
    ST(u64, d, n & 63, v74);
    intptr_t n89 = n - 1;
    return ref_cy23_4(a, d, n89, s);
    } else {
    u64 v91 = v67 & v73;
    u64 v92 = v79 & 100ull;
    u64 v93 = v68 & 2ull;
    u64 v94 = v92 * v68;
    ST(u64, d, n & 63, v93);
    intptr_t n96 = n >> 2;
    u64 v97 = ref_cy23_2(a, d, n96, v68);
    u64 v98 = s + 100ull;
    intptr_t n99 = n - 1;
    return ref_cy23_4(a, d, n99, v98);
    }
    } else {
    u64 v101 = v68 - s;
    if ((v & 64) == 0) {
    u64 v106 = v73 | v;
    u64 v107 = s * s;
    intptr_t n108 = n - 2;
    return ref_cy23_4(a, d, n108, v101);
    } else {
    u64 v110 = v68 * 1ull;
    u64 v111 = v68 | v67;
    ST(u64, d, n & 63, s);
    intptr_t n113 = n - 3;
    return ref_cy23_4(a, d, n113, s);
    }
    }
    } else {
    if ((v68 & 4) == 0) {
    u64 v119 = v68 | v68;
    u64 v120 = v68 - 5ull;
    if ((v120 & 7) == 0) {
    u64 v125 = v + 100ull;
    u64 v126 = v67 + 100ull;
    ST(u64, d, n & 63, v126);
    intptr_t n128 = n - 1;
    return ref_cy23_4(a, d, n128, v68);
    } else {
    u64 v130 = v119 * v67;
    u64 v131 = s - v120;
    intptr_t n132 = n >> 2;
    u64 v133 = ref_cy23_2(a, d, n132, v131);
    u64 v134 = s | v67;
    intptr_t n135 = n - 1;
    return ref_cy23_3(a, d, n135, v131);
    }
    } else {
    u64 v137 = s & 31ull;
    if ((s & 4) == 0) {
    u64 v142 = v + v67;
    u64 v143 = v67 | v67;
    ST(u64, d, n & 63, v);
    intptr_t n145 = n - 1;
    return ref_cy23_4(a, d, n145, v137);
    } else {
    u64 v147 = v68 - 5ull;
    u64 v148 = s & v68;
    u64 v149 = v137 | s;
    intptr_t n150 = n - 3;
    return ref_cy23_4(a, d, n150, s);
    }
    }
    }
    }
out:;
    return s;
}
static u64 ref_cy23_4(const void *a, void *d, intptr_t n, u64 s) {
    if (n <= 0) goto out;
    { u64 v = LD(u8, a, n & 63);
    u64 v152 = s - 5ull;
    u64 v153 = s ^ 5ull;
    u64 v154 = v * 1000003ull;
    intptr_t n155 = n - 3;
    return ref_cy23_2(a, d, n155, v154);
    }
out:;
    return s;
}
int64_t cy_23(const void *, void *, intptr_t);
static int64_t ref_cy_23(const void *a, void *d, intptr_t n) { (void)a; (void)d; (void)n;
    return (int64_t)ref_cy23_0(a, d, n, 1);
}
typedef int64_t fn(const void *, void *, intptr_t);
static const struct { const char *name; fn *f, *ref; } fns[] = {
    {"cy_0", cy_0, ref_cy_0},
    {"cy_1", cy_1, ref_cy_1},
    {"cy_2", cy_2, ref_cy_2},
    {"cy_3", cy_3, ref_cy_3},
    {"cy_4", cy_4, ref_cy_4},
    {"cy_5", cy_5, ref_cy_5},
    {"cy_6", cy_6, ref_cy_6},
    {"cy_7", cy_7, ref_cy_7},
    {"cy_8", cy_8, ref_cy_8},
    {"cy_9", cy_9, ref_cy_9},
    {"cy_10", cy_10, ref_cy_10},
    {"cy_11", cy_11, ref_cy_11},
    {"cy_12", cy_12, ref_cy_12},
    {"cy_13", cy_13, ref_cy_13},
    {"cy_14", cy_14, ref_cy_14},
    {"cy_15", cy_15, ref_cy_15},
    {"cy_16", cy_16, ref_cy_16},
    {"cy_17", cy_17, ref_cy_17},
    {"cy_18", cy_18, ref_cy_18},
    {"cy_19", cy_19, ref_cy_19},
    {"cy_20", cy_20, ref_cy_20},
    {"cy_21", cy_21, ref_cy_21},
    {"cy_22", cy_22, ref_cy_22},
    {"cy_23", cy_23, ref_cy_23},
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
    printf("call_cycle: %ld checks, %d failures\n", checks, bad);
    return bad != 0;
}
