/* A mock runtime for gc_roots.hir (gcrt.c of the dev kit): its collector moves every object at every safepoint. */
#define GC_WANT 0xecd4276968365f06ull, 0x2c6b44388325054aull
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include "hadron_gcmap.h"
// A mock runtime: a collector that moves every object at every safepoint and poisons the old places,
// one that moves nothing, and reference counts. `sp` and `pc` come from the entries below.
typedef struct Obj { uint64_t id; struct Obj *fwd; struct Obj *f[2]; uint64_t d[2]; } Obj;
typedef struct { uint64_t a, b; } Pair;
typedef struct Stop { char *sp; void *pc; struct Stop *prev; } Stop;
enum { CAP = 6000 };
#if defined(__APPLE__)
#define N(s) "_" s
#else
#define N(s) s
#endif
#if defined(__aarch64__)
#define ENTRY(s) __asm__(".text\n.globl " N(s) "\n.p2align 2\n" N(s) ":\n mov x2, sp\n mov x3, x30\n b " N(s) "_impl\n");
#elif defined(_WIN32)
#define ENTRY(s) __asm__(".text\n.globl " s "\n" s ":\n leaq 8(%rsp), %r8\n movq (%rsp), %r9\n jmp " s "_impl\n");
#else
#define ENTRY(s) __asm__(".text\n.globl " s "\n.type " s ",@function\n" s ":\n leaq 8(%rsp), %rdx\n movq (%rsp), %rcx\n jmp " s "_impl\n");
#endif
ENTRY("gc_alloc") ENTRY("gc_poll") ENTRY("gc_pair") ENTRY("gc_back")
static Obj *space[2], *at[CAP];
static uint32_t cur, used, n_obj, allocs, collections, walked, seen_roots;
static uint64_t trace = 7;
static int moving, bad;
static Stop *stops;
static void fail(const char *m) { if (bad++ < 3) printf("BAD %s\n", m); }
static Obj *visit(Obj *o) {
    if (!o) return o;
    if (o < space[!cur] || o >= space[!cur] + CAP || ((char *)o - (char *)space[!cur]) % sizeof(Obj) || o->id >= n_obj || (!o->fwd && at[o->id] != o)) { fail("root"); return NULL; }
    if (!o->fwd) { Obj *n = &space[cur][used++]; *n = *o; o->fwd = n; at[n->id] = n; }
    return o->fwd;
}
static void walk(char *sp, const void *pc) {
    hadron_gcmap_frame f; int any = 0;
    while (hadron_gcmap_find(hadron_gcmap_begin(), hadron_gcmap_end(), pc, &f)) {
        any = 1; walked++;
        if (f.return_at + 8 > f.frame_size) fail("frame");
        for (uint32_t i = 0; i < f.n_roots; i++) {
            if (f.roots[i] + 8 > f.return_at || f.roots[i] % 8) { fail("offset"); continue; }
            Obj **r = (Obj **)(sp + f.roots[i]);
            seen_roots++; *r = visit(*r);
        }
        pc = *(void **)(sp + f.return_at); sp += f.frame_size;
    }
    // `roots()` in tail position may be a jump: C code that Hadron code returns to is then the first frame.
    if (!any && !stops) fail("no record");
}
static void collect(char *sp, void *pc) {
    if (allocs > 400 && allocs % 16) return;
    collections++;
    if (!moving) return;
    uint32_t old = used;
    cur = !cur; used = 0;
    walk(sp, pc);
    for (Stop *s = stops; s; s = s->prev) walk(s->sp, s->pc);
    for (uint32_t i = 0; i < used; i++) for (int k = 0; k < 2; k++) space[cur][i].f[k] = visit(space[cur][i].f[k]);
    memset(space[!cur], 0xdd, old * sizeof(Obj));
}
Obj *gc_alloc_impl(uint64_t tag, uint64_t x, char *sp, void *pc) {
    allocs++; collect(sp, pc);
    if (used == CAP || n_obj == CAP) { printf("0 full\n"); exit(0); }
    Obj *o = &space[cur][used++]; memset(o, 0, sizeof *o);
    o->id = n_obj; at[n_obj++] = o; o->d[0] = tag; o->d[1] = x; trace = trace * 31 + tag;
    return o;
}
uint64_t gc_poll_impl(uint64_t a, uint64_t b, char *sp, void *pc) { collect(sp, pc); return a * 5 + b; }
Pair gc_pair_impl(Pair p, char *sp, void *pc) { collect(sp, pc); return (Pair){ p.b * 3 + 1, p.a ^ p.b }; }
uint64_t gc_called(uint64_t a, Obj *o);
// The object goes on to Hadron code again; the caller's frame holds it, this one does not.
uint64_t gc_back_impl(uint64_t a, Obj *o, char *sp, void *pc) {
    Stop s = { sp, pc, stops }; stops = &s;
    uint64_t r = gc_called(a, o); stops = s.prev; return r + 1;
}
void gc_note(uint64_t v) { trace = trace * 1000003 + v; }
uint64_t gc_sum(uint64_t n, ...) { va_list l; va_start(l, n); uint64_t s = n; for (uint64_t i = 0; i < n; i++) s = s * 3 + va_arg(l, uint64_t); va_end(l); return s; }
// Reference counts: nothing moves. The order of the calls is part of the trace.
typedef struct Rc { uint64_t n, v; } Rc;
static Rc rcs[4096]; static uint32_t n_rc; static int rc_live;
Rc *rc_new(uint64_t v) { Rc *r = &rcs[n_rc++ % 4096]; if (r->n) fail("rc pool"); r->n = 1; r->v = v; rc_live++; trace = trace * 33 + v; return r; }
void rc_retain(Rc *r) { if (!r->n) fail("retain of a dead object"); r->n++; trace = trace * 37 + r->v; }
void rc_release(Rc *r) { if (!r->n) { fail("release of a dead object"); return; } trace = trace * 41 + r->v; if (!--r->n) { trace = trace * 43 + r->v; r->v = 0xdddd; rc_live--; } }
uint64_t gc_main(uint64_t a);
int main(int argc, char **argv) {
    moving = argc < 2; space[0] = malloc(CAP * sizeof(Obj)); space[1] = malloc(CAP * sizeof(Obj));
    uint64_t r = 0; for (uint64_t i = 0; i < 3; i++) r = r * 31 + gc_main(i);
    if (rc_live) fail("leak");
#ifdef GC_WANT
    const uint64_t want[2] = { GC_WANT }; // what the collector that moves nothing gives
    if (r != want[0] || trace != want[1]) fail("result");
#endif
    printf("%d %016llx %016llx allocs %u rc %u\n", bad, (unsigned long long)r, (unsigned long long)trace, allocs, n_rc);
    fprintf(stderr, "frames %u roots %u collections %u\n", walked, seen_roots, collections);
    return bad != 0;
}
