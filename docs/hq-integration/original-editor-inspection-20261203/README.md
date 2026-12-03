# Original-editor saved-note inspection: 3 December 2026

## Product correction

Product commit: 87598e64d320e3cbb5faa026e36d50f033c390f3.
Base: 1642d47a25b9ea34d6743b71fad3f046654dcbc4.
Focused regression fixture and runner: 831926ba12f23927783f3ea4c57d891b339c2f57.

The original note entry starts inspections from its SwiftUI task, foreground
transition, and child dismissal. Starting the next inspection retires the prior
local session. Previously the prior session's eventual retirement error could
set the newer ready or loading entry to unavailable, leaving the error visible
even after a later success. Disappearance had the same stale-publication path.

The consumer now assigns an inspection generation, rechecks it after each
suspension, and publishes the snapshot and linked state together. Disappearance
invalidates the generation before retiring the local session. Genuine current
errors and explicit cancellation keep their original behavior. No storage,
identity, rich-body, consent, CAS, ACK, provider or transport contract changed.

Only the downstream product file
Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalEditorProductionUI.swift
changed (14 added lines, 2 removed lines). There are no upstream changes.

## Executed regression

Mac: scaleway-mac, hostname 109bcd84-6a7a-475f-9c53-0cf427912d04.
Sentinel job: job_3e231a56b393, completed 2026-12-03T20:40:11.583083Z.
Apple Swift 6.4, swiftlang-6.4.0.34.1, arm64-apple-macosx27.0.0.
Both exact-method compilations exited 0.

| Check | Baseline | Corrected |
| --- | --- | --- |
| Retired old read cannot overwrite a ready successor | FAIL | PASS |
| Retired linked-state read cannot overwrite a ready successor | FAIL | PASS |
| Hidden inspection cannot publish a stale error | FAIL | PASS |
| A genuine current read failure remains visible | PASS | PASS |
| Current linked inspection resumes once | PASS | PASS |
| Old error cannot replace the successor's loading state | FAIL | PASS |
| Cancellation of the current read remains silent | PASS | PASS |

Baseline execution: exit 1, 3 PASS / 4 FAIL.
Corrected execution: exit 0, 7 PASS / 0 FAIL.
The same fixture bytes were used for both; all seven scenario bodies are identical.

The driver extracts the original inspectSavedNote method and original
disappearance closure. Only private method visibility is removed for the
fixture. SQLite/SDK/SwiftUI are explicit boundary doubles, with controlled
continuations and session retirement. The product method's state transitions
execute as original Swift; this is not an application or UI acceptance result.
Current actual SwiftUI mounting, Anytype native account/Space, transport,
physical device, and cross-app acceptance remain outside this check.

## Identity and retained evidence

- Baseline full product file SHA-256:
  89eccc0bc450d8ea3e704a268bced866c1611161ee3e0d33a661cbac2c966d85
- Corrected full product file SHA-256:
  2039b81e84db1c19f5d7af1febb9fe30644e9b814067d43388961b3bb5875781
- Shared fixture SHA-256:
  5de783b236e5f661f424cfca9df600498232d6ac7bf8b0f3144bc5903134e556
- Baseline raw RESULT SHA-256:
  5761a29d1571b58e49a6fcdc9a64e66892a92029c4e3dbf9bf4b9914192f2b42
- Corrected raw RESULT SHA-256:
  409ce0995e0805598fa10efed041d48dd96ce0b5efaa4e1de3ac1b04a637296e
- Complete original packet: 173,319 bytes, SHA-256
  a27f7d18f0bfdb05f8622819de88ff2a7d8be929eb217f98ec00c5b36b1e84b0

Original Mac packet:
 /Users/m1/builds/otz-final04-inspection-race-20261203/original-editor-inspection-race-evidence.tar.gz

Verified Google readback:
 /mnt/development/projects/evidence/otz-final04-anytype-inspection-20261203/otz-final04-inspection-race-evidence-a27f7d18.tar.gz

All 19 original members in the embedded raw manifest were verified independently
after cross-host transfer. Raw results, compilation logs and execution output are
in raw/. The full packet also retains the exact input files, generated Swift and
compiled executables. No retained 5,000-note database or acceptance fixture was
opened, copied, changed, or rerun for this repair.

An encrypted Development Archive upload was attempted as job_353f46b38791;
Google Drive returned HTTP 403 RATE_LIMIT_EXCEEDED during destination creation.
No local evidence was removed. The independent Mac and Google copies and the
Git record above remain intact. Archive completion must be recorded from an
actual successful readback receipt, never inferred from this failed attempt.
