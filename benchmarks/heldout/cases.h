/* M05P/P6.0b held-out kernel set: declarations, deterministic inputs and the case table, included
 * by runtime_suite_driver.c (which supplies Case, kern_fn, splitmix() and the C(...) macro). */
DECL(crc32) DECL(murmur32) DECL(arx_perm) DECL(sha256)
DECL(utf8) DECL(tokenize) DECL(leb128) DECL(base64)
DECL(vm) DECL(nfa) DECL(fnchain)
DECL(qsort) DECL(heapsort) DECL(msort) DECL(hsearch)
DECL(htab) DECL(dijkstra) DECL(bst) DECL(ufind)
DECL(nbody) DECL(spectral) DECL(fft) DECL(gemm_f32) DECL(gemm_f64) DECL(conv2d)
DECL(satblend) DECL(prefix16) DECL(hist4) DECL(bytexl)
DECL(bigmul32) DECL(bigfib) DECL(mul128) DECL(bigmul)
DECL(spmv) DECL(gather) DECL(sdot)
DECL(smallcalls) DECL(rectree) DECL(rdescent)
DECL(dot16) DECL(q15) DECL(i8ops) DECL(narrowabi)

#include <math.h>

#define BBYTES (1u << 20)

#define NB 16384
#define NW 8192
#define NTEXT 32768
#define NLEB 4096

static uint8_t BYTES[NB];
static uint32_t U32[NW];
static uint64_t U64[NW];
static uint8_t VMPROG[4 * 32];
static uint64_t NFA[(2320 + NTEXT) / 8 + 1];
static uint8_t HTEXT[NTEXT];
#define NFFT 1024
static double F64[NW];
static float F32[4 * NW];
static double BODY[32 * 7];
static double FFTIN[3 * NFFT];
#define SPROWS 2048
static uint64_t SPMV[(40 + 4 * (SPROWS + 1) + 12 * SPROWS * 16 + 8 * SPROWS) / 8 + 8];
#define SDLEN 8192
static uint64_t SDOT[(16 + 4 * 2 * SDLEN + 8 * 2 * SDLEN) / 8 + 2];
static uint8_t EXPR[NTEXT];
static intptr_t expr_len;
static uint8_t UTF8[NTEXT];
static intptr_t utf8_len;
static uint8_t SRC[NTEXT];
static intptr_t src_len;
static uint8_t LEB[NLEB * 10 + 1];
static intptr_t leb_len;

enum { B_ZERO, B_U32, B_U64, B_BODY, B_FFT };

static void reset_b(uint8_t *b, int kind) {
    memset(b, 0, BBYTES);
    if (kind == B_U32) memcpy(b, U32, sizeof U32);
    if (kind == B_U64) memcpy(b, U64, sizeof U64);
    if (kind == B_BODY) memcpy(b, BODY, sizeof BODY);
    if (kind == B_FFT) memcpy(b, FFTIN, 2 * NFFT * sizeof(double));
}

static intptr_t put_utf8(uint8_t *o, intptr_t at, uint32_t cp) {
    if (cp < 0x80) { o[at++] = (uint8_t)cp; }
    else if (cp < 0x800) { o[at++] = (uint8_t)(0xc0 | cp >> 6); o[at++] = (uint8_t)(0x80 | (cp & 63)); }
    else if (cp < 0x10000) {
        o[at++] = (uint8_t)(0xe0 | cp >> 12); o[at++] = (uint8_t)(0x80 | ((cp >> 6) & 63));
        o[at++] = (uint8_t)(0x80 | (cp & 63));
    } else {
        o[at++] = (uint8_t)(0xf0 | cp >> 18); o[at++] = (uint8_t)(0x80 | ((cp >> 12) & 63));
        o[at++] = (uint8_t)(0x80 | ((cp >> 6) & 63)); o[at++] = (uint8_t)(0x80 | (cp & 63));
    }
    return at;
}

