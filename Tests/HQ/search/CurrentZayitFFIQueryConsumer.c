#define _POSIX_C_SOURCE 200809L
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern char *mzayit_engine_create(const char *);
extern char *mzayit_engine_search(uint64_t, const char *);
extern void mzayit_engine_destroy(uint64_t);
extern void mzayit_string_free(char *);

static uint64_t open_original(const char *paths) {
    char *result = mzayit_engine_create(paths);
    if (!result) return 0;
    const char *key = strstr(result, "\"engine_id\":");
    uint64_t handle = key ? strtoull(key + strlen("\"engine_id\":"), NULL, 10) : 0;
    puts(result);
    fflush(stdout);
    mzayit_string_free(result);
    return handle;
}
int main(int argc, char **argv) {
    if (argc != 2) return 2;
    uint64_t handle = open_original(argv[1]);
    if (!handle) return 3;
    int alive = 1;
    char *line = NULL;
    size_t capacity = 0;
    while (getline(&line, &capacity, stdin) >= 0) {
        if (strcmp(line, "@close\n") == 0) {
            if (alive) mzayit_engine_destroy(handle);
            alive = 0;
            puts("{\"control\":\"closed\"}");
        } else if (strcmp(line, "@reopen\n") == 0) {
            if (alive) mzayit_engine_destroy(handle);
            handle = open_original(argv[1]);
            if (!handle) { free(line); return 4; }
            alive = 1;
            continue;
        } else {
            char *result = mzayit_engine_search(handle, line);
            if (!result) { free(line); return 5; }
            puts(result);
            mzayit_string_free(result);
        }
        fflush(stdout);
    }
    free(line);
    if (alive) mzayit_engine_destroy(handle);
    return 0;
}
