#ifndef HADRON_H
#define HADRON_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef int32_t hc_status_t;

#define HC_STATUS_OK ((hc_status_t)0)
#define HC_STATUS_INVALID_ARGUMENT ((hc_status_t)-1)
#define HC_STATUS_INVALID_INPUT ((hc_status_t)-2)
#define HC_STATUS_VERIFICATION_FAILED ((hc_status_t)-3)
#define HC_STATUS_UNSUPPORTED ((hc_status_t)-4)
#define HC_STATUS_OUT_OF_MEMORY ((hc_status_t)-5)
#define HC_STATUS_RESOURCE_LIMIT ((hc_status_t)-6)
#define HC_STATUS_BUSY ((hc_status_t)-7)
#define HC_STATUS_STALE_HANDLE ((hc_status_t)-8)
#define HC_STATUS_IO_ERROR ((hc_status_t)-9)
#define HC_STATUS_INTERNAL_ERROR ((hc_status_t)-10)

#define HC_ABI_VERSION_MAJOR(v) ((uint16_t)(((uint32_t)(v) >> 16) & 0xFFFFu))
#define HC_ABI_VERSION_MINOR(v) ((uint16_t)((uint32_t)(v) & 0xFFFFu))

typedef struct hc_context hc_context_t;
typedef struct hc_target hc_target_t;
typedef struct hc_module hc_module_t;
typedef struct hc_diagnostics hc_diagnostics_t;
typedef struct hc_buffer hc_buffer_t;
typedef struct hc_interp_result hc_interp_result_t;

#define HC_CONTEXT_OPTIONS_VERSION 1u

/* Set struct_size to sizeof(hc_context_options_t) and version to the constant above; a limit of 0 keeps the
 * default. */
typedef struct {
    uint32_t struct_size;
    uint32_t version;
    uint64_t max_input_bytes;
    uint64_t max_ir_values;
    uint32_t max_diagnostics;
    uint32_t reserved;
    uint64_t max_interp_steps;
    /* ABI 0.6 (append-only): the rest of the limits on a module. What exceeds one is refused with
     * HC_STATUS_RESOURCE_LIMIT, and parsing gives a diagnostic with the name and value of the limit.
     * max_ir_values is the limit on the values of one function. max_symbols counts every distinct name,
     * those of values and blocks too. max_nesting_depth may be 1024 at most. */
    uint32_t max_nesting_depth;
    uint32_t max_types;
    uint32_t max_symbols;
    uint32_t max_functions;
    uint32_t max_blocks_per_func;
    uint32_t max_insts_per_func;
    uint32_t max_vector_lanes;
    uint32_t max_aggregate_fields;
} hc_context_options_t;

#define HC_SEVERITY_ERROR 0u
#define HC_SEVERITY_WARNING 1u
#define HC_SEVERITY_NOTE 2u

typedef struct {
    uint32_t struct_size;
    uint32_t severity;
    const char *code;
    uint64_t code_len;
    const char *message;
    uint64_t message_len;
    uint8_t has_span;
    uint8_t reserved[3];
    uint32_t span_start;
    uint32_t span_end;
    uint32_t span_line;
    uint32_t span_col;
} hc_diagnostic_view_t;

#define HC_TYPE_VOID 0u
#define HC_TYPE_BOOL 1u
#define HC_TYPE_I8 2u
#define HC_TYPE_I16 3u
#define HC_TYPE_I32 4u
#define HC_TYPE_I64 5u
#define HC_TYPE_ISIZE 6u
#define HC_TYPE_F32 7u
#define HC_TYPE_F64 8u
#define HC_TYPE_PTR 9u

#define HC_VAL_BOOL 1u
#define HC_VAL_I8 2u
#define HC_VAL_I16 3u
#define HC_VAL_I32 4u
#define HC_VAL_I64 5u
#define HC_VAL_ISIZE 6u
#define HC_VAL_F32 7u
#define HC_VAL_F64 8u

typedef struct {
    uint32_t kind;
    uint32_t reserved;
    uint64_t bits;
} hc_value_t;

#define HC_INTERP_RETURNED 0u
#define HC_INTERP_TRAPPED 1u
#define HC_INTERP_MEMORY_VIOLATION 2u
#define HC_INTERP_RESOURCE_LIMIT 3u
#define HC_INTERP_UNSUPPORTED 4u

#define HC_OPT_O0 0u
#define HC_OPT_O1 1u
#define HC_OPT_O2 2u
#define HC_OPT_O3 3u
#define HC_OPT_OS 4u
#define HC_OPT_OZ 5u

