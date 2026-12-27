// Test-only C ABI fixture. This is not a search engine or Rust/Tantivy acceptance.
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t condition = PTHREAD_COND_INITIALIZER;
static int counters[8];
static uint64_t next_id;
static uint64_t live_bits;
static int gate_operation, gate_entered, gate_released;

void zayit_fixture_arm_gate(int operation) {
    pthread_mutex_lock(&lock);
    gate_operation = operation;
    gate_entered = 0;
    gate_released = 0;
    pthread_mutex_unlock(&lock);
}
int zayit_fixture_gate_entered(void) {
    pthread_mutex_lock(&lock);
    int value = gate_entered;
    pthread_mutex_unlock(&lock);
    return value;
}
void zayit_fixture_release_gate(void) {
    pthread_mutex_lock(&lock);
    gate_released = 1;
    pthread_cond_broadcast(&condition);
    pthread_mutex_unlock(&lock);
}
int zayit_fixture_counter(int index) {
    pthread_mutex_lock(&lock);
    int value = counters[index];
    pthread_mutex_unlock(&lock);
    return value;
}
// Caller holds lock; condition wait releases it so the test can cancel the task.
static void enter_gate(int operation) {
    if (gate_operation != operation) return;
    gate_entered = 1;
    struct timespec deadline;
    clock_gettime(CLOCK_REALTIME, &deadline);
    deadline.tv_sec += 5;
    while (!gate_released) {
        if (pthread_cond_timedwait(&condition, &lock, &deadline) != 0) {
            counters[7]++;
            break;
        }
    }
    gate_operation = 0;
}
static char *response(const char *json) {
    counters[5]++;
    return strdup(json);
}
char *mzayit_engine_create(const char *json) {
    pthread_mutex_lock(&lock);
    counters[0]++;
    enter_gate(1);
    char *result;
    if (strstr(json, "absent-index")) {
        result = response("{\"ok\":false,\"error\":{\"message\":\"invalid Zayit data folder: missing=[\\\"zayit-search-index\\\"], errors=[]\"}}");
    } else if (strstr(json, "old-index")) {
        result = response("{\"ok\":false,\"error\":{\"message\":\"invalid Zayit data folder: missing=[], errors=[\\\"Zayit index schema 2 is incompatible with required schema 3; install an updated search package\\\"]\"}}");
    } else if (strstr(json, "wrong-source")) {
        result = response("{\"ok\":false,\"error\":{\"message\":\"invalid Zayit data folder: missing=[], errors=[\\\"Search index does not match this library database; select a matching database or index\\\"]\"}}");
    } else if (strstr(json, "broken-index")) {
        result = response("{\"ok\":false,\"error\":{\"message\":\"open prebuilt Zayit search index\"}}");
    } else if (strstr(json, "deliberately-missing") != NULL) {
        result = response("{\"ok\":false,\"error\":{\"message\":\"fixture: missing index\"}}");
    } else {
        uint64_t identifier = ++next_id;
        if (identifier >= 64) abort();
        live_bits |= (UINT64_C(1) << identifier);
        counters[3]++;
        char encoded[64];
        snprintf(encoded, sizeof encoded, "{\"engine_id\":%llu}",
                 (unsigned long long)identifier);
        result = response(encoded);
    }
    pthread_mutex_unlock(&lock);
    return result;
}
char *mzayit_engine_search(uint64_t identifier, const char *json) {
    pthread_mutex_lock(&lock);
    counters[1]++;
    enter_gate(2);
    char *result;
    if (identifier >= 64 || !(live_bits & (UINT64_C(1) << identifier))) {
        result = response("{\"ok\":false,\"error\":{\"message\":\"fixture: invalid handle\"}}");
    } else if (strstr(json, "empty-query")) {
        result = response("{\"ok\":false,\"error\":{\"message\":\"empty search query\"}}");
    } else if (strstr(json, "changed-source")) {
        result = response("{\"ok\":false,\"error\":{\"message\":\"Library database changed after validation\"}}");
    } else if (strstr(json, "no-match")) {
        result = response("{\"hits\":[],\"total_hits\":0,\"is_last_page\":true}");
    } else {
        result = response(
            "{\"hits\":[{\"book_id\":1,\"stable_book_key\":\"fixture-book\","
            "\"book_title\":\"Fixture\",\"line_id\":101,\"line_index\":0,"
            "\"reference\":\"1:1\",\"snippet_html\":\"<b>fixture</b>\","
            "\"matched_terms\":[\"fixture\"],\"score\":1.0,\"is_base_book\":true}],"
            "\"total_hits\":1,\"is_last_page\":true}");
    }
    pthread_mutex_unlock(&lock);
    return result;
}
void mzayit_engine_destroy(uint64_t identifier) {
    pthread_mutex_lock(&lock);
    counters[2]++;
    if (identifier >= 64 || !(live_bits & (UINT64_C(1) << identifier))) {
        counters[4]++;
    } else {
        live_bits &= ~(UINT64_C(1) << identifier);
        counters[3]--;
    }
    pthread_mutex_unlock(&lock);
}
void mzayit_string_free(char *value) {
    if (value == NULL) return;
    pthread_mutex_lock(&lock);
    counters[6]++;
    pthread_mutex_unlock(&lock);
    free(value);
}