static void gen_utf8(void) {
    intptr_t at = 0;
    while (at < NTEXT - 8) {
        uint64_t r = splitmix();
        unsigned sel = (unsigned)(r % 100);
        uint32_t v = (uint32_t)(r >> 32);
        if (sel < 60) at = put_utf8(UTF8, at, 0x20 + v % 0x5f);
        else if (sel < 80) at = put_utf8(UTF8, at, 0x80 + v % (0x800 - 0x80));
        else if (sel < 92) {
            uint32_t cp = 0x800 + v % (0x10000 - 0x800);
            if (cp >= 0xd800 && cp < 0xe000) cp -= 0x800; /* no surrogates in valid text */
            at = put_utf8(UTF8, at, cp);
        } else if (sel < 97) at = put_utf8(UTF8, at, 0x10000 + v % (0x110000 - 0x10000));
        else if (sel == 97) UTF8[at++] = (uint8_t)(0x80 | (v & 0x7f)); /* stray continuation */
        else if (sel == 98) { UTF8[at++] = 0xc0 | (v & 1); UTF8[at++] = 0x80 | ((v >> 1) & 63); } /* overlong */
        else { UTF8[at++] = 0xed; UTF8[at++] = 0xa0 | (v & 31); UTF8[at++] = 0x80; } /* surrogate */
    }
    UTF8[at++] = 0xf0; /* truncated tail */
    utf8_len = at;
}

static intptr_t put_str(uint8_t *o, intptr_t at, const char *s) {
    while (*s) o[at++] = (uint8_t)*s++;
    return at;
}

static void gen_src(void) {
    static const char *const ops[] = { "==", "<=", ">=", "!=", "&&", "||", "=", "<", ">", "!", "&", "|",
                                       "+", "-", "*", "/", "(", ")", "{", "}", ";", ",", "." };
    static const char idc[] = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_0123456789";
    intptr_t at = 0;
    while (at < NTEXT - 80) {
        uint64_t r = splitmix();
        unsigned sel = (unsigned)(r % 20);
        unsigned len = (unsigned)((r >> 8) % 12) + 1;
        if (sel < 6) {
            SRC[at++] = (uint8_t)idc[(r >> 16) % 53];
            for (unsigned k = 1; k < len; k++) SRC[at++] = (uint8_t)idc[splitmix() % 63];
        } else if (sel < 9) {
            for (unsigned k = 0; k < len; k++) SRC[at++] = (uint8_t)('0' + splitmix() % 10);
        } else if (sel == 9) {
            at = put_str(SRC, at, "0x");
            for (unsigned k = 0; k < len; k++) SRC[at++] = (uint8_t)"0123456789abcdefABCDEF"[splitmix() % 22];
        } else if (sel == 10) {
            SRC[at++] = '"';
            for (unsigned k = 0; k < len; k++) {
                uint64_t q = splitmix();
                if (q % 6 == 0) { SRC[at++] = '\\'; SRC[at++] = (uint8_t)"n\"\\t"[(q >> 8) % 4]; }
                else SRC[at++] = (uint8_t)idc[(q >> 8) % 63];
            }
            SRC[at++] = '"';
        } else if (sel == 11) {
            at = put_str(SRC, at, "// ");
            for (unsigned k = 0; k < 2 * len; k++) SRC[at++] = (uint8_t)idc[splitmix() % 63];
            SRC[at++] = '\n';
        } else if (sel < 17) {
            at = put_str(SRC, at, ops[(r >> 16) % 23]);
        } else {
            SRC[at++] = (uint8_t)" \n\t "[(r >> 16) % 4];
        }
        if (splitmix() % 2) SRC[at++] = ' ';
    }
    at = put_str(SRC, at, "\"unterminated \\"); /* tail: open string ending in an escape */
    src_len = at;
}

