# Original Darwin lock regression capsule

This is an executable experiment for the original **complete** storage source at
c155e91ebc164a2fa1cc962bbef483f7d1a19999, SHA256
27fae35b4c7416f1669219486ffb0de20221e04e8036f51b527e469239a37390.
The original lock enum is 2693 bytes, SHA256
1b67ecc46ad9097813cad0ec08b35d20b099cc829eb7efb7b9cbb04eafab02eb.
No product file, lock implementation, validator, syscall or configuration service is replaced.

## Authority and execution boundary

The root OTZ-PRO-02 agent alone dispatches the Mac job. The QA worker prepares
the capsule on GCP. This capsule has not run on Darwin when handed off.
Run as the ordinary m1 user on the authorized arm64 Mac, with one new direct
lock-qa-* output directory below:

    /Users/m1/builds/Maktabah-otz-pro02-20261201

The runner refuses root, a different user/platform, an existing output directory,
a symlink output ancestor, a different output parent, or mismatched source bytes.
It creates mode-0700 private fixture roots and checks their ownership token again
inside the Swift executable. It retains every fixture and log.

## Actual original dependencies

INPUTS.json pins the complete ITorahSharedContainer.swift and the four unchanged
support files from the existing apple-library-typecheck-27fa/INPUTS.json:

- OtzariaDataProfile.swift
- OtzariaDataProfileRegistry.swift
- OtzariaArtifactStorage.swift
- the existing AppConfigShim.swift

The shim is the existing application-configuration boundary only.
The harness sets the existing original sharedRootOverride before resolving the
storage root, asserts the exact private root, and never invokes migration or an
installer. Foundation, Darwin, and SQLite3 are real SDK imports. The original
validators, original lock enum, and original source file are compiled intact.
No corpus, Library, App Group or user database path is passed to the executable.

## Experiments and expected original outcomes

These are expectations for the pinned original source, not prior runtime results.

| Experiment | Original control expectation | Target invariant |
| --- | --- | --- |
| Healthy original withLock / tryWithLock | Body runs once and returns its original value | Positive controls |
| .locks is a regular file | Real mkdir failure and open ENOTDIR; original tryWithLock throws without a body | Original withLock is expected to run its body: RED |
| The named .lock file is a directory | Real mkdir success and open EISDIR; original tryWithLock throws without a body | Original withLock is expected to run its body: RED |
| Healthy tryWithLock after both faults | Body runs once; original local lock was released | Recovery control |
| Child A holds migration-production; child B tries that same name | B returns nil without a body while A remains inside its body | Cross-process exclusion control |
| A remains inside migration-production; B tries database-mutation-production | B is expected to enter its body | Independent-name topology gap: RED |
| A receives RELEASE and exits; B tries migration-production | B acquires and runs once | Explicit release control |

The concurrency portion has exactly two long-lived owned child processes.
It uses bounded pipe messages and ready/release checkpoints. The single-process
fault suite finishes before those two start. A timeout terminates only an exact
owned Popen child; no process-name lookup or foreign signal is used.

The direct OS error probe does not replace or intercept the production call. It
records the same private failing path's actual OS error immediately before the
unchanged original API is invoked. Marker files establish whether the protected
body actually ran. The tests do not induce a flock syscall error; unchecked
flock failure remains a source-level finding.

The different-name experiment establishes the original primitive's namespace
behavior with the inspected production migration/database names. It does not run
a production migration and installer concurrently or prove any such integration
correct. SOURCE-CALLERS.json and the frozen callgraph bind the name interpretation
to the inspected eight original files. Any successor source needs a new caller
scope review; a byte-identical lock enum alone is not whole-source acceptance.

## Prepare on GCP

As ubuntu, from the isolated performance-qa worktree:

    python3 Tests/HQ/otz-pro02-lock-qa-20261201/package_capsule.py

The packager reads exact original production blobs from Git, verifies the five
compiled inputs and eight inspected caller files, and writes a deterministic
tar.gz and SHA256 receipt only under its owned build directory. It makes no
product modifications, cleanup or push.

## Run on the Mac after root review

After checking the archive and manifest hashes and extracting the capsule into
a new private input directory:

    python3 /absolute/capsule/otz-pro02-lock-qa-27fa/run_darwin.py \
      --output /Users/m1/builds/Maktabah-otz-pro02-20261201/lock-qa-original-27fa-attempt1

The runner resolves the real Xcode Swift compiler and macOS SDK, records their
paths and version, and compiles with Swift 6 and complete concurrency checks for
arm64-apple-macos26.0. Unlike the prior strict SDK typecheck, this diagnostic
runtime build retains warnings without treating them as errors. The first GCP
code-generation attempt found an existing whole27fa unreachable-code diagnostic
at line807 (publishedPayload is always false on that catch path), which
-warnings-as-errors promoted to an error. The original source remains unchanged.
No warnings are suppressed; per-command diagnostic counts and full raw logs are
retained. This flag difference is specific to the original-source experiment
and does not establish product build acceptance. The exact original compile command,
all compiler output, child PIDs, commands, JSONL receipts, errors, fixture hashes,
executable hash, RESULT.json and an evidence hash manifest are retained.

Exit codes are intentionally distinct:

- **10**: every experiment completed, all positive/refusal controls passed, and
  the expected original invariant failures were actually observed.
  RESULT.json status is OBSERVED_ORIGINAL_RED. This is not a product PASS.
- **2**: source/precondition/compile/harness/control failure or unexpected baseline
  behavior. Preserve and inspect the raw evidence.
- **77**: non-Darwin refusal. No Darwin test ran.

The runner does not have a mode that claims a fixed product passes. A successor
repair requires separately pinned source, calls and expected invariants.

## Evidence boundaries

A GCP Swift build may establish only harness syntax and the original source's
portable compilation shape. The Linux executable immediately exits 77 before
fixtures or locking operations. Linux excludes the original Darwin flock branch.

This capsule does not repeat the existing 79/79, original84, v40, Apple SDK or
production data suites. It is not a Native/UI, physical device, corpus, performance,
migration recovery, installer, release, user-document SQLite or final acceptance gate.
