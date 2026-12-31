#include "hadron.h"

#include <stddef.h>
#include <stdio.h>
#include <string.h>

#define CHECK(cond)                                                            \
    do {                                                                       \
        if (!(cond)) {                                                         \
            fprintf(stderr, "FAIL at %s:%d: %s\n", __FILE__, __LINE__, #cond); \
            return 1;                                                          \
        }                                                                      \
    } while (0)

static int check_status_name(hc_status_t code, const char *expected) {
    const char *actual = hc_status_name(code);
    if (actual == NULL || strcmp(actual, expected) != 0) {
        fprintf(stderr, "FAIL: hc_status_name(%d) = \"%s\", expected \"%s\"\n",
                code, actual ? actual : "(null)", expected);
        return 1;
    }
    return 0;
}

int main(void) {
    /* 1. ABI version & status names */
    const uint32_t abi = hc_get_abi_version();
    CHECK(HC_ABI_VERSION_MAJOR(abi) == 0 && HC_ABI_VERSION_MINOR(abi) == 6);
    if (check_status_name(HC_STATUS_OK, "ok") != 0) return 1;
    if (check_status_name(HC_STATUS_INVALID_ARGUMENT, "invalid_argument") != 0) return 1;
    if (check_status_name(HC_STATUS_VERIFICATION_FAILED, "verification_failed") != 0) return 1;
    if (check_status_name(HC_STATUS_BUSY, "busy") != 0) return 1;
    if (check_status_name((hc_status_t)-999, "unknown") != 0) return 1;

    /* 2. Options validation */
    hc_context_t *ctx = NULL;
    hc_context_options_t bad_opts;
    memset(&bad_opts, 0, sizeof(bad_opts));
    bad_opts.struct_size = 4;
    bad_opts.version = HC_CONTEXT_OPTIONS_VERSION;
    CHECK(hc_context_create(&bad_opts, &ctx) == HC_STATUS_INVALID_ARGUMENT);
    CHECK(ctx == NULL);

    hc_context_options_t bad_ver;
    memset(&bad_ver, 0, sizeof(bad_ver));
    bad_ver.struct_size = sizeof(bad_ver);
    bad_ver.version = 999u;
    CHECK(hc_context_create(&bad_ver, &ctx) == HC_STATUS_UNSUPPORTED);
    CHECK(ctx == NULL);

    hc_context_options_t opts;
    memset(&opts, 0, sizeof(opts));
    opts.struct_size = sizeof(opts);
    opts.version = HC_CONTEXT_OPTIONS_VERSION;
    opts.max_interp_steps = 10000u;
    CHECK(hc_context_create(&opts, &ctx) == HC_STATUS_OK);
    CHECK(ctx != NULL);

    /* Every limit can be set, and what exceeds one says its name and value. */
    {
        static const char text[] = "hir 0.1\nmodule @m\n\nfunc @f(%a: i64) -> i64 [cc(c), export] {\nentry:\n"
                                   "    %b = add %a, 1\n    %c = add %b, %b\n    ret %c\n}\n";
        static const struct { size_t field; const char *want; } cases[] = {
            {offsetof(hc_context_options_t, max_types), "resource limit max_types (1) exceeded"},
            {offsetof(hc_context_options_t, max_symbols), "resource limit max_symbols (1) exceeded"},
            {offsetof(hc_context_options_t, max_insts_per_func), "resource limit max_insts_per_func (1) exceeded"},
        };
        hc_context_t *lim = NULL;
        hc_module_t *lm = NULL;
        hc_diagnostics_t *ld = NULL;
        for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++) {
            hc_context_options_t lo;
            memset(&lo, 0, sizeof lo);
            lo.struct_size = sizeof lo;
            lo.version = HC_CONTEXT_OPTIONS_VERSION;
            uint32_t one = 1u;
            memcpy((char *)&lo + cases[i].field, &one, sizeof one);
            CHECK(hc_context_create(&lo, &lim) == HC_STATUS_OK);
            CHECK(hc_module_parse(lim, (const uint8_t *)text, sizeof text - 1, &lm, &ld) == HC_STATUS_RESOURCE_LIMIT);
            uint64_t n_diag = 0;
            CHECK(lm == NULL && ld != NULL && hc_diagnostics_count(ld, &n_diag) == HC_STATUS_OK && n_diag == 1u);
            hc_diagnostic_view_t dv;
            memset(&dv, 0, sizeof dv);
            dv.struct_size = sizeof dv;
            CHECK(hc_diagnostics_get(ld, 0, &dv) == HC_STATUS_OK);
            CHECK(dv.message_len == strlen(cases[i].want) && memcmp(dv.message, cases[i].want, (size_t)dv.message_len) == 0);
            hc_diagnostics_destroy(ld);
            ld = NULL;
            CHECK(hc_context_destroy(lim) == HC_STATUS_OK);
        }
        /* A caller built for ABI 0.5 passes the shorter struct: what lies behind it is not read. */
        hc_context_options_t shorter;
        memset(&shorter, 0xff, sizeof shorter);
        memset(&shorter, 0, offsetof(hc_context_options_t, max_nesting_depth));
        shorter.struct_size = (uint32_t)offsetof(hc_context_options_t, max_nesting_depth);
        shorter.version = HC_CONTEXT_OPTIONS_VERSION;
        CHECK(hc_context_create(&shorter, &lim) == HC_STATUS_OK);
        CHECK(hc_module_parse(lim, (const uint8_t *)text, sizeof text - 1, &lm, &ld) == HC_STATUS_OK);
        CHECK(hc_module_destroy(lm) == HC_STATUS_OK);
        lm = NULL;
        CHECK(hc_context_destroy(lim) == HC_STATUS_OK);
        shorter.struct_size = sizeof shorter;
        CHECK(hc_context_create(&shorter, &lim) == HC_STATUS_INVALID_ARGUMENT); /* nesting depth over 1024 */
    }

    /* 3. Target creation & invalid triple rejection */
    hc_target_t *bad_tgt = NULL;
    const char *bad_triple = "mips-unknown-elf";
    CHECK(hc_target_create(ctx, (const uint8_t *)bad_triple, strlen(bad_triple), &bad_tgt) == HC_STATUS_UNSUPPORTED);
    CHECK(bad_tgt == NULL);

    hc_target_t *tgt = NULL;
    const char *mac_triple = "arm64-apple-darwin";
    CHECK(hc_target_create(ctx, (const uint8_t *)mac_triple, strlen(mac_triple), &tgt) == HC_STATUS_OK);
    CHECK(tgt != NULL);

    const char *canon = NULL;
    uint64_t canon_len = 0;
    uint32_t ptr_bits = 0;
    CHECK(hc_target_canonical_triple(tgt, &canon, &canon_len) == HC_STATUS_OK);
    CHECK(canon_len == strlen("aarch64-apple-darwin"));
    CHECK(memcmp(canon, "aarch64-apple-darwin", (size_t)canon_len) == 0);
    CHECK(hc_target_pointer_bits(tgt, &ptr_bits) == HC_STATUS_OK);
    CHECK(ptr_bits == 64u);

    uint32_t cap_flags = 0;
    const uint32_t expected_caps = HC_CAP_INTERPRETER | HC_CAP_AOT_O0 | HC_CAP_PIC_BASELINE | HC_CAP_AOT_O1 |
        HC_CAP_AOT_O2 | HC_CAP_AOT_O3 | HC_CAP_AOT_OS | HC_CAP_AOT_OZ | HC_CAP_SIMD128;
    CHECK(hc_target_get_capabilities(tgt, &cap_flags) == HC_STATUS_OK);
    CHECK(cap_flags == expected_caps);
    CHECK((cap_flags & (HC_CAP_JIT | HC_CAP_NFE | HC_CAP_GPU)) == 0u);
    CHECK(hc_target_get_capabilities(tgt, NULL) == HC_STATUS_INVALID_ARGUMENT);
    CHECK(hc_target_get_capabilities(NULL, &cap_flags) == HC_STATUS_INVALID_ARGUMENT);

    /* Context cannot be destroyed while target is alive */
    CHECK(hc_context_destroy(ctx) == HC_STATUS_BUSY);

    /* 4. Parse, print, verify, and execute textual HIR */
    const char *sum_hir =
        "hir 0.1\n"
        "module @c_smoke\n"
        "func @sum(%n: i64) -> i64 {\n"
        "entry:\n"
        "    jump loop(0, 0)\n"
        "loop(%i: i64, %acc: i64):\n"
        "    %more = icmp.ult %i, %n\n"
        "    branch %more, body, exit(%acc)\n"
        "body:\n"
        "    %next = add %i, 1\n"
        "    %total = add %acc, %i\n"
        "    jump loop(%next, %total)\n"
        "exit(%result: i64):\n"
        "    ret %result\n"
        "}\n"
        "func @div0(%a: i32, %b: i32) -> i32 {\n"
        "entry:\n"
        "    %q = sdiv %a, %b\n"
        "    ret %q\n"
        "}\n";

    hc_module_t *mod = NULL;
    hc_diagnostics_t *diag = NULL;
    CHECK(hc_module_parse(ctx, (const uint8_t *)sum_hir, strlen(sum_hir), &mod, &diag) == HC_STATUS_OK);
    CHECK(mod != NULL);
    CHECK(diag == NULL);

    /* Unverified execution rejected */
    hc_interp_result_t *res = NULL;
    hc_value_t sum_arg = {HC_VAL_I64, 0, 10u};
    CHECK(hc_interp_run(mod, tgt, (const uint8_t *)"sum", 3u, &sum_arg, 1u, &res) == HC_STATUS_VERIFICATION_FAILED);
    CHECK(res == NULL);

    /* Verify and print */
    CHECK(hc_module_verify(mod, &diag) == HC_STATUS_OK);
    CHECK(diag == NULL);

    hc_buffer_t *printed = NULL;
    CHECK(hc_module_print(mod, &printed) == HC_STATUS_OK);
    const uint8_t *buf_ptr = NULL;
    uint64_t buf_len = 0;
    CHECK(hc_buffer_view(printed, &buf_ptr, &buf_len) == HC_STATUS_OK);
    CHECK(buf_len > 0 && buf_ptr != NULL);
    hc_buffer_destroy(printed);

    /* Execute sum(10) == 45 */
    CHECK(hc_interp_run(mod, tgt, (const uint8_t *)"sum", 3u, &sum_arg, 1u, &res) == HC_STATUS_OK);
    uint32_t res_kind = 99u;
    uint64_t val_count = 0;
    uint64_t steps = 0;
    hc_value_t out_val;
    memset(&out_val, 0, sizeof(out_val));
    CHECK(hc_interp_result_kind(res, &res_kind) == HC_STATUS_OK);
    CHECK(res_kind == HC_INTERP_RETURNED);
    CHECK(hc_interp_result_steps(res, &steps) == HC_STATUS_OK);
    CHECK(steps > 0);
    CHECK(hc_interp_result_value_count(res, &val_count) == HC_STATUS_OK);
    CHECK(val_count == 1u);
    CHECK(hc_interp_result_value_get(res, 0u, &out_val) == HC_STATUS_OK);
    CHECK(out_val.kind == HC_VAL_I64 && out_val.bits == 45u);
    hc_interp_result_destroy(res);
    res = NULL;

    /* Execute div0(10, 0) -> HC_INTERP_TRAPPED("division_by_zero") */
    hc_value_t div_args[2] = {
        {HC_VAL_I32, 0, 10u},
        {HC_VAL_I32, 0, 0u},
    };
    CHECK(hc_interp_run(mod, tgt, (const uint8_t *)"div0", 4u, div_args, 2u, &res) == HC_STATUS_OK);
    CHECK(hc_interp_result_kind(res, &res_kind) == HC_STATUS_OK);
    CHECK(res_kind == HC_INTERP_TRAPPED);
    const char *trap_msg = NULL;
    uint64_t trap_len = 0;
    CHECK(hc_interp_result_message(res, &trap_msg, &trap_len) == HC_STATUS_OK);
    CHECK(trap_len == strlen("division_by_zero"));
    CHECK(memcmp(trap_msg, "division_by_zero", (size_t)trap_len) == 0);
    hc_interp_result_destroy(res);
    res = NULL;

    CHECK(hc_module_destroy(mod) == HC_STATUS_OK);
    mod = NULL;

    /* 5. Malformed & invalid HIR diagnostics inspection */
    const char *bad_hir =
        "hir 0.1\n"
        "module @bad\n"
        "func @f(%x: i32) -> i32 {\n"
        "entry:\n"
        "    %r = add 1, 2\n"
        "    ret %r\n"
        "}\n";
    CHECK(hc_module_parse(ctx, (const uint8_t *)bad_hir, strlen(bad_hir), &mod, &diag) == HC_STATUS_OK);
    CHECK(hc_module_verify(mod, &diag) == HC_STATUS_VERIFICATION_FAILED);
    CHECK(diag != NULL);
    uint64_t d_count = 0;
    CHECK(hc_diagnostics_count(diag, &d_count) == HC_STATUS_OK);
    CHECK(d_count >= 1u);
    hc_diagnostic_view_t d_view;
    memset(&d_view, 0, sizeof(d_view));
    CHECK(hc_diagnostics_get(diag, 0u, &d_view) == HC_STATUS_OK);
    CHECK(d_view.code_len == strlen("HIR-E021"));
    CHECK(memcmp(d_view.code, "HIR-E021", (size_t)d_view.code_len) == 0);
    CHECK(d_view.has_span == 1u && d_view.span_line == 5u);
    hc_diagnostics_destroy(diag);
    diag = NULL;

    CHECK(hc_module_destroy(mod) == HC_STATUS_OK);
    mod = NULL;

    /* 6. Native C builder path */
    CHECK(hc_module_create(ctx, (const uint8_t *)"builder_mod", 11u, &mod) == HC_STATUS_OK);
    uint32_t fid = 0, bid = 0, p0 = 0, c7 = 0, sum_v = 0;
    const uint32_t i64_ty = HC_TYPE_I64;
    CHECK(hc_module_add_func(mod, (const uint8_t *)"add7", 4u, &i64_ty, 1u, &i64_ty, 1u, &fid) == HC_STATUS_OK);
    CHECK(hc_func_add_block(mod, fid, NULL, 0u, &bid) == HC_STATUS_OK);
    CHECK(hc_func_get_param(mod, fid, 0u, &p0) == HC_STATUS_OK);
    CHECK(hc_func_append_const_i64(mod, fid, bid, 7, &c7) == HC_STATUS_OK);
    {
        /* ABI 0.5: source locations. */
        const uint8_t *file = (const uint8_t *)"prog.x";
        CHECK(hc_func_set_next_loc(mod, fid, 3u, 12u, 5u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_module_add_file(mod, 0u, file, 6u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_module_add_file(mod, 3u, file, 0u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_module_add_file(NULL, 3u, file, 6u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_module_add_file(mod, 3u, file, 6u) == HC_STATUS_OK);
        CHECK(hc_module_add_file(mod, 3u, file, 6u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_func_set_loc(mod, 99u, 3u, 11u, 1u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_func_set_loc(mod, fid, 3u, 1u << 24, 1u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_func_set_loc(mod, fid, 3u, 11u, 1u << 16) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_func_set_loc(mod, fid, 3u, 11u, 1u) == HC_STATUS_OK);
        CHECK(hc_func_set_next_loc(mod, fid, 3u, 12u, 5u) == HC_STATUS_OK);
    }
    CHECK(hc_func_append_binop(mod, fid, bid, (const uint8_t *)"add", 3u, p0, c7, &sum_v) == HC_STATUS_OK);
    CHECK(hc_func_set_next_loc(mod, fid, 0u, 0u, 0u) == HC_STATUS_OK);
    CHECK(hc_func_append_ret(mod, fid, bid, &sum_v, 1u) == HC_STATUS_OK);
    CHECK(hc_module_verify(mod, &diag) == HC_STATUS_OK);
    {
        hc_buffer_t *text = NULL;
        const uint8_t *bytes = NULL;
        uint64_t n = 0;
        CHECK(hc_module_print(mod, &text) == HC_STATUS_OK);
        CHECK(hc_buffer_view(text, &bytes, &n) == HC_STATUS_OK);
        const char *want[] = {"file 3 \"prog.x\"", "loc(3, 11, 1)", " [loc(12, 5)]\n    ret %"};
        for (int w = 0; w < 3; w++) {
            const uint64_t len = strlen(want[w]);
            int found = 0;
            for (uint64_t i = 0; i + len <= n; i++) found |= memcmp(bytes + i, want[w], len) == 0;
            CHECK(found);
        }
        hc_buffer_destroy(text);
    }
    CHECK(diag == NULL);

    hc_value_t b_arg = {HC_VAL_I64, 0, 35u};
    CHECK(hc_interp_run(mod, tgt, (const uint8_t *)"add7", 4u, &b_arg, 1u, &res) == HC_STATUS_OK);
    CHECK(hc_interp_result_value_get(res, 0u, &out_val) == HC_STATUS_OK);
    CHECK(out_val.bits == 42u);
    hc_interp_result_destroy(res);

    /* 7. Object emission via C ABI (unknown level rejected; O0..Oz valid Mach-O) */
    hc_buffer_t *obj_buf = NULL;
    CHECK(hc_emit_object(mod, tgt, 6u, &obj_buf, &diag) == HC_STATUS_UNSUPPORTED);
    CHECK(obj_buf == NULL && diag != NULL);
    hc_diagnostics_destroy(diag);
    diag = NULL;

    CHECK(hc_emit_object(mod, tgt, HC_OPT_O1, &obj_buf, &diag) == HC_STATUS_OK);
    CHECK(diag == NULL && obj_buf != NULL);
    hc_buffer_destroy(obj_buf);
    obj_buf = NULL;

    const uint32_t speed_size_levels[4] = { HC_OPT_O2, HC_OPT_O3, HC_OPT_OS, HC_OPT_OZ };
    for (size_t li = 0; li < 4; li++) {
        CHECK(hc_emit_object(mod, tgt, speed_size_levels[li], &obj_buf, &diag) == HC_STATUS_OK);
        CHECK(diag == NULL && obj_buf != NULL);
        hc_buffer_destroy(obj_buf);
        obj_buf = NULL;
    }

    /* x86_64-unknown-linux-gnu emits ELF64 (EM_X86_64 = 62) */
    hc_target_t *linux_x64 = NULL;
    const char *x64_triple = "x86_64-unknown-linux-gnu";
    CHECK(hc_target_create(ctx, (const uint8_t *)x64_triple, strlen(x64_triple), &linux_x64) == HC_STATUS_OK);
    CHECK(hc_emit_object(mod, linux_x64, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_OK);
    CHECK(diag == NULL && obj_buf != NULL);
    const uint8_t *x64_ptr = NULL;
    uint64_t x64_len = 0;
    CHECK(hc_buffer_view(obj_buf, &x64_ptr, &x64_len) == HC_STATUS_OK);
    CHECK(x64_len >= 64u);
    CHECK(x64_ptr[0] == 0x7fu && x64_ptr[1] == 'E' && x64_ptr[2] == 'L' && x64_ptr[3] == 'F');
    {
        /* ABI 0.3: emission with options. */
        hc_buffer_t *pic_buf = NULL;
        hc_emit_options_t eo = {sizeof eo, HC_EMIT_OPTIONS_VERSION, HC_OPT_O2, HC_EMIT_PIC};
        CHECK(hc_emit_object_with_options(mod, linux_x64, &eo, &pic_buf, NULL) == HC_STATUS_OK);
        CHECK(pic_buf != NULL);
        hc_buffer_destroy(pic_buf);
        uint64_t full = 0, bare = 0;
        const uint8_t *bytes = NULL;
        eo.flags = 0u;
        CHECK(hc_emit_object_with_options(mod, linux_x64, &eo, &pic_buf, NULL) == HC_STATUS_OK);
        CHECK(hc_buffer_view(pic_buf, &bytes, &full) == HC_STATUS_OK);
        hc_buffer_destroy(pic_buf);
        eo.flags = HC_EMIT_NO_UNWIND_TABLES;
        CHECK(hc_emit_object_with_options(mod, linux_x64, &eo, &pic_buf, NULL) == HC_STATUS_OK);
        CHECK(hc_buffer_view(pic_buf, &bytes, &bare) == HC_STATUS_OK);
        hc_buffer_destroy(pic_buf);
        CHECK(bare < full);
        eo.flags = HC_EMIT_NO_UNWIND_TABLES | HC_EMIT_NO_LINE_TABLES;
        CHECK(hc_emit_object_with_options(mod, linux_x64, &eo, &pic_buf, NULL) == HC_STATUS_OK);
        CHECK(hc_buffer_view(pic_buf, &bytes, &full) == HC_STATUS_OK);
        hc_buffer_destroy(pic_buf);
        CHECK(full < bare);
        eo.flags = 1u << 31;
        CHECK(hc_emit_object_with_options(mod, linux_x64, &eo, &pic_buf, NULL) == HC_STATUS_UNSUPPORTED);
        CHECK(pic_buf == NULL);
        eo.flags = 0u;
        eo.struct_size = 4u;
        CHECK(hc_emit_object_with_options(mod, linux_x64, &eo, &pic_buf, NULL) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_emit_object_with_options(mod, linux_x64, NULL, &pic_buf, NULL) == HC_STATUS_INVALID_ARGUMENT);
    }
    CHECK(x64_ptr[4] == 2u && x64_ptr[18] == 0x3eu && x64_ptr[19] == 0x00u);
    hc_buffer_destroy(obj_buf);
    obj_buf = NULL;
    hc_target_destroy(linux_x64);

    /* x86_64-pc-windows-msvc emits PE/COFF (IMAGE_FILE_MACHINE_AMD64 = 0x8664 -> 0x64, 0x86 LE) */
    hc_target_t *win_x64 = NULL;
    const char *win_x64_triple = "x86_64-pc-windows-msvc";
    CHECK(hc_target_create(ctx, (const uint8_t *)win_x64_triple, strlen(win_x64_triple), &win_x64) == HC_STATUS_OK);
    CHECK(hc_emit_object(mod, win_x64, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_OK);
    CHECK(diag == NULL && obj_buf != NULL);
    const uint8_t *coff_ptr = NULL;
    uint64_t coff_len = 0;
    CHECK(hc_buffer_view(obj_buf, &coff_ptr, &coff_len) == HC_STATUS_OK);
    CHECK(coff_len >= 20u);
    CHECK(coff_ptr[0] == 0x64u && coff_ptr[1] == 0x86u);
    hc_buffer_destroy(obj_buf);
    obj_buf = NULL;
    hc_target_destroy(win_x64);

    /* ABI 0.2: CPU/feature negotiation is reported and honored by hc_emit_object. */
    {
        hc_target_t *x64 = NULL;
        CHECK(hc_target_create(ctx, (const uint8_t *)x64_triple, strlen(x64_triple), &x64) == HC_STATUS_OK);
        const char *feat = NULL;
        uint64_t feat_len = 0;
        uint32_t caps = 0;
        CHECK(hc_target_get_features(x64, &feat, &feat_len) == HC_STATUS_OK);
        CHECK(feat_len == 5u && memcmp(feat, "+sse2", 5) == 0);
        CHECK(hc_target_get_capabilities(x64, &caps) == HC_STATUS_OK);
        CHECK((caps & HC_CAP_SIMD128) != 0u && (caps & HC_CAP_SIMD256) == 0u);

        /* No C calling convention here passes a 512-bit vector: rejected with a diagnostic. */
        const char *wide_hir =
            "hir 0.1\nmodule @w\nrequires [simd]\n"
            "func @w(%x: vec<8, f64>) -> f64 [cc(c)] {\nentry:\n    %r = extractlane %x, 0\n    ret %r\n}\n";
        hc_module_t *wmod = NULL;
        CHECK(hc_module_parse(ctx, (const uint8_t *)wide_hir, strlen(wide_hir), &wmod, &diag) == HC_STATUS_OK);
        CHECK(hc_module_verify(wmod, &diag) == HC_STATUS_OK);
        CHECK(hc_emit_object(wmod, x64, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_UNSUPPORTED);
        CHECK(obj_buf == NULL && diag != NULL);
        hc_diagnostics_destroy(diag);
        diag = NULL;
        CHECK(hc_module_destroy(wmod) == HC_STATUS_OK);

        /* A private function gets it by address. */
        const char *priv_hir =
            "hir 0.1\nmodule @p\nrequires [simd]\n"
            "func @p(%x: vec<8, f64>) -> f64 {\nentry:\n    %r = extractlane %x, 0\n    ret %r\n}\n";
        CHECK(hc_module_parse(ctx, (const uint8_t *)priv_hir, strlen(priv_hir), &wmod, &diag) == HC_STATUS_OK);
        CHECK(hc_module_verify(wmod, &diag) == HC_STATUS_OK);
        CHECK(hc_emit_object(wmod, x64, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_OK);
        CHECK(diag == NULL && obj_buf != NULL);
        hc_buffer_destroy(obj_buf);
        obj_buf = NULL;
        CHECK(hc_module_destroy(wmod) == HC_STATUS_OK);

        /* ffloor is one roundsd with SSE4.1 (x86-64-v2) and a longer sequence at baseline. */
        const char *floor_hir =
            "hir 0.1\nmodule @fl\n"
            "func @fl(%x: f64) -> f64 [cc(c), export] {\nentry:\n    %r = ffloor %x\n    ret %r\n}\n";
        hc_module_t *fmod = NULL;
        CHECK(hc_module_parse(ctx, (const uint8_t *)floor_hir, strlen(floor_hir), &fmod, &diag) == HC_STATUS_OK);
        CHECK(hc_module_verify(fmod, &diag) == HC_STATUS_OK);
        const uint8_t *fl_ptr = NULL;
        uint64_t base_len = 0;
        uint64_t v2_len = 0;
        CHECK(hc_emit_object(fmod, x64, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_OK);
        CHECK(diag == NULL && obj_buf != NULL);
        CHECK(hc_buffer_view(obj_buf, &fl_ptr, &base_len) == HC_STATUS_OK);
        hc_buffer_destroy(obj_buf);
        obj_buf = NULL;

        /* Invalid names keep the previous selection. */
        CHECK(hc_target_set_cpu(x64, (const uint8_t *)"pentium", 7u, NULL, 0u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_target_set_cpu(x64, NULL, 0u, (const uint8_t *)"sse4.1", 6u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_target_set_cpu(NULL, NULL, 0u, NULL, 0u) == HC_STATUS_INVALID_ARGUMENT);
        CHECK(hc_target_get_features(x64, &feat, &feat_len) == HC_STATUS_OK);
        CHECK(feat_len == 5u && memcmp(feat, "+sse2", 5) == 0);

        CHECK(hc_target_set_cpu(x64, (const uint8_t *)"x86-64-v2", 9u, NULL, 0u) == HC_STATUS_OK);
        CHECK(hc_target_get_features(x64, &feat, &feat_len) == HC_STATUS_OK);
        CHECK(feat_len == strlen("+sse2,+sse4.1,+popcnt") && memcmp(feat, "+sse2,+sse4.1,+popcnt", (size_t)feat_len) == 0);
        CHECK(hc_emit_object(fmod, x64, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_OK);
        CHECK(diag == NULL && obj_buf != NULL);
        CHECK(hc_buffer_view(obj_buf, &fl_ptr, &v2_len) == HC_STATUS_OK);
        CHECK(v2_len < base_len);
        hc_buffer_destroy(obj_buf);
        obj_buf = NULL;

        CHECK(hc_target_set_cpu(x64, (const uint8_t *)"x86-64-v3", 9u, NULL, 0u) == HC_STATUS_OK);
        CHECK(hc_target_get_capabilities(x64, &caps) == HC_STATUS_OK);
        CHECK((caps & HC_CAP_SIMD256) != 0u);
        CHECK(hc_target_set_cpu(x64, (const uint8_t *)"x86-64-v3", 9u, (const uint8_t *)"-avx2", 5u) == HC_STATUS_OK);
        CHECK(hc_target_get_capabilities(x64, &caps) == HC_STATUS_OK);
        CHECK((caps & HC_CAP_SIMD256) == 0u);

        CHECK(hc_module_destroy(fmod) == HC_STATUS_OK);
        hc_target_destroy(x64);
    }

    CHECK(hc_emit_object(mod, tgt, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_OK);
    CHECK(diag == NULL && obj_buf != NULL);
    const uint8_t *obj_ptr = NULL;
    uint64_t obj_len = 0;
    CHECK(hc_buffer_view(obj_buf, &obj_ptr, &obj_len) == HC_STATUS_OK);
    CHECK(obj_len >= 32u);
    CHECK(obj_ptr[0] == 0xcfu && obj_ptr[1] == 0xfau && obj_ptr[2] == 0xedu && obj_ptr[3] == 0xfeu);
    hc_buffer_destroy(obj_buf);
    obj_buf = NULL;

    hc_target_t *linux_arm64 = NULL;
    const char *arm64_linux_triple = "aarch64-unknown-linux-gnu";
    CHECK(hc_target_create(ctx, (const uint8_t *)arm64_linux_triple, strlen(arm64_linux_triple), &linux_arm64) == HC_STATUS_OK);
    CHECK(hc_emit_object(mod, linux_arm64, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_OK);
    CHECK(diag == NULL && obj_buf != NULL);
    const uint8_t *elf_ptr = NULL;
    uint64_t elf_len = 0;
    CHECK(hc_buffer_view(obj_buf, &elf_ptr, &elf_len) == HC_STATUS_OK);
    CHECK(elf_len >= 64u);
    /* ELF64 header: "\x7fELF", ELFCLASS64=2, EM_AARCH64=183 (0xb7, 0x00 LE at bytes 18..19) */
    CHECK(elf_ptr[0] == 0x7fu && elf_ptr[1] == 'E' && elf_ptr[2] == 'L' && elf_ptr[3] == 'F');
    CHECK(elf_ptr[4] == 2u && elf_ptr[18] == 0xb7u && elf_ptr[19] == 0x00u);
    hc_buffer_destroy(obj_buf);
    obj_buf = NULL;
    hc_target_destroy(linux_arm64);

    CHECK(hc_module_destroy(mod) == HC_STATUS_OK);
    mod = NULL;

    /* Unverified module rejected by hc_emit_object */
    CHECK(hc_module_create(ctx, (const uint8_t *)"unver", 5u, &mod) == HC_STATUS_OK);
    CHECK(hc_emit_object(mod, tgt, HC_OPT_O0, &obj_buf, &diag) == HC_STATUS_VERIFICATION_FAILED);
    CHECK(obj_buf == NULL && diag != NULL);
    hc_diagnostics_destroy(diag);
    diag = NULL;

    CHECK(hc_module_destroy(mod) == HC_STATUS_OK);

    hc_target_destroy(tgt);
    CHECK(hc_context_destroy(ctx) == HC_STATUS_OK);
    return 0;
}