static void gen_leb(void) {
    intptr_t at = 0;
    for (int k = 0; k < NLEB; k++) {
        uint64_t r = splitmix();
        unsigned bits = (unsigned)(r % 64) + 1;
        uint64_t mag = splitmix() >> (64 - bits);
        int64_t s = (r >> 7) & 1 ? -(int64_t)(mag >> 1) - 1 : (int64_t)(mag >> 1);
        uint64_t z = ((uint64_t)s << 1) ^ (uint64_t)(s >> 63); /* zigzag */
        do {
            uint8_t byte = z & 0x7f;
            z >>= 7;
            LEB[at++] = (uint8_t)(byte | (z ? 0x80 : 0));
        } while (z);
    }
    LEB[at++] = 0x80; /* truncated tail */
    leb_len = at;
}

/* Register-machine program: one setup instruction, a 22-instruction random ALU body at pc 1..22,
 * dec-jnz r7 back to pc 1, halt. ALU operands avoid r7 (the loop counter). */
static void gen_vm(void) {
    static const uint8_t alu[] = { 1, 2, 3, 4, 5, 6, 7, 9 };
    int pc = 0;
    VMPROG[0] = 7; VMPROG[1] = 1; VMPROG[2] = 1; VMPROG[3] = 77;
    for (pc = 1; pc <= 22; pc++) {
        uint64_t r = splitmix();
        VMPROG[pc * 4 + 0] = alu[r % 8];
        VMPROG[pc * 4 + 1] = (uint8_t)((r >> 8) % 7);
        VMPROG[pc * 4 + 2] = (uint8_t)((r >> 16) % 7);
        VMPROG[pc * 4 + 3] = (uint8_t)(r >> 24) % 7 + (uint8_t)(((r >> 32) % 36) * 7);
    }
    VMPROG[pc * 4 + 0] = 8; VMPROG[pc * 4 + 1] = 7; VMPROG[pc * 4 + 2] = 0; VMPROG[pc * 4 + 3] = 1;
    pc++;
    VMPROG[pc * 4 + 0] = 0;
}

/* 64-state NFA: each (state, class) moves to the next states with some probability plus a random
 * far state; accept = states 60..63, start = state 0. Classes: letter, digit, space, other. */
static void gen_nfa(void) {
    for (int s = 0; s < 64; s++)
        for (int k = 0; k < 4; k++) {
            uint64_t r = splitmix(), set = 0;
            if (r % 10 < 7) set |= 1ull << ((s + 1 + k) % 64);
            if ((r >> 8) % 10 < 3) set |= 1ull << ((r >> 16) % 64);
            if ((r >> 24) % 10 < 2) set |= 1ull << ((s + 2) % 64);
            NFA[s * 4 + k] = set;
        }
    NFA[256] = 0xfull << 60;
    NFA[257] = 1;
    uint8_t *cls = (uint8_t *)NFA + 2064, *txt = (uint8_t *)NFA + 2320;
    for (int c = 0; c < 256; c++) {
        uint32_t l = (uint32_t)c | 0x20;
        cls[c] = (l >= 'a' && l <= 'z') ? 0 : (c >= '0' && c <= '9') ? 1 : (c == ' ' || c == '\n') ? 2 : 3;
    }
    memcpy(txt, SRC, (size_t)src_len);
}

/* CSR matrix: SPROWS rows of 1..16 random columns; header of byte offsets. */
static void gen_spmv(void) {
    uint8_t *base = (uint8_t *)SPMV;
    int32_t *rp = (int32_t *)(base + 40);
    int32_t nnz = 0;
    rp[0] = 0;
    for (int r = 0; r < SPROWS; r++) { nnz += (int32_t)(splitmix() % 16) + 1; rp[r + 1] = nnz; }
    size_t col_off = 40 + 4 * (SPROWS + 1);
    col_off = (col_off + 7) & ~(size_t)7;
    size_t val_off = col_off + 4 * (size_t)nnz;
    val_off = (val_off + 7) & ~(size_t)7;
    size_t x_off = val_off + 8 * (size_t)nnz;
    uint32_t *col = (uint32_t *)(base + col_off);
    double *val = (double *)(base + val_off), *x = (double *)(base + x_off);
    for (int k = 0; k < nnz; k++) {
        col[k] = (uint32_t)(splitmix() % SPROWS);
        val[k] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * 2.0 - 1.0;
    }
    for (int r = 0; r < SPROWS; r++) x[r] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * 2.0 - 1.0;
    int64_t hd[5] = { SPROWS, 40, (int64_t)col_off, (int64_t)val_off, (int64_t)x_off };
    memcpy(base, hd, sizeof hd);
}

