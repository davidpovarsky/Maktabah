// Linked separately to each original bridge to avoid cross-generation symbols.
#include "otzaria_search_engine.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void emit(char *result) {
    if (!result) abort();
    puts(result);
    otzaria_search_engine_free_string(result);
}

int main(int argc, char **argv) {
    if (argc != 3) return 2;
    const char *mode = argv[1], *path = argv[2];
    emit(otzaria_search_engine_build_info());
    emit(otzaria_search_engine_check_compatibility(path));
    if (strcmp(mode, "inspect") == 0) return 0;
    OtzariaSearchEngineHandle h = otzaria_search_engine_new(path);
    if (strcmp(mode, "reject") == 0) {
        if (!h) return 0;
        otzaria_search_engine_free(h);
        return 3;
    }
    if (!h) return 4;
    if (strcmp(mode, "build") == 0) {
        char *line = NULL;
        size_t cap = 0;
        while (getline(&line, &cap, stdin) >= 0) {
            if (*line == 'T') emit(otzaria_search_engine_add_text_book_json(h, line + 1));
            else if (*line == 'P') emit(otzaria_search_engine_add_pdf_book_json(h, line + 1));
            else return 5;
        }
        free(line);
        emit(otzaria_search_engine_commit(h));
    }
    emit(otzaria_search_engine_document_count(h));
    emit(otzaria_search_engine_indexed_file_paths(h));
    emit(otzaria_search_engine_search_json(h,
        "{\"query\":\"משה\",\"mode\":\"exact\",\"facets\":[\"/\"],"
        "\"limit\":20,\"offset\":0,\"order\":\"catalogue\"}"));
    otzaria_search_engine_free(h);
    return 0;
}
