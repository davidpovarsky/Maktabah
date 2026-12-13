# History legacy migration preservation

Status: source prepared and reviewed by Ariel; component execution **NOT_RUN**.

The single product file is `Source/Features/History/Database/HistoryDatabaseManager.swift`.
Its baseline blob `9a81ee066a5776861bc8e8adef6279c37d638516` was read from exact
native-owner source `f63536e4d3e58704626b5f9d6294ef3b27f45ada`, matching the
integration source. The prepared candidate blob is
`46ad77f29292f16ca540f75636ea7c86cbbc2e1a`.

## Product defect and correction

The original migration treats an existing value that cannot be decoded as an
absent source. It also calls a deliberately silent single-entry CRUD wrapper
inside migration, and its pending-list helper logs and swallows transaction
errors. The outer entry can therefore mark migration complete and delete all
three preference sources after decoding, row insertion or pending/COMMIT
failure. Separate transactions allow earlier phases to remain partially saved.

The candidate decodes all existing values before any SQL work, captures one
original SQLite handle, and runs entries, order, uploads and deletes in one
original SQLite transaction. The preference keys and migration flag change
only after that transaction, including COMMIT, succeeds. A missing key remains
a legitimate no-op; a present malformed value stops migration and remains
available for recovery. The entry point still logs failure and returns normally.

The existing entry SQL loop is extracted into a private connection-bound writer.
The public CRUD wrapper keeps its guards, transaction and thrown-error behavior;
its void/scheduled callers retain their existing silent policy. Migration uses
the same writer with a `SyncPendingStore` bound to the captured connection.
Original delete-wins behavior and uploads-then-deletes ordering remain unchanged.
The original transaction(commitGuard:) rejects nested SAVEPOINT admission. Before writing, migration verifies that the captured connection is current; the final guard holds State Mutex across the exact identity check and original COMMIT, in the same database-to-state lock order as disconnect. No schema, UI, folder publication or shared-store lifetime policy is changed.

## Prepared component checks

The fixture compiles each complete original product file as an exact prefix;
only a same-file test accessor for the existing SQLite handle is appended.
The complete original SQLiteDatabase, SyncPendingStore, ReadingEntry and Array
chunk helper are pinned in `acceptance/ORIGINAL_INPUTS.json`. There is no copied
migration, transaction or SQL implementation in the driver.

The producer has 16 cases and 108 assertions. A separate restart verifier has
one case and four assertions. Acceptance requires all 17 cases / 112 assertions
on the candidate, the baseline's actual failing cases, correct exit statuses,
exact input hashes, real producer exit before restart and final independent process closure.
These counts describe prepared assertions, not executed results.

Cases cover malformed JSON in each source, an existing non-Data value, a real
SQLite trigger rejecting row 51 after the first 50 rows, another rejecting
pending item 301 after the first chunk, and a real SQLite commit hook rejecting
pending-only COMMIT. Failure checks require original preference values, an
absent flag, SQLite autocommit restored, and exact rows/order/pending values
from an independent SQLite connection. The row case retries only after its
trigger is removed and requires recovery of the formerly rejected row.

Additional real cases cover rollback of a caller-owned outer transaction, retirement and replacement after all present preference payloads have been decoded, and replacement during the callback from an original SQLite INSERT. The last uses SQLite update_hook to open a different private database through the original setup method; it does not mutate the connection invoking the callback or call disconnect from the callback. Both old and replacement database contents are checked. SQLite does not define whether update_hook fires before or after the affected row is updated; the fixture makes no claim about that ordering. The callback obeys the original connection restriction: https://www.sqlite.org/c3ref/update_hook.html .

Positive controls verify all original row fields, Unicode/NUL record IDs,
existing delete priority and queue timestamp, history-position retention,
ordinary throwing/silent CRUD behavior, `trackPending=false`, disconnected
storage, absent legacy keys and an already completed migration.

## Explicit fixture boundaries