/* ABI version and status names */
uint32_t hc_get_abi_version(void);
const char *hc_status_name(hc_status_t status);

/* Context lifecycle (opts may be NULL for defaults; destroy fails with HC_STATUS_BUSY if children live) */
hc_status_t hc_context_create(const hc_context_options_t *opts, hc_context_t **out);
hc_status_t hc_context_destroy(hc_context_t *ctx);

#define HC_CAP_INTERPRETER (1u << 0)
#define HC_CAP_AOT_O0 (1u << 1)
#define HC_CAP_PIC_BASELINE (1u << 2)
#define HC_CAP_JIT (1u << 3)
#define HC_CAP_NFE (1u << 4)
#define HC_CAP_GPU (1u << 5)
/* ABI 0.2 (append-only). AOT pipelines per optimization level. */
#define HC_CAP_AOT_O1 (1u << 6)
#define HC_CAP_AOT_O2 (1u << 7)
#define HC_CAP_AOT_O3 (1u << 8)
#define HC_CAP_AOT_OS (1u << 9)
#define HC_CAP_AOT_OZ (1u << 10)
/* Native SIMD width of the effective feature set (see hc_target_set_cpu), not of the host. */
#define HC_CAP_SIMD128 (1u << 11)
#define HC_CAP_SIMD256 (1u << 12)

/* Target resolution */
hc_status_t hc_target_create(hc_context_t *ctx, const uint8_t *triple, uint64_t len, hc_target_t **out);
hc_status_t hc_target_canonical_triple(const hc_target_t *target, const char **out_ptr, uint64_t *out_len);
hc_status_t hc_target_pointer_bits(const hc_target_t *target, uint32_t *out_bits);
hc_status_t hc_target_get_capabilities(const hc_target_t *target, uint32_t *out_flags);
/* ABI 0.2: select a CPU profile (e.g. "x86-64-v3", "apple-m1") and/or a "+f,-f" feature list for
 * later hc_emit_object calls on this target. Either may be NULL with length 0 to keep the
 * baseline. Invalid names: HC_STATUS_INVALID_ARGUMENT; known but unsupported features:
 * HC_STATUS_UNSUPPORTED; on error the previous selection is kept. Not thread-safe per target. */
hc_status_t hc_target_set_cpu(
    hc_target_t *target,
    const uint8_t *cpu,
    uint64_t cpu_len,
    const uint8_t *features,
    uint64_t features_len);
/* ABI 0.2: effective canonical feature list "+f1,+f2" (not NUL-terminated), owned by the target
 * and valid until hc_target_set_cpu or hc_target_destroy. */
hc_status_t hc_target_get_features(const hc_target_t *target, const char **out_ptr, uint64_t *out_len);
void hc_target_destroy(hc_target_t *target);

/* Module parsing, builder, verification, printing, and disposal.
 * When diag != NULL, *diag is set to NULL if no diagnostics were emitted, or to an owned
 * hc_diagnostics_t handle that the caller must release with hc_diagnostics_destroy(). */
hc_status_t hc_module_parse(
    hc_context_t *ctx,
    const uint8_t *bytes,
    uint64_t len,
    hc_module_t **out,
    hc_diagnostics_t **diag);

hc_status_t hc_module_create(
    hc_context_t *ctx,
    const uint8_t *name,
    uint64_t name_len,
    hc_module_t **out);

hc_status_t hc_module_add_func(
    hc_module_t *mod,
    const uint8_t *name,
    uint64_t name_len,
    const uint32_t *param_types,
    uint64_t param_count,
    const uint32_t *result_types,
    uint64_t result_count,
    uint32_t *out_func_id);

/* Optional narrow-integer (i8/i16) ABI extension attributes */
#define HC_ABI_EXT_NONE    0u
#define HC_ABI_EXT_SIGNEXT 1u
#define HC_ABI_EXT_ZEROEXT 2u

hc_status_t hc_func_set_param_ext(
    hc_module_t *mod,
    uint32_t func_id,
    uint32_t param_index,
    uint32_t abi_ext);

hc_status_t hc_func_set_result_ext(
    hc_module_t *mod,
    uint32_t func_id,
    uint32_t result_index,
    uint32_t abi_ext);

hc_status_t hc_func_add_block(
    hc_module_t *mod,
    uint32_t func_id,
    const uint32_t *param_types,
    uint64_t param_count,
    uint32_t *out_block_id);

hc_status_t hc_func_get_param(
    const hc_module_t *mod,
    uint32_t func_id,
    uint32_t param_index,
    uint32_t *out_value_id);

hc_status_t hc_func_get_block_param(
    const hc_module_t *mod,
    uint32_t func_id,
    uint32_t block_id,
    uint32_t param_index,
    uint32_t *out_value_id);

