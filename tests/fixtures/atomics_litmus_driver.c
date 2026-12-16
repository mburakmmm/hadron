#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdatomic.h>

extern void mp_publish(int64_t* data, int64_t* flag, int64_t iter);
extern int64_t mp_consume(int64_t* flag);
extern int64_t sb_thread0_seqcst(int64_t* x, int64_t* y);
extern int64_t sb_thread1_seqcst(int64_t* x, int64_t* y);
extern int64_t sb_thread0_fence(int64_t* x, int64_t* y);
extern int64_t sb_thread1_fence(int64_t* x, int64_t* y);
extern int64_t rmw_add_i64(int64_t* p, int64_t d);
extern int64_t rmw_sub_i64(int64_t* p, int64_t d);
extern int64_t rmw_xor_i64(int64_t* p, int64_t m);
extern int32_t rmw_max_s_i32(int32_t* p, int32_t v);
extern uint16_t rmw_min_u_i16(uint16_t* p, uint16_t v);
extern int32_t rmw_xchg_and_or_i32(int32_t* p, int32_t x, int32_t m, int32_t o);
extern int32_t cas_inc_strong_i32(int32_t* p, int32_t delta);
extern int64_t cas_inc_weak_i64(int64_t* p, int64_t delta);
extern uint8_t cas_inc_i8(uint8_t* p);
extern uint16_t cas_inc_i16(uint16_t* p);

// --- 1. Message Passing (MP) release/acquire litmus ---
enum { MP_ITERS = 20000 };
static int64_t mp_data[MP_ITERS + 1];
static int64_t mp_flag[MP_ITERS + 1];
static int mp_errors = 0;

static void* mp_writer(void* unused) {
    (void)unused;
    for (int64_t i = 1; i <= MP_ITERS; ++i) {
        mp_publish(&mp_data[i], &mp_flag[i], i);
    }
    return NULL;
}

static void* mp_reader(void* unused) {
    (void)unused;
    for (int64_t i = 1; i <= MP_ITERS; ++i) {
        while (mp_consume(&mp_flag[i]) != i) {}
        if (mp_data[i] != i) {
            mp_errors++;
        }
    }
    return NULL;
}

// --- 2. Contended 4-thread RMW & CAS stress ---
enum { RMW_THREADS = 4, RMW_ITERS = 5000 };
static _Alignas(64) int64_t s_add64 = 0;
static _Alignas(64) int64_t s_sub64 = 100000;
static _Alignas(64) int64_t s_xor64 = 0;
static _Alignas(64) int32_t s_max32 = -1000;
static _Alignas(64) uint16_t s_min16 = 0xffffu;
static _Alignas(64) int32_t s_cas32 = 0;
static _Alignas(64) int64_t s_cas64 = 0;
static _Alignas(64) uint8_t s_cas8 = 0;
static _Alignas(64) uint16_t s_cas16 = 0;

static void* rmw_worker(void* arg) {
    int tid = *(int*)arg;
    int64_t bit = 1LL << tid;
    for (int i = 0; i < RMW_ITERS; ++i) {
        rmw_add_i64(&s_add64, 3);
        rmw_sub_i64(&s_sub64, 2);
        rmw_xor_i64(&s_xor64, bit);
        rmw_max_s_i32(&s_max32, (tid + 1) * 1000 + i);
        rmw_min_u_i16(&s_min16, (uint16_t)(500 + tid * 10 + (RMW_ITERS - 1 - i)));
        cas_inc_strong_i32(&s_cas32, 1);
        cas_inc_weak_i64(&s_cas64, 5);
        cas_inc_i8(&s_cas8);
        cas_inc_i16(&s_cas16);
    }
    // Extra XOR so total flips per thread is odd (5001)
    rmw_xor_i64(&s_xor64, bit);
    return NULL;
}

// --- 3. Store Buffering (SB) seq_cst & fence litmus ---
enum { SB_ROUNDS = 10000 };
static _Alignas(64) atomic_int sb_phase = 0;
static _Alignas(64) int64_t sb_x = 0;
static _Alignas(64) int64_t sb_y = 0;
static _Alignas(64) int64_t sb_r0 = 0;
static _Alignas(64) int64_t sb_r1 = 0;
static int sb_use_fence = 0;
static int sb_forbidden = 0;

