#include "SQLiteMemoryStatusControl.h"
#include <sqlite3.h>

int otzaria_sqlite_acceptance_enable_memory_status(void) {
    return sqlite3_config(SQLITE_CONFIG_MEMSTATUS, 1);
}
