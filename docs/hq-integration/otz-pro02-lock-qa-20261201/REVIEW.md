# OTZ-PRO-02 original storage-lock regression packet

## Handoff status

**PREPARED; DARWIN RUNTIME NOT_RUN.** This worker did not execute a Mac job,
production lock operation, migration, installer, corpus or UI scenario.
Root alone reviews, transfers and dispatches the private Mac experiment.

Repository base: c155e91ebc164a2fa1cc962bbef483f7d1a19999.
Worker branch: codex/otz-pro02-performance-qa-20261201.
Isolated GCP worktree:
 /mnt/development/projects/otz-pro02-20261201/performance-qa

All Git operations use ubuntu. No product source, original test, foreign worktree,
configuration, branch outside this worktree, user data or release was changed.
The only authored tracked paths are the new tests and this report directory.

## Source and fixture review

The complete original ITorahSharedContainer.swift is 48076 bytes, SHA256
27fae35b4c7416f1669219486ffb0de20221e04e8036f51b527e469239a37390.
Its unchanged lock enum is 2693 bytes, SHA256
1b67ecc46ad9097813cad0ec08b35d20b099cc829eb7efb7b9cbb04eafab02eb.
The four support inputs are unchanged from the existing
apple-library-typecheck-27fa/INPUTS.json; every compiled input is pinned in
the new INPUTS.json. The existing AppConfigShim is only the original
application-configuration boundary.

The original thread-safe sharedRootOverride is checked before App Group or
Application Support resolution. The harness sets it first and asserts that
resolveSharedRootURL and otzariaRootURL resolve to each new private fixture.
No new product hook or validator is added.

Frozen diagnosis 9cd6e1d5e853317c498364fd1751290e91d4933f describes 25 original
qualified sites (22 blocking, three nonblocking) in eight files. Their entire
source bytes were compared at c155e91 with the frozen original fingerprints
and are identical. SOURCE-CALLERS.json records that equality. The package
retains the original callgraph and exact qualified calls. Those caller files
other than storage are not compiled or executed by this experiment.

The runtime root is restricted to a new lock-qa-* directory under the existing
authorized Mac build root. Both Python and Swift reject unsafe fixture roots;
the Swift executable checks ordinary m1 ownership, private mode and a matching
per-run marker before setting the original override. The two failing lock paths
and every side-effect marker remain inside those fixtures.

## Experimental boundaries

The original withLock source ignores mkdir failure, runs its body when open
fails and does not check flock's result. The original tryWithLock throws on
filesystem/open failure and returns nil for a busy lock. Linux excludes both
Darwin flock branches.

This packet tests only two deterministic path failures on actual Darwin:
a regular file at .locks (expected open ENOTDIR) and a directory at the named
.lock path (expected open EISDIR). It captures the actual OS mkdir/open errors,
then calls the original withLock and tryWithLock. The private body marker and
return value reveal whether the protected body executed.

The concurrency portion uses exactly two long-lived probe children. A takes
migration-production with original withLock. B uses original tryWithLock first
for that same name, next for database-mutation-production while A remains in
its body, and finally for migration-production after A acknowledges release
and exits. Ready/release pipe messages and deadlines make the overlap explicit.

Expected original outcomes are documented in the test README. They are not
claimed as observed before root's Darwin run. Exit 10 from the runner means a
complete experiment with valid positive/refusal controls and observed original
invariant failures. It deliberately does not mean a product PASS. Exit 2 is a
failed precondition, compiler, harness, control or unexpected baseline; exit 77
is non-Darwin refusal.

This does not inject flock failure or invoke real production migration/installer
operations together. The independent-name result is lock topology evidence for
the reviewed names. It cannot certify a complete successor migration or any
other component. Reuse against a successor requires the byte-identical enum
and a matching, newly reviewed caller contract; whole-source acceptance does
not follow from an unchanged enum.

## Executed preparation checks

The first GCP full-source/harness compile used Swift 6.4.3, Swift 6 mode, complete
concurrency checking and warnings-as-errors. It exited 1 because the unchanged
whole27fa storage source produces a code-generation diagnostic at line 807:
publishedPayload is always false on that catch path, so a removal is unreachable.
The raw compiler stderr and exact command are retained in portable-shape-v1.
This was not a harness or runtime failure, and the source was not changed.

A single targeted repeat omitted warnings-as-errors and retained all warnings.
It exited 0 in 5.045 seconds with one warning diagnostic head and zero errors.
This validates portable syntax and the complete original source closure.
It is not Darwin compilation or locking acceptance.

The resulting Linux executable and the Python Darwin runner both exited 77 with
explicit non-Darwin refusal records. No original lock method or private fixture
was executed by those checks. Original84, v40,79/79 and prior Apple SDK checks
were not repeated.

The Mac runtime runner also retains warnings without warnings-as-errors so that
this exact original-source diagnostic experiment can execute. This is explicitly
different from the earlier strict SDK typecheck. Per-command diagnostic counts,
exact commands and full stderr/stdout are preserved; no warning is suppressed.
Root must inspect the actual Darwin diagnostic log. This is not an app build gate.

Python sources were parsed for syntax. The source packager verifies all five
compiled originals, the exact full lock enum and the eight caller fingerprints
before constructing a deterministic tar.gz. PACKET.json records the actual
archive, probe, runner and manifest byte counts and SHA256 values.

## Ownership and remaining work

| Path | Ownership | Purpose | Product changes |
| --- | --- | --- | --- |
| Tests/HQ/otz-pro02-lock-qa-20261201 | New downstream QA | Probe, root-only runner, source manifest and packager | None |
| docs/hq-integration/otz-pro02-lock-qa-20261201 | New downstream evidence | Review, raw portable compile/refusal logs and exact packet receipt | None |
| build/otz-pro02-lock-qa-20261201 | Worker-owned local build artifacts | Capsule, compiler outputs and module caches | None |

Root next reviews package/source hashes, executes one authorized Mac job in
private directories, preserves its complete RESULT and raw evidence, and decides
whether the original RED supports a separately allocated checked-lock repair.
No release, Native/UI, actual corpus, performance or physical-device acceptance
has been established by this packet.