/* Two sorted sparse index lists over [0, 4 * SDLEN) with about 1/4 overlap. */
static void gen_sdot(void) {
    uint8_t *base = (uint8_t *)SDOT;
    int64_t hd[2] = { SDLEN, SDLEN };
    memcpy(base, hd, sizeof hd);
    uint32_t *i1 = (uint32_t *)(base + 16), *i2 = i1 + SDLEN;
    double *v1 = (double *)(i2 + SDLEN), *v2 = v1 + SDLEN;
    uint32_t c1 = 0, c2 = 0;
    for (int k = 0; k < SDLEN; k++) {
        c1 += 1 + (uint32_t)(splitmix() % 7);
        c2 += 1 + (uint32_t)(splitmix() % 7);
        i1[k] = c1; i2[k] = c2;
        v1[k] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * 2.0 - 1.0;
        v2[k] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * 2.0 - 1.0;
    }
}

static intptr_t gen_expr_rec(uint8_t *o, intptr_t at, int depth) {
    /* term (op term)*, factor = digit | (expr) */
    int terms = 1 + (int)(splitmix() % 3);
    for (int t = 0; t < terms; t++) {
        if (t) o[at++] = (uint8_t)"+-*"[splitmix() % 3];
        if (depth < 6 && splitmix() % 4 == 0) {
            o[at++] = '(';
            at = gen_expr_rec(o, at, depth + 1);
            o[at++] = ')';
        } else {
            o[at++] = (uint8_t)('0' + splitmix() % 10);
        }
    }
    return at;
}

static void gen_expr(void) {
    static uint8_t tmp[4096];
    intptr_t at = 0;
    for (;;) {
        intptr_t len = gen_expr_rec(tmp, 0, 0);
        if (at + len + 1 > NTEXT) break;
        memcpy(EXPR + at, tmp, (size_t)len);
        at += len;
        EXPR[at++] = ';';
    }
    expr_len = at;
}

static void init_inputs(void) {
    for (int i = 0; i < NB; i++) BYTES[i] = (uint8_t)splitmix();
    for (int i = 0; i < NW; i++) U32[i] = (uint32_t)splitmix();
    gen_utf8();
    gen_src();
    gen_leb();
    for (int i = 0; i < NW; i++) U64[i] = splitmix();
    gen_vm();
    gen_nfa();
    for (int i = 0; i < NTEXT; i++) HTEXT[i] = (uint8_t)("acgt"[splitmix() % 4]);
    for (int i = 0; i < NW; i++) F64[i] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * 4.0 - 2.0;
    for (int i = 0; i < 4 * NW; i++) F32[i] = (float)((double)(splitmix() >> 40) * 0x1p-24 * 4.0 - 2.0);
    for (int k = 0; k < 32; k++) {
        for (int c = 0; c < 6; c++) BODY[k * 7 + c] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * (c < 3 ? 20.0 : 0.2) - (c < 3 ? 10.0 : 0.1);
        BODY[k * 7 + 6] = 0.5 + (double)(splitmix() >> 11) * 0x1p-53;
    }
    for (int i = 0; i < 2 * NFFT; i++) FFTIN[i] = (double)(int64_t)(splitmix() >> 11) * 0x1p-52 * 2.0 - 1.0;
    gen_spmv();
    gen_sdot();
    gen_expr();
    /* Twiddles e^{-2 pi i k / n}: computed once by the host libm, read by both sides. */
    for (int k = 0; k < NFFT / 2; k++) {
        FFTIN[2 * NFFT + 2 * k] = cos(-6.283185307179586 * k / NFFT);
        FFTIN[2 * NFFT + 2 * k + 1] = sin(-6.283185307179586 * k / NFFT);
    }
}

