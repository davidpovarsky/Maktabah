#define _POSIX_C_SOURCE 200809L
#include <stdint.h>
#include <stdatomic.h>
#include <time.h>
#include <pthread.h>
static _Atomic int phase = 0;
static _Atomic unsigned creates = 0, destroys = 0;
static _Atomic uint64_t began = 0, ended = 0, native_thread = 0;
uint64_t zayit_observer_current_thread(void) { return (uint64_t)(uintptr_t)pthread_self(); }
uint64_t zayit_observer_native_thread(void) { return atomic_load(&native_thread); }
uint64_t zayit_observer_now(void) {
    struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint64_t)t.tv_sec * 1000000000ULL + (uint64_t)t.tv_nsec;
}
int zayit_observer_phase(void) { return atomic_load(&phase); }
unsigned zayit_observer_creates(void) { return atomic_load(&creates); }
unsigned zayit_observer_destroys(void) { return atomic_load(&destroys); }
uint64_t zayit_observer_begin(void) { return atomic_load(&began); }
uint64_t zayit_observer_end(void) { return atomic_load(&ended); }
void zayit_observer_reset(void) {
    atomic_store(&phase, 0); atomic_store(&creates, 0); atomic_store(&destroys, 0);
    atomic_store(&began, 0); atomic_store(&ended, 0); atomic_store(&native_thread, 0);
}
extern char *__real_mzayit_engine_create(const char *);
extern void __real_mzayit_engine_destroy(uint64_t);
// Observation-only linker wrappers: no sleep, substituted engine, query,
// digest, cancellation or success/error value.
char *__wrap_mzayit_engine_create(const char *input) {
    atomic_fetch_add(&creates, 1);
    atomic_store(&native_thread, zayit_observer_current_thread());
    atomic_store(&began, zayit_observer_now()); atomic_store(&phase, 1);
    char *value = __real_mzayit_engine_create(input);
    atomic_store(&ended, zayit_observer_now()); atomic_store(&phase, 2);
    return value;
}
void __wrap_mzayit_engine_destroy(uint64_t value) {
    __real_mzayit_engine_destroy(value); atomic_fetch_add(&destroys, 1);
}
