# Study11: hydrate linked text from actual visibility

Status: source preparation, no native/UI acceptance. Base is the exact final app source
7e9909992589ce51a06dc3937a110fb9235f3a84. This isolated later branch does not modify
the frozen app consumer or any source-bound provider receipt.

The approved master requires selected and visible body hydration. Previously a single
visible source row scheduled every selected link body through one TaskGroup. Lazy
source-row creation did not make the linked bodies individually lazy.

The one downstream product file is
Source/LibraryBackend/StudyLayout/LibraryStudyLinkedTexts.swift.
The original Request, Snapshot UUID, currentSnapshot/isCurrent, text fragments,
reference buttons, annotation context and column layout remain authoritative.
No upstream reader file, provider, shared cache, typography or pane geometry changes.

The original placeholder receives the public native onScrollVisibilityChange callback.
Its per-link SwiftUI task asks the original LibraryStudyRepository for text only while
that exact request publication is visible. The existing repository remains the sole
owner of the physical three-load budget and independent coalesced-consumer cancellation.
There is no new provider queue or per-segment ViewModel.

Visibility changes do not replace the request Snapshot or clear loaded/error values.
A new request publication retires the previous UUID; old visibility callbacks, task
completion and disappearance cannot authorize a replacement publication. Per-link visibility changes retain loaded/error bodies while this surface remains
mounted. Whole source-row disappearance retires its publication and clears its local
state; reentry waits for a fresh visibility callback and reuses the original bounded
repository cache where available. Errors are not cached by the repository. Request changes, provider/
edition/mode identity, failed retry and original repository generation validation
remain source-bound.

API witnesses:
- Apple documentation: https://developer.apple.com/documentation/swiftui/view/onscrollvisibilitychange(threshold:_:)
- Actual Mac1 Xcode27.2 iPhoneSimulator SwiftUI.swiftinterface declares the public
  callback at iOS18/macOS15 and later; target is the original iOS27 source.
- Apple documents the callback's visibility threshold and initial notification for
  an already visible appearing view. The explicit per-publication ID requests a fresh
  observation; an initial pre-publication placeholder cannot authorize body fetch.

Planned focused proof uses exact production methods and the complete original
repository with its supported injected provider callbacks. It covers no-visible,
selected/visible sets, visible-to-hidden cancellation, scroll reentry, loaded/error
retention, same-Request new UUID, source/provider/edition/mode replacement, stale
visibility/disappearance/late success/failure, shared-target independent consumers,
and the existing physical concurrency budget. These controls explicitly inject
visibility observations; they are not actual rendered visibility acceptance.
The changed complete file will also be qualified against the real iOS27.2 SDK.
Unchanged 568 snapshot assertions and unrelated accepted suites are not replayed.
Full native app/Study22, physical viewport, scroll geometry and performance remain open.

Focused fixture accounting: six matched new baseline/candidate scenarios across the
three provider identities, plus 36 new candidate visibility/cancellation/lifecycle
scenarios. Visibility is an explicit callback input. Original coalesced-consumer
counts are observed with test-only reflection to avoid assuming task scheduling
order; no production repository instrumentation or prior 568-case replay occurs.
The placeholder ID contains both the publication UUID and original link ID.