hc_status_t hc_func_append_const_i64(
    hc_module_t *mod,
    uint32_t func_id,
    uint32_t block_id,
    int64_t value,
    uint32_t *out_value_id);

hc_status_t hc_func_append_binop(
    hc_module_t *mod,
    uint32_t func_id,
    uint32_t block_id,
    const uint8_t *mnemonic,
    uint64_t mnemonic_len,
    uint32_t lhs_val,
    uint32_t rhs_val,
    uint32_t *out_value_id);

hc_status_t hc_func_append_ret(
    hc_module_t *mod,
    uint32_t func_id,
    uint32_t block_id,
    const uint32_t *values,
    uint64_t value_count);

/* ABI 0.5 (append-only). Source locations, `file` and `loc` in the text: they have no influence on code
 * and give debuggers their lines. File numbers start at 1 and are free otherwise; lines go up to
 * 16777215, columns up to 65535 (0: unknown). Line 0 takes a location back. */
hc_status_t hc_module_add_file(hc_module_t *mod, uint32_t number, const uint8_t *name, uint64_t name_len);
/* Where the function starts. */
hc_status_t hc_func_set_loc(hc_module_t *mod, uint32_t func_id, uint32_t file, uint32_t line, uint32_t column);
/* The location of every instruction appended to the function from now on. */
hc_status_t hc_func_set_next_loc(hc_module_t *mod, uint32_t func_id, uint32_t file, uint32_t line, uint32_t column);

hc_status_t hc_module_verify(hc_module_t *mod, hc_diagnostics_t **diag);
hc_status_t hc_module_print(const hc_module_t *mod, hc_buffer_t **out);
hc_status_t hc_emit_object(
    const hc_module_t *mod,
    const hc_target_t *target,
    uint32_t opt_level,
    hc_buffer_t **out,
    hc_diagnostics_t **diag);

/* ABI 0.3 (append-only). Emission with options; hc_emit_object is the same with no flags. */
#define HC_EMIT_OPTIONS_VERSION 1u
/* The object goes into a shared library. Needed on Linux; no effect on macOS and Windows, whose code always can. */
#define HC_EMIT_PIC (1u << 0)
/* ABI 0.4. Leave out the tables from which debuggers, profilers and crash reports read the callers of a function. */
#define HC_EMIT_NO_UNWIND_TABLES (1u << 1)
/* ABI 0.5. Leave out the source lines for debuggers, which functions with a location get. */
#define HC_EMIT_NO_LINE_TABLES (1u << 2)

typedef struct {
    uint32_t struct_size;
    uint32_t version;
    uint32_t opt_level;
    uint32_t flags;
} hc_emit_options_t;

hc_status_t hc_emit_object_with_options(
    const hc_module_t *mod,
    const hc_target_t *target,
    const hc_emit_options_t *opts,
    hc_buffer_t **out,
    hc_diagnostics_t **diag);
hc_status_t hc_module_destroy(hc_module_t *mod);

/* Owned byte buffer */
hc_status_t hc_buffer_view(const hc_buffer_t *buf, const uint8_t **data, uint64_t *len);
void hc_buffer_destroy(hc_buffer_t *buf);

/* Diagnostics inspection */
hc_status_t hc_diagnostics_count(const hc_diagnostics_t *diag, uint64_t *out_count);
hc_status_t hc_diagnostics_get(const hc_diagnostics_t *diag, uint64_t index, hc_diagnostic_view_t *out_view);
void hc_diagnostics_destroy(hc_diagnostics_t *diag);

/* Reference interpreter execution */
hc_status_t hc_interp_run(
    const hc_module_t *mod,
    const hc_target_t *target,
    const uint8_t *func_name,
    uint64_t func_name_len,
    const hc_value_t *args,
    uint64_t arg_count,
    hc_interp_result_t **out_result);

hc_status_t hc_interp_result_kind(const hc_interp_result_t *res, uint32_t *out_kind);
hc_status_t hc_interp_result_steps(const hc_interp_result_t *res, uint64_t *out_steps);
hc_status_t hc_interp_result_value_count(const hc_interp_result_t *res, uint64_t *out_count);
hc_status_t hc_interp_result_value_get(const hc_interp_result_t *res, uint64_t index, hc_value_t *out_val);
hc_status_t hc_interp_result_message(const hc_interp_result_t *res, const char **out_ptr, uint64_t *out_len);
void hc_interp_result_destroy(hc_interp_result_t *res);

#ifdef __cplusplus
}
#endif

#endif /* HADRON_H */
