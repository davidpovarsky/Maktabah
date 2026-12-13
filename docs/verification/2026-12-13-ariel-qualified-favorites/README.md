# Qualified favorites survive bounded history

Actual component result on 2026-12-13: **baseline 2/6 cases, 17/27 assertions;
candidate 6/6 cases, 27/27 assertions**. Each variant was compiled and executed
once. Both Apple Swift 6.4 compilations used Swift 6 strict concurrency, exited
zero and produced empty stdout/stderr. No previous Registry, Atomic identity or
legacy eight-case acceptance was rerun.

## Product behavior

The authoritative favorites dictionary already retained locators after they
fell outside the 500-entry reading history. The original History consumer and
publication derived favorites only from retained history, hiding those entries.
Its toggle also read that incomplete view before a separate write, so an evicted
favorite could remain favorited; concurrent toggles could lose state changes.

QualifiedLocatorStore now publishes favorite locators from the existing
dictionary under the same storage read and observation fence. Favorites already
in history keep their order; additional favorites use deterministic dictionary
key order. The consumer resolves them with the unchanged original resolver.
It does not invent titles, timestamps or history rows just to display a favorite.

The new toggle checks membership and applies the change inside one existing
storage mutation/file lock. Favorite insertion preserves the 500-entry history
bound and existing retained order. HistoryQualifiedPublication validates the
favorite cards against the same captured locator projection and observation.
There is no persistent schema, UI layout, observation-publication mechanism or
shared-folder lifetime change.

Four product paths change. One existing legacy fixture port receives only the
new unused method signature needed to compile its original consumer. Its eight
case modes and complete DRIVER text remain byte-identical; that historical
result is not transferred to this modified port and those tests were not rerun.

## Executed proof and limits

The new fixture uses complete original Store/Models/FileLease/model/string
sources, verbatim original History methods, the complete original publication
class and original resolveBook method. The MainActor receiver, catalog/context
and identity inputs are explicit fixture boundaries. Actual private JSON,
flock and atomic file writes execute. The fixture refuses before touching the
shared singleton if its default persisted store exists, then activates an
already prepared private file without migration.

The six cases prove favorites survive history eviction, original toggle removes
an evicted favorite, insertion stays at 500 with correct order, active-backend
partition and original observation invalidation remain valid, original cold
catalog fallback remains unchanged, and all 32 concurrent original toggle
completions preserve even parity. There are 33 original receiver toggle calls
per variant. The one-second publication deadline and all 27 assertions were
unchanged during execution; wait timing/revision diagnostics are retained.

The original resolver deliberately supports a cold catalog fallback. This
change does not detect deleted sources, and a fixture identity miss is not a
source-deletion acceptance claim. App initialization, SQLite/CloudKit, real
catalog content, Native UI and physical-device behavior were not exercised.

## Execution and custody

Ariel was the actual operator for Avner's bounded component. Entry was
05:25:30.886932 UTC; terminal completion 05:25:43.712 UTC on Mac2. The existing
compiler was `/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc`;
the original macOS27 SDK SQLite header is pinned in ADMISSION.json. The operator
joined current named forecasts, a finite entry deadline, 512 MiB aggregate RSS,
128 MiB NEW and 120 seconds whole. No compiler/toolchain was installed.

Observed peak aggregate RSS was 375,291,904 bytes and peak private NEW allocation
36,012,032 bytes. The monitor sampled the controller, transitive descendants and
authenticated phase groups every 100 ms; this is a sampled peak, not a continuous
hardware maximum. The controller used PID/start identity through reparenting.

Avner independently sampled closure at 05:27:08.903327 and 05:27:08.977659 UTC:
controller70457, 29 tracked PID/start identities and 27 process groups were
absent. All 13 source inputs matched both admission and terminal hashes. All
future 512 MiB RAM/128 MiB NEW for this exact phase were returned; retained bytes
were not deleted or claimed as freed disk. No foreign allocation was released.

RESULT SHA256: `a0f35c31195a5881257dddf4b218af050dada93b34e0eec0351325b57c526eda`.
Independent closure SHA256: `8276e013ec6e7bacc81f5a19e8515f60e3c45157b6f6308a89e47d743d4b4819`.
Twelve raw/log/controller files totaling 60,991 bytes were read back from Mac2
and verified byte-exact locally. LOG_JOIN.json preserves every size/hash.
No binaries, module caches, copied foreign process arguments or shared data are
part of the publication packet.

The original preparation script and assembled original members are preserved
as evidence. That script expects the recorded isolated snapshot layout; it is
not an automatically authorized CI/host runner. Runtime admission still belongs
to the original coordinated owner and requires a fresh resource/ownership join.

App BUILD, NATIVE, PHYSICAL and TestFlight remain **NOT_RUN** for this candidate.
The broader R05–R08 task stays open. Eitan/Codex retain release/native ownership.
