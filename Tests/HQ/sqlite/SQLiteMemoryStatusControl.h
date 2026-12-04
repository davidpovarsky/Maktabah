#ifndef OTZARIA_SQLITE_MEMORY_STATUS_CONTROL_H
#define OTZARIA_SQLITE_MEMORY_STATUS_CONTROL_H

// Test-only fixed-signature call boundary for SQLite's documented C variadic API.
// Call before any SQLite initialization; return its unmodified result code.
int otzaria_sqlite_acceptance_enable_memory_status(void);

#endif
