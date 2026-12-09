# Original FTS text binding — verified next-wave repair

The two original normalized-text bindings in ArchiveDatabaseTools.swift used a
negative byte length and ignored SQLite's binding result. Real native FTS5
reference queries proved that the original engine accepts complete text with
embedded NUL, while the old helper indexed only its prefix. English and Hebrew
tokens after NUL disappeared for both unified and legacy indexes, including
inputs decompressed by the original Zstd implementation. The original input
rows remained byte-complete.

The repair supplies the exact UTF-8 byte count to sqlite3_bind_text64, retains
the existing transient copy lifetime, and throws through the existing
sqliteError and transaction path if the binding fails. Only those two binding
hunks change. Statement ownership, normalization, row IDs, table schema,
existing terminal-read guards, and index version remain unchanged.

## Actual native evidence

| Case group | Before | After |
|---|---:|---:|
| Plain English/Hebrew text after embedded, leading, repeated NUL | 0/4 | 4/4 |
| Original Zstd compressed text after NUL | 0/2 | 2/2 |
| Ordinary English/Hebrew text | 1/1 | 1/1 |
| Native binding-size failure, unified and legacy rollback | 0/2 | 2/2 |
| Total | 1/9 | 9/9 |

The same original source closure, nine cases, runner, Apple Swift6.4.2,
Xcode27.2 and genuine Zstd archive were used for both executions. The full
original ArchiveDatabaseTools and SQLite implementation were compiled, with
the exact original pure text-cleaning members and FTS version constant. No
replacement database helper or fake tokenizer was used.

For the failure cases a real SQLite ROW trace observes the actual 7,175-byte
source row, then applies the native 1,024-byte SQLITE_LIMIT_LENGTH. Before the
fix, the call returned success, published an index row with failed text binding
and recorded current metadata. After the fix, the original bind reports
string or blob too big, the existing unified transaction preserves the old
index rows, and neither path writes current metadata. The legacy case verifies
empty failed construction, not restoration of a pre-existing legacy table.

raw-native-evidence.zip preserves original failed and passing receipts, raw
logs, all copied source bodies, all disposable SQLite fixtures, original
runner, and Sentinel terminal records. RAW-INVENTORY.json and RESULT.json
bind every byte; archive members were read back and compared. Native binaries
remain in protected owned build directories whose paths and hashes are
recorded. No result was rewritten as a pass.

## Integration boundary

Base: 2b48854fe570943cd3135c0de5e9778d45a5a001, the separate prior original
FTS terminal-read fix. This branch is next-wave only. The first TestFlight
candidate, SDK producers, source metadata, Pods and native app are untouched.
The existing nine read-recovery cases were not replayed; their source and
default runner selection remain unchanged.

This fix applies when an index is built or rebuilt. It does not automatically
repair an index already created with truncated text and does not change the
original version/migration policy. Actual library-wide rebuild, full app,
physical-device, Zayit FFI, sanitizer and soak acceptance remain separate.

Reproduction uses the existing component runner with --suite text-binding
and the original Zstd library declared in RESULT.json. A fresh owned output
directory is required. Do not repeat the already accepted pair without a
concrete source/dependency change.
