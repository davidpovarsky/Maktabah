# Read-only SQLite WAL regression

This standalone fixture compiles the three complete product SQLite files.
It uses real SQLite writes in a private newly created directory and reads through
OtzariaSQLiteConnection and OtzariaSQLiteStatement. There are no SQLite mocks.

On a Mac with the project Swift 6 toolchain, compile:

```sh
swiftc -swift-version 6 -parse-as-library \
  Source/Otzaria/Core/OtzariaSQLiteConnection.swift \
  Source/Otzaria/Core/OtzariaSQLiteStatement.swift \
  Source/Otzaria/Core/OtzariaSQLiteError.swift \
  Tests/HQ/sqlite-wal-readonly/WALReadOnlyHarness.swift \
  -o /path/to/private-output/wal-readonly
/path/to/private-output/wal-readonly /path/to/private-output/new-fixture
```

The fixture path must not exist. Use a separately admitted, bounded component
runner on shared development hosts. The recorded runner and actual receipts
are under docs/verification/2026-12-14-noam-sqlite-wal.

The 20 checks cover committed and later WAL rows, an updated row and new
schema, isolation from an uncommitted write, rollback, both read-only defenses,
query_only and foreign_keys, absence of a reader checkpoint, explicit close,
missing-file behavior, and a closed read-only snapshot with a Hebrew filename
containing URI punctuation. Snapshot bytes and absence of sidecars are checked.

Before the fix, seven WAL visibility checks are expected to fail. A passing
run requires all 20 checks and no fixture error. These are component checks;
application integration, Files-provider access, UI acceptance and release
checks remain separate.