static void* sb_worker0(void* unused) {
    (void)unused;
    for (int r = 1; r <= SB_ROUNDS; ++r) {
        while (atomic_load_explicit(&sb_phase, memory_order_acquire) != r * 2 - 1) {}
        sb_r0 = sb_use_fence ? sb_thread0_fence(&sb_x, &sb_y) : sb_thread0_seqcst(&sb_x, &sb_y);
        atomic_fetch_add_explicit(&sb_phase, 1, memory_order_release);
    }
    return NULL;
}

int main(void) {
    // Single-threaded xchg/and/or check first
    int32_t single_slot = 7;
    // xchg(42) -> 7, and(0x0f) -> 42 (now 10), or(0x20) -> 10 (now 42); sum = 7 + 42 + 10 = 59
    int32_t single_ret = rmw_xchg_and_or_i32(&single_slot, 42, 0x0f, 0x20);
    if (single_ret != 59 || single_slot != 42) return 10;

    // 1. MP litmus
    for (int64_t i = 0; i <= MP_ITERS; ++i) { mp_data[i] = 0; mp_flag[i] = 0; }
    mp_errors = 0;
    pthread_t tw, tr;
    if (pthread_create(&tw, NULL, mp_writer, NULL) != 0) return 20;
    if (pthread_create(&tr, NULL, mp_reader, NULL) != 0) return 21;
    pthread_join(tw, NULL);
    pthread_join(tr, NULL);
    if (mp_errors != 0 || mp_data[MP_ITERS] != MP_ITERS) return 22;

    // 2. Contended RMW + CAS litmus
    pthread_t workers[RMW_THREADS];
    int tids[RMW_THREADS];
    for (int i = 0; i < RMW_THREADS; ++i) {
        tids[i] = i;
        if (pthread_create(&workers[i], NULL, rmw_worker, &tids[i]) != 0) return 30;
    }
    for (int i = 0; i < RMW_THREADS; ++i) pthread_join(workers[i], NULL);
    if (s_add64 != (int64_t)RMW_THREADS * RMW_ITERS * 3) return 31;
    if (s_sub64 != 100000 - (int64_t)RMW_THREADS * RMW_ITERS * 2) return 32;
    if (s_xor64 != 0x0fLL) return 33;
    if (s_max32 != 4 * 1000 + (RMW_ITERS - 1)) return 34;
    if (s_min16 != 500u) return 35;
    if (s_cas32 != RMW_THREADS * RMW_ITERS) return 36;
    if (s_cas64 != (int64_t)RMW_THREADS * RMW_ITERS * 5) return 37;
    if (s_cas8 != (uint8_t)(RMW_THREADS * RMW_ITERS)) return 38;
    if (s_cas16 != (uint16_t)(RMW_THREADS * RMW_ITERS)) return 39;

    // 3. SB seq_cst + fence litmus
    for (int mode = 0; mode < 2; ++mode) {
        sb_use_fence = mode;
        sb_forbidden = 0;
        atomic_store(&sb_phase, 0);
        pthread_t t0;
        if (pthread_create(&t0, NULL, sb_worker0, NULL) != 0) return 40 + mode;
        for (int r = 1; r <= SB_ROUNDS; ++r) {
            sb_x = 0; sb_y = 0;
            atomic_thread_fence(memory_order_seq_cst);
            atomic_store_explicit(&sb_phase, r * 2 - 1, memory_order_release);
            sb_r1 = sb_use_fence ? sb_thread1_fence(&sb_x, &sb_y) : sb_thread1_seqcst(&sb_x, &sb_y);
            while (atomic_load_explicit(&sb_phase, memory_order_acquire) != r * 2) {}
            if (sb_r0 == 0 && sb_r1 == 0) {
                sb_forbidden++;
            }
        }
        pthread_join(t0, NULL);
        if (sb_forbidden != 0) return 50 + mode;
    }
    return 0;
}
