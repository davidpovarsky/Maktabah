# STUDY-10 wave3: source-bound commentary menu actions

## Release scope

NEXT_WAVE_PROTECTED_BRANCH. This work stays outside the first release candidate frozen at 5cbd1584c100b6bfdb0133347cf5cf1e5bc177a8. Root owns any later integration and source admission.

Branch: otz/integration-study-actions-wave3-82e3b3e5.
Base: 5cbd1584c100b6bfdb0133347cf5cf1e5bc177a8.

## Result

The original Move Earlier/Later callbacks now retain the commentary ID and source request. The existing private moveGroup function checks current source, finds that ID in the current selected group list, then applies the existing boundary check and swap. An old index can no longer move a different commentary after a same-source reorder. The original Default/Clear actions now reject callbacks belonging to an earlier or noncurrent source before their unchanged preference assignments.

Actual native Swift/Foundation callback component execution on Mac2 produced baseline 5 PASS / 7 FAIL, with 25 failed assertions out of 48; the candidate passed all 12 cases and all 48 assertions. Both use the same case bodies, original group/selection/getter inputs and Apple Swift 6.4 (swiftlang-6.4.0.34.1), Xcode 27.0, macOS arm64. Compile and program exit statuses are preserved separately.

This is not a rendered Menu or application test. Four original action closures, the complete original private moveGroup function and original selection/getter code are copied verbatim into the fixture. Reader preference state/write counting and current-source readiness are explicit boundaries. The original current-source predicate itself is not replaced in the product. No simulator, provider, session persistence, multiwindow, full Reader UI or app acceptance is claimed.

## Product delta

Sole product file: Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift, 9 added / 6 removed lines.
Before SHA256: 8862e3f57c36bf645a4c65348837f25117005ec47da908b80ab40a423df3f589.
After SHA256: 47b1a0d665b34363092c1f1c5bc6b73807462b77a70def45072ed6008674c500.

Inverting the five exact owned edits reconstructs the complete original file byte-for-byte. LibraryStudyLayoutController remains 4d1d0b45f3e1edc8bc4887eb46ccd8940f74759a869eca62b316cb8d9bb61108. UI labels, disabled states, Menu composition, current preference reads, swap and reset writes remain original. No public API, shared SDK, provider, project, lockfile, persistence schema or renderer changes.

The preserved current-behavior controls cover both directions, boundaries, fresh actions after navigation, default versus intentional empty selection and unrelated live preferences. Regressions cover an intervening reorder, source request/readiness changes, a removed commentary and repeated actions against the same semantic ID. Core independently reviewed the exact candidate and current-source/available-selection helpers and returned SOURCE_REVIEW_CLEAR; it did not rerun tests or grant additional UI acceptance.

## Existing Toggle component evidence reused precisely

The first-candidate Toggle correction from 553319ca861c80ffcfe51bdfa971e33fe76f43b7 is untouched. Its original exporter was run against this new full host source solely to compare compiled inputs. The generated SwiftUI.Binding fixture is byte-identical to the actual prior 12/12 native run: SHA256 1f04ca12ea3a1343fc22ae7f3c55a3227a4bf1666a1b7ff45506d19dfadd74fd. The original controller input and exporter hashes also match. No native Toggle case was replayed. This reuses only that bounded component receipt, not the whole host or application. See TOGGLE-REUSE.json.

## Reproduction and evidence

Run the committed exporter with the actual host and controller inputs:

```sh
python3 Tests/HQ/study-layout/export_study_host_action_tests.py --source Source/LibraryBackend/StudyLayout/LibraryStudyReaderHost.swift --controller Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift --output <owned-directory>/StudyHostMenuActionsControls.swift
```

baseline/COMPILE.json and candidate/COMPILE.json contain the exact xcrun swiftc commands. They use -parse-as-library, -swift-version 6, -strict-concurrency=complete, an owned module cache and executable path. RESULT.json records the actual compiler identity, executable hash, execution command, exit status and all named cases/assertions. The native binaries remain in the pinned owned Mac workspace; source fixtures and raw byte-exact logs are included here.

Case body SHA256: e10ec252df4954062172633235a905e1bfeefb0ad3d37794b86288ce2049a5b4.
Baseline stdout SHA256: 18a82bde87418e759c8d8f936fc81899f7827a93385b71921072bac5250a6c0c.
Candidate stdout SHA256: 5547587e273365cac497fdf5e99cee401abf3002d5ff3e8ed3b2449b616b85dc.

Baseline compiled in 2.722 seconds and executed in 0.158 seconds; candidate compiled in 0.640 seconds and executed in 0.283 seconds. These are measurements of this small compiled test only, not Study or application performance. Both original mac-storage admissions used a 512 MiB incremental reservation, observed peer reservations and the 4 GiB OS margin. Both leases closed, and the short Swift slot was explicitly returned to Core. No other app build or simulator was started.

## Intake

Retain this branch for the next release wave. Root must review its product leaf and bind the later integrated source before any full-app acceptance. The first candidate is unchanged by this publication. A normal revert restores the prior behavior; there is no migration. The original STUDY-10 cold-restart, per-tab/window and UI acceptance remain required.
