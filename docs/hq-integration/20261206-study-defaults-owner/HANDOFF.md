# Study defaults remain bound to the book that opened the menu

The two original Save Defaults actions captured their work/category targets while reading the live reader preferences when invoked. A retained action could replace an earlier book or category preset with another reader's layout, size, and (for book presets) commentary identifiers.

## Product change

Only `Source/LibraryBackend/StudyLayout/LibraryStudyLayoutControls.swift` changes in production: seven guard lines at the beginning of the existing two actions. The work action requires the current backend and work key to match its captured work. The category action additionally requires the original category to remain current. All original save/status statements remain unchanged. There is no await between the identity check and persistence.

The identity follows the original store's work/category key semantics. A different section of the same work remains valid. A book preset remains valid when only its category changed. Same-work actions read the latest preferences at invocation. Global defaults, restoration, sizing controls, persistence models and store methods are unchanged. `PRODUCT-INVERSE.json` reconstructs the complete original file byte-for-byte.

- Base: `6e57f099156152d4387a77b18dc11e83387b4a53`.
- Branch: `otz/integration-study-defaults-owner-82e3b3e5`.
- Before SHA256: `19f5f1d641b265d81e314515295726f466590a7725849676e18e1e4e8074ef1e`.
- After SHA256: `31e5179bc45ddfd4fd329885485b89629f16c92a52366a2fea617dc51eb5e354`.

## Executed proof

The same 15 cases and 89 assertions ran on Mac2 with Apple Swift 6.4 and macOS 27.0. Baseline: 7 PASS / 8 FAIL. Candidate: 15 PASS / 0 FAIL. Both compilations exited 0. Eight rejected cases preserve complete UserDefaults data byte-for-byte after source/category replacement or disappearance. Seven valid cases preserve current saving, updated preference values, and same-work section navigation.

The exporter copies both production callbacks verbatim and the original canonical identity prefix. It compiles the complete original preferences/store source, with one declared boundary: the shared initializer calls the existing `init(defaults:storageKey:)` with an isolated unique UserDefaults suite. The exact inverse of this single initializer replacement is verified; no store method is replaced. Reader state and localized status presentation are explicit boundaries. Each case runs in its own process and removes only its newly allocated suite. A fresh store instance in the same process verifies the stored values.

This proves callback ownership and Foundation persistence behavior. Rendered SwiftUI menus, app integration, cross-process/cold-restart acceptance and completion of STUDY-10 remain unclaimed. The historical 29 preferences/session cases and full Reader suites were not replayed. Core independently reviewed the exact source delta; see `PEER-REVIEW.json`.

## Commands and evidence

From the isolated source checkout, set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` and run:

```bash
/opt/homebrew/opt/python@3.12/libexec/bin/python3 -B Tests/HQ/study-layout/study_defaults_owner_controls.py --source-ref 6e57f099156152d4387a77b18dc11e83387b4a53 --output /Users/m1/builds/otz-integration-study-defaults-owner-82e3b3e5/raw/baseline01
/opt/homebrew/opt/python@3.12/libexec/bin/python3 -B Tests/HQ/study-layout/study_defaults_owner_controls.py --output /Users/m1/builds/otz-integration-study-defaults-owner-82e3b3e5/raw/candidate01
```

The original mac-storage plan, workspace lock and 512 MiB reservations admitted both short executions; both leases finished. `REGRESSION-EVIDENCE.tar.gz` retains commands, original-source inventories, generated test sources, compiler output, case output, toolchain and supervisor/admission records. Executables and module cache remain protected in the Mac workspace. One Mac1 spawn was rejected by EAGAIN before execution; no Mac1 test ran.

The first-release consumer, SDK producers, project/lock files and integration branch were untouched. This is a separate next-wave handoff. The sole release owner controls integration and full app acceptance.
