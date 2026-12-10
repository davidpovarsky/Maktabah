# Original quick-editor unlock lifetime

## Implemented next-wave source

Source commit 57f898fc0ad4b136bf56717f741cebd5c6c0b136; parent f8cde805f40c2c065d925a005a6e69416379b840; branch otz/quick-editor-unlock-05536079.
Product file: Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift.
Whole candidate SHA-256 a4548773f094c1816078815c2b0903c40e46c52265b76896eef98590189d0289.

A completed operation still releases only its own input-lock token. Restoring its prior native editing and interaction flags additionally requires the same view, view ID, captured mount generation and captured window. A late callback cannot overwrite a replacement owner's flags. Original capture and disable already enforce those ownership conditions. Same-owner edit-generation changes still restore prior flags.

## Provenance and scope

| File | Ownership | Change |
| --- | --- | --- |
| Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift | Downstream original-editor host, creation c7d7af56b6c8fc4dd8a48814e6a8f082f9008d4c | One restoration condition |
| Tests/HQ/unified-editors/quick-editor-unlock/Controls.swift | Downstream test | Eleven functional lifetime/flag/token cases |
| Tests/HQ/unified-editors/quick-editor-unlock/run.py | Downstream diagnostic | Complete original control plus exact original access/error/snapshot declarations |
| docs/hq-integration/20261209-quick-editor-unlock | Evidence | Original raw inputs, outcomes and process/hash/extraction receipts |

Actual upstream HEAD4203de5fd77beb119e5826e039be1a61325f7be0 has no affected product path. Merge basea0ed0df908a6cb38bc459d4baaeb400f447b2fc4. PROVENANCE.json preserves actual Git readback. The original upstream iOSAnnotationEditorSheet caller remains read-only: it attaches its original view, advances source generation, marks disappearance and derives disabled state from this controller. ORIGINAL-HOST-REVIEW.txt preserves those observations. A separate coordinator would duplicate the existing owner; this repair belongs at its original restoration boundary.

## Actual paired controls

Job job_7e4675aee26c ended successfully on Mac1 at2026-12-09 16:18:50 UTC. The identical eleven cases run both complete controllers through explicit UIKit fixture ports.

| Variant | Actual Swift6 compilation | Cases | Assertions |
| --- | --- | --- | --- |
| Original f8cde | exit0 | 6 PASS / 5 FAIL | 53 |
| Candidate a4548773 | exit0 | 11 PASS / 0 FAIL | 53 |

The five original failures are same-view remount, moved window, detached view, focus-drain reentry and released captured window. All six unchanged-owner/token/identity controls remain passing. Each case checks full draft bytes and the old lock's release. The runner requires precisely those five baseline failures and all eleven candidate successes; compiler errors do not count as expected refusals.

The complete original controller and three original DTO declarations are extracted verbatim; byte ranges/hashes are in EXTRACTIONS.json. UIWindow/UITextView are explicit minimal test ports, not native UIKit execution. Compiler48556 ended16:18:49.559; compiler48591 ended16:18:50.313; driver48553 ended16:18:50.564. Existing private module-cache growth0B; fixture/evidence allocation700,416B. No first-release prepared root changed.

## Evidence and reproduction

RESULT.json SHA-256 6342ecc364bd911385d7111d2e96e258531cfbea569e78e9f42391c486022f4a.
TERMINAL.json SHA-256 c8466aed376793f15e25b3f43c3a349ef67a66de31a43cb38f623e0d42b36a28.

COMPONENT-EVIDENCE.tar.gz contains all71 actual raw files: inputs, generated compilable sources, commands, compiler lifecycle, executables, per-case outputs and logs. Every member was reopened and verified for size/mode/SHA-256.
Archive SHA-256 ecf85f4dda0aed00e7d28234516888d8461d1fdac523e7f74d565fe428475790; bytes137417.
EVIDENCE-MANIFEST.json lists every member.

For exact reproduction, verify/expand the archive privately and run source/run.py with --source source, --output a fresh destination, --swiftc the selected original compiler and --module-cache an existing private compatible cache. Committed tests exactly match executed bytes. The archived source/PREPARATION.md is the untouched pre-run record; current terminal receipts supersede its PREPARED_NOT_EXECUTED status.

## Acceptance still open

UD-G4 1221057624104943 and UD-G5 1221057322526987 receive source/component progress only. Mounted iPad/iPhone behavior, real UIKit/SwiftUI remount, native editor switching, process-durable draft restoration, storage CAS, account/workspace authority and three-app acceptance remain open. The new owner still initializes its own flags during real remount; native remount/reentry acceptance is required. Unsupported provider checkpoint capability remains disabled; shared authority remains fail-closed. No SDK/source pin, rich-body format, storage writer or first-release source changes.

ROOT independently accepted the exact source and bounded component at 16:35:18 UTC; ROOT-REVIEW.json SHA-256 2f19400ff586f777051511b73caf4079f05b75699bdc7dcafe97ecb4b14dd80b. All71 archived members, exact extractions/generated units and22 raw process outcomes were independently checked without a rerun. Native remount flag initialization remains explicitly unproven. Rollback is this isolated source commit; preserve evidence. Do not merge this next-wave source into the current first-release freeze for reporting.

## Current release-base recovery (2026-12-10)

The frozen release base fb8e280c7dc06e341b3e81e180441bb2bfef84c1 still contained the old unlock branch without captured mount/window checks. Existing GitHub PR searches (original branch, original commit and unlock terms) found no current PR for this repair.

The original fix57f898fc0ad4b136bf56717f741cebd5c6c0b136 was cherry-picked cleanly into an isolated branch based on that exact release head. The original test runner, controls, evidence4ab8f02c and independent review1c4e492 are preserved here. The global project board was not restored from an older snapshot.

No tests or builds were repeated. CURRENT-BASE-RECOVERY.json reconstructs the complete Swift compiler inputs using the original unchanged extraction function and verifies that both the current baseline and recovered candidate are byte-identical to the previously executed inputs. This preserves the original component acceptance scope; UIKit, full application and release gates remain with their original owners.
