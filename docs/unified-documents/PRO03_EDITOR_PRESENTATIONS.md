# Original editor presentation consumer — PRO-03

Status: owned source draft; Apple typecheck, application UI, screenshots and device qualification NOT_RUN. This branch must not be labeled accepted or released from source review alone.

## Actual composition

The existing saved-note chooser creates the same original NotebookEditorSession/NotebookEditorView or original AnnotationOriginalEditorProductionPresentation/controller exactly once. Full-screen routing retains its existing sheet and close lifecycle. The new sidebar and independent iPad window retain the actual model/controller in process; their contents are not a substitute editor or a serialized preview. There is no new document/body engine, SQLite file, sync queue or save on presentation.

A reader scene holds at most one retained editor. Hiding an inspector or closing an OS window does not call the original editor's retire method and does not cancel an admitted save. A Return to the open note affordance resumes that same presentation. Only the original Close/Discard action, after its own unresolved-write/dirty-draft checks, releases custody. The independent window token is a lookup key, never document/account authority.

The original live mapping/source/owner/scene/epoch/projection is captured once. Admission subscribes before a final exact-owner check, without suspension. Original storage and source lifetimes continue to fence operations. A mapping invalidation conceals content and never silently retargets it to a new account or scene. No imported data or window restoration token creates an annotation.

## Boundaries

- Retention is process-local. It is not a durable recovery journal. The pending PRO01 original durable handoff API and host ledger integration remain required for acknowledged recovery/termination handling.
- A retained invalidated owner cannot be reauthorized by choosing another profile. Its private session is preserved, not exported or erased. Original authority loss recovery remains an open product gate.
- The original strict scene mapping may invalidate when the reader's tab/profile/source changes. This branch does not weaken it to make a sidebar appear usable. Independent document-vs-navigation lifetime qualification remains necessary.
- One retained editor per reader scene is intentional; a second note does not overwrite the first draft.
- The new containers cover the two actual SDK editor factories. The original quick-note editor stays in its existing native sheet. No claim that all three editors have all presentation modes is made yet.
- There is no nonterminal cross-editor conversion or live shared-document migration. Unsupported content remains refused by the existing original factories.
- iPhone uses the existing full-screen path when an independent-window preference cannot be fulfilled; inspector compact adaptation is owned by SwiftUI. Original Hebrew/RTL, theme and dynamic content remain inherited, with explicit new English/Hebrew labels.
- Current Pinkha AnyNativeDocumentView is not the genuine historical PreparedEditorPage renderer. This consumer retains the already integrated actual AnytypeOriginalEditor factory and does not substitute the current renderer.

## Required acceptance

Use an actual built app and original reader fixture, not a standalone SDK mock: select preferred layout; open saved Notebook note; type unsaved Hebrew/ASCII source; resize/rotate/hide and resume; verify same source and annotation UUID; save and reopen. Repeat actual original Anytype controller attachment/selection state. Open independent iPad window, hide/close OS window, resume same retained session and verify dirty text; explicit discard must close and leave canonical bytes unchanged. Check busy/uncertain-save barriers, owner/profile/source invalidation and concealment, source-inspector coexistence, VoiceOver/keyboard/RTL/dark mode and iPhone compact adaptation. Screenshot review and fixed-source native receipts are required.

The iOS scene manifest explicitly allows multiple scenes. Check the generated Info.plist and existing Expo/scene callbacks in the final signed app; source plist validation alone is insufficient. Existing editor/resource/source-admission gates must bind the final merged source and graph before application acceptance.

Two actual-app UI selectors are authored in ProductionAnnotationEditorAcceptanceTests, both NOT_RUN: testOriginalNotebookSidebarHidesAndResumesTheSamePrivateDraft and testOriginalNotebookWindowClosesAndResumesTheSamePrivateDraft. They create a real saved note through the original reader, type a private draft in original Notebook, hide/resume/rotate the actual container, compare the original read-only canonical row/UUID/revision before and after, and explicitly discard. The nested book-annotations modal supplies only its own return-to-reader dismissal; no global UIKit dismissal is used.

A source review found that hiding during initial opening could cancel the original view-owned task and strand its started guard. Retained admission now starts an unstructured opening task owned by the original presentation model; view disappearance never cancels it. Explicit original close still retires/cancels opening. The existing full-screen task behavior is unchanged. Hide-before-open-completion, reopen, and close-during-open must be covered by the actual native lifecycle/UI qualification; source review is not that receipt.