The module's UserDefaults storage port forwards every operation to an actual
Foundation UserDefaults suite named with a fresh owned UUID. It never falls
back to Foundation's standard preferences and has no dictionary persistence
substitute. Independent assertions read Foundation's suite and persistent domain
directly. Only the fixture explicitly synchronizes its suite before the producer
exits. That is not a claim that the product provides synchronous preference
durability or atomic commit across SQLite and UserDefaults.

The controller must await the producer's actual exit and process drain, then
invoke the same variant binary with its returned `--verify-restart` plan. This
starts a new process with new original SQLite handles; it verifies saved data,
idempotency, flag persistence and source-key absence. Only then is that private
UUID suite removed. Other cases clean up only their own freshly created suite.
The planned suite files are tiny, but their allocated bytes must be included
alongside the private component workspace in any future resource accounting.

AppConfig and the shared-folder environment only route the fixture to its own
private SQLite directory. Actual App Group/file-lease publication, UI, cloud
transport and compressed corpus data are not exercised. The zstd port fails if
called. The original production source and unrelated callers stay unmodified.

There has been no component compile/run, app build, native UI acceptance,
physical-device acceptance or TestFlight deployment for this candidate. The
existing SQLite 5500-case evidence is not rerun or transferred to this change.
Eitan/Codex retain the original native runner and release ownership.

## Prepared bounded controller (no runtime grant)

The two scripts reserve 15 terminal seconds inside the original 120-second whole budget. The private owner cap remains 512MiB aggregate sampled RSS and 128MiB NEW. That disk cap includes root, directory, file and symlink blocks (device/inode deduplicated), private Foundation suite files, a 1MiB allowance for preference temporary files and a separate 1MiB RESULT payload reserve. Each RESULT write checks the encoded payload allocation, one filesystem unit for directory growth, current private allocation and free disk before writing.

A timed-out ps probe is killed and reaped by its own Popen identity. Nonzero or malformed process observations fail closed; they never become an empty descendant list. Terminal observation errors remain explicit. Runtime capacity subtracts only the component's actually observed RAM/disk from its own remaining forecast; OS and other owners' forecasts do not change. Producer and restart share one five-second deadline per variant, including the actual producer-exit boundary.

The prepared payload has admission_authorized=false, an expired entry timestamp, no resource forecasts and no foreign process grants. Root Ariel remains the sole prospective operator; the scripts have only passed local Python syntax compilation. Product46ad, Driver4c158 and all17cases/112assertions remain unchanged and NOT_RUN.

## Source publication and revised custody gates

Before publication, the original product file was read again from PR138
reference `a059e7e9`. Its full contents and Git blob remain exactly the
`9a81ee06` baseline. `CURRENT_BASELINE_READBACK.json` records that independent
read. Publishing this narrow source correction does not grant a Mac slot or
turn the prepared cases into executed results.

Two controller defects found during independent TOC review also existed in the
unused History controller. Ariel authorized applying only those custody fixes.
The controller now refuses any member of a recorded phase group whose current
ownership cannot be authenticated, at phase entry, each sample and phase exit.
It neither adopts nor signals a process based on an old group number alone.
The independent verifier requires a complete terminal record, absence of the
original controller, and two observations showing every known PID/birth and
group absent. An early or incomplete invocation returns a refusal without
writing the immutable `INDEPENDENT_CLOSURE.json` path.

Original controller `75af0330` and verifier `33a756c7` are retained under
`acceptance/prepared_before_custody_fix` as preparation history. Neither version
was run. The revised hashes and unchanged budgets are in
`acceptance/CONTROLLER_CUSTODY_REVISION.json`. No product, driver, SQL oracle,
restart requirement, source-input bytes or assertion count changed.

| Verification boundary | Current status |
|---|---|
| Product source review | Completed within the stated one-file scope |
| Component compile and17-case/112-assertion execution | NOT_RUN |
| App BUILD | NOT_RUN |
| NATIVE UI | NOT_RUN |
| PHYSICAL device | NOT_RUN |
| TestFlight | NOT_RUN |

There is no runtime admission, lease or future RAM/NEW allocation for this
History candidate. Actual acceptance still requires a fresh owner/resource
join and original SQLite/Foundation execution, followed by independent closure.