static int suite_cases(const Case **out) {
    static Case cases[] = {
        C(crc32, "hash", BYTES, B_ZERO, NB, 0),
        C(murmur32, "hash", U32, B_ZERO, NW / 16, NW / 16 * 4),
        C(arx_perm, "hash", U32, B_ZERO, 128, 128 * 64),
        C(sha256, "hash", U32, B_ZERO, NW / 16, 32),
        C(utf8, "parse", UTF8, B_ZERO, 0, 0),
        C(tokenize, "parse", SRC, B_ZERO, 0, 64),
        C(leb128, "parse", LEB, B_ZERO, 0, NLEB * 8),
        C(base64, "parse", BYTES, B_ZERO, NB, (NB + 2) / 3 * 4),
        C(vm, "dispatch", VMPROG, B_ZERO, 20000, 64),
        C(nfa, "dispatch", NFA, B_ZERO, 0, 0),
        C(fnchain, "dispatch", U64, B_ZERO, NW, NW * 8),
        C(qsort, "sort", U32, B_U32, NW, NW * 4),
        C(heapsort, "sort", U64, B_U64, NW, NW * 8),
        C(msort, "sort", U64, B_U64, NW, NW * 8),
        C(hsearch, "sort", HTEXT, B_ZERO, NTEXT, 0),
        C(htab, "struct", U64, B_ZERO, NW, 16384 * 16),
        C(dijkstra, "struct", BYTES, B_ZERO, 64, 64 * 64 * 8),
        C(bst, "struct", U32, B_ZERO, 4096, 4096 * 8 * 3),
        C(ufind, "struct", U64, B_ZERO, NW, NW * 8),
        C(nbody, "fp", BODY, B_BODY, 100, sizeof BODY),
        C(spectral, "fp", F64, B_ZERO, 100, 300 * 8),
        C(fft, "fp", FFTIN, B_FFT, NFFT, 2 * NFFT * 8),
        C(gemm_f32, "fp", F32, B_ZERO, 96, 96 * 96 * 4),
        C(gemm_f64, "fp", F64, B_ZERO, 64, 64 * 64 * 8),
        C(conv2d, "fp", F32, B_ZERO, 128, 124 * 124 * 4),
        C(satblend, "simd_int", BYTES, B_ZERO, NB / 2, NB / 2),
        C(prefix16, "simd_int", U32, B_ZERO, 2 * NW, 2 * NW * 2),
        C(hist4, "simd_int", BYTES, B_ZERO, NB, 1280 * 4),
        C(bytexl, "simd_int", SRC, B_ZERO, 0, NTEXT),
        C(bigmul32, "multiword", U32, B_ZERO, 256, 512 * 4),
        C(bigfib, "multiword", U64, B_ZERO, 3000, 64 * 8),
        C(mul128, "multiword", U64, B_ZERO, NW / 2, 16),
        C(bigmul, "multiword", U64, B_ZERO, 128, 256 * 8),
        C(spmv, "sparse", SPMV, B_ZERO, 0, SPROWS * 8),
        C(gather, "sparse", U32, B_ZERO, NW, 4096 * 4),
        C(sdot, "sparse", SDOT, B_ZERO, 0, 8),
        C(smallcalls, "call", U64, B_ZERO, NW, 0),
        C(rectree, "call", U64, B_ZERO, 15, 0),
        C(rdescent, "call", EXPR, B_ZERO, 0, 0),
        C(dot16, "narrow", U32, B_ZERO, NW, NW * 2),
        C(q15, "narrow", U32, B_ZERO, 2 * NW - 16, (2 * NW - 16) * 2),
        C(i8ops, "narrow", BYTES, B_ZERO, NB / 2, NB / 2),
        C(narrowabi, "narrow", BYTES, B_ZERO, NB / 4, NB / 4 * 2),
    };
    /* Lengths known only after init_inputs(). */
    cases[4].n = utf8_len;
    cases[5].n = src_len;
    cases[6].n = leb_len;
    cases[9].n = src_len;
    cases[28].n = src_len;
    cases[38].n = expr_len;
    *out = cases;
    return (int)(sizeof cases / sizeof cases[0]);
}
