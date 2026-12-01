# Hanlin note-selection producer V4: independent source review

Status: READ_ONLY_SOURCE_REVIEW_NO_ADDITIONAL_MATERIAL_DEFECT_FOUND

Candidate SHA-256: fa51b143521b95c9dd8ce31b5ef9c794fe65700d0d0d071e3497ab3618a954ac

Diff SHA-256: 2eb75745c5cff5e4b306e1cd900b1a0e9910c8e608a77f29fa73e3f7001e0c32

Reviewed at: 2026-12-01T21:25:02.238015+00:00

## Scope

Frozen Hanlin original note-selection producer V4 and the original preparation-history helper final join; static source inspection only.

## Checked invariants

- Exact active chat/session capture, original renderer-owned selected text, nil proposed text, original selection and pending-initial-content fences.
- One-use handoff consumed before callbacks; error, cancellation, premature selection checks and reentry permanently retire the capture.
- Monotonic chat-begin revision binds both phases. Original begin is the only nonnil ID writer; failed begin cannot restore a prior revision; finish and editor setters preserve the intended transition; overflow remains nil.
- Original private session editor identity and pre-handoff publication revision are retained. Post-handoff selection validation permits the original unsaved-editor setter.
- Preparation is captured once before callback-bearing owner/selection reads and used only during capture and original synchronous handoff, with no recapture after dismissal.
- Original window-source and workspace-owner publications are registered before source/window/Binding reads. Returned preparation validator captures originalWindowSource weakly and preserves existing weak self/manager/workspace lifetimes.
- Existing full preparation predicates remain. Sidebar overview blocking participates in original Observation tracking.
- After the last annotation callback the validator checks both retained latches and only stored identities, revisions and mapping events; no Binding getter, source.read, originalWindow.validate, or fresh mapping projection follows in that tail.
- Workspace owner A-B-A is fenced by its original passive publication, not final pointer equality. Internal window-source changes are fenced by its original publication; session source replacement is fenced by its original revision.
- Consumer must still call handOff immediately before retainNoteDraft at the original synchronous sink, preserving original Core context/mapping/request/backend/deadline and final visibility admissions.

## Retained corrections

- V1 (SUPERSEDED): Earlier static review missed pre-handoff finish(A)->begin(B)->finish(B)->handOff(A). Sole test owner established genuine RED. V2 original begin revision closes this sequence.
- V3 (BLOCKING_FINDING_REPORTED): Final annotation callback could mutate earlier root/settings/window/workspace/search history after its validation. Workspace owner A-B-A also lacked a retained owner publication. V4 adds original passive latches and callback-free final metadata join.

## Evidence boundary

The reviewer ran no tests, compilers or Mac jobs and made no product edits or publication. Separate source-control outcomes were reported by the sole test owner; their hashes and exact scope are retained in REVIEW.json. They are not native acceptance. Original consumer wiring and native/runtime acceptance remain required.
