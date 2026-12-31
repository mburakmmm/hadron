/* hadron_gcmap.h: for the runtimes of languages compiled with Hadron that have a garbage collector.
 *
 * A call with `[roots(%a, %b)]` in HIR (HIR.md section 9.2) keeps these references in the frame of its
 * function while the callee runs. Hadron writes where they lie into a section of the object file:
 * "hadron_gcmap" (ELF), "__TEXT,__hadron_gcmap" (Mach-O), ".hgcm$m" (COFF). This header finds and
 * reads it. It needs nothing but C99 and is not needed by programs without a collector.
 *
 * A collector that is reached from such a call knows two things about it: `pc`, the address the call
 * returns to, and `sp`, the stack pointer at the call (behind the return address on x86-64, that is the
 * value it has again after the return). From there it walks the stack:
 *
 *     hadron_gcmap_frame f;
 *     while (hadron_gcmap_find(begin, end, pc, &f)) {
 *         for (uint32_t i = 0; i < f.n_roots; i++) visit((void **)(sp + f.roots[i]));
 *         pc = *(void **)(sp + f.return_at);
 *         sp += f.frame_size;
 *     }
 *
 * `visit` may change the reference: the function goes on with the new one. The walk ends at the first
 * return address without a record, the caller that is not from Hadron. When that one was called by
 * Hadron code in turn, the runtime has to remember `pc` and `sp` of that call and walk from there too.
 *
 * A function that calls with an empty `roots()` as the last thing it does may be missing from the walk:
 * the call can become a jump. Nothing of its frame is alive then.
 *
 * `hadron_gcmap_find` reads the whole section each time. A collector that is not a test should put the
 * records into a table of its own once, with `hadron_gcmap_next`.
 */
#ifndef HADRON_GCMAP_H
#define HADRON_GCMAP_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define HADRON_GCMAP_MAGIC 0x4d434748u
#define HADRON_GCMAP_VERSION 1u

/* One call. All offsets are in bytes from the stack pointer at the call. */
typedef struct hadron_gcmap_frame {
    const char *pc;         /* the address the call returns to */
    uint32_t frame_size;    /* to the stack pointer of the caller at its call */
    uint32_t return_at;     /* where the function keeps its own return address */
    uint32_t n_roots;
    const uint32_t *roots;  /* where the references lie, in the order of `roots(...)` */
} hadron_gcmap_frame;

/* The section of the program or shared library that this header is compiled into. */
#if defined(__APPLE__)
extern const uint32_t hadron_gcmap_first_[] __asm("section$start$__TEXT$__hadron_gcmap");
extern const uint32_t hadron_gcmap_last_[] __asm("section$end$__TEXT$__hadron_gcmap");
#elif defined(_WIN32)
#if defined(_MSC_VER) && !defined(__clang__)
#pragma section(".hgcm$a", read)
#pragma section(".hgcm$z", read)
__declspec(allocate(".hgcm$a")) static const uint32_t hadron_gcmap_first_[1] = {0};
__declspec(allocate(".hgcm$z")) static const uint32_t hadron_gcmap_last_[1] = {0};
#else
__attribute__((section(".hgcm$a"), used)) static const uint32_t hadron_gcmap_first_[1] = {0};
__attribute__((section(".hgcm$z"), used)) static const uint32_t hadron_gcmap_last_[1] = {0};
#endif
#else
extern const uint32_t hadron_gcmap_first_[] __asm__("__start_hadron_gcmap") __attribute__((weak, visibility("hidden")));
extern const uint32_t hadron_gcmap_last_[] __asm__("__stop_hadron_gcmap") __attribute__((weak, visibility("hidden")));
#endif

static inline const uint32_t *hadron_gcmap_begin(void) { return hadron_gcmap_first_; }
static inline const uint32_t *hadron_gcmap_end(void) { return hadron_gcmap_last_; }

/* Reads the record at or behind `*at` into `out` and moves `*at` behind it; 0 at the end of the section,
 * and for a section of a version this header does not know. Start with `*at` = `hadron_gcmap_begin()`. */
static inline int hadron_gcmap_next(const uint32_t **at, const uint32_t *end, hadron_gcmap_frame *out) {
    const uint32_t *p = *at;
    for (;;) {
        /* Linkers fill up with zeros between the parts from different objects; no record starts with
         * a zero, because its return address does not lie in this section. */
        while (p < end && *p == 0) p++;
        if (p >= end) return 0;
        if (*p != HADRON_GCMAP_MAGIC) break;
        /* magic, size in bytes, version, number of records */
        if (end - p < 4 || p[2] != HADRON_GCMAP_VERSION) return 0;
        p += 4;
    }
    if (end - p < 4 || (size_t)(end - p) - 4 < p[3]) return 0;
    out->pc = (const char *)p + (int32_t)p[0];
    out->frame_size = p[1];
    out->return_at = p[2];
    out->n_roots = p[3];
    out->roots = p + 4;
    *at = p + 4 + p[3];
    return 1;
}

/* The record of the call that returns to `pc`; 0 if there is none. */
static inline int hadron_gcmap_find(const uint32_t *begin, const uint32_t *end, const void *pc, hadron_gcmap_frame *out) {
    while (hadron_gcmap_next(&begin, end, out))
        if (out->pc == (const char *)pc) return 1;
    return 0;
}

#ifdef __cplusplus
}
#endif
#endif
