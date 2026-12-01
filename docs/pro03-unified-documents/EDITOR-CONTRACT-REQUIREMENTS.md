PRO-03 consumer contract findings from canonical Maktabah cfda7f576b19c4507597c1bd48f36747b3627e81:
The original Anytype entry requires unchanged saved quick-editor state (AnnotationOriginalEditorEntryDraft.requireUnchanged); Mount.save captures and terminally retires its native editor. Merely changing the menu cannot safely switch unsaved drafts.

Required original-editor API from PRO-01/02:
• Exact module/product/version/SHA and supported Apple platforms.
• Injected authenticated document/session owner; stable logical document/annotation ID independent of editor/storage, including a new unsaved annotation UUID.
• Nonterminal flush/checkpoint, or explicit terminal export+reopen protocol: immutable native/opaque bytes+hash, block/unknown-field inventory, pending-write result, account/workspace/root+revision scope.
• Import/restore preserving unknown blocks/attachments; explicit editable vs read-only capability. Preview text never substitutes for the authoritative body.
• Failure opening next editor leaves/restores the outgoing draft. Preference change is neither Save/Discard nor managed-storage consent.
• Commit through injected original host CAS; close/drain fences late callbacks. Original storage remains authoritative.
• Source-open/external-open callbacks and scene/window owner. Typed Torah source comes from existing TextLocator/backend/workKey/UTF-16 range/context/page/part + semantic source observations.
Current Anytype host uses AnytypeOriginalEditorModule.openExistingEditor/openLocalAnnotation, original session.makeViewController, and AnytypeOriginalEditorSnapshot format/version. iOS-only guards do not establish macOS support.

PRO-03 branch otzaria/pro03-unified-editors-20261201 at cfda7f57 now exists separately on Google. Existing R6 candidate119da is diverged, so not used as the feature base.
Please ACK the concrete shared contract/package pin in this task/shared handoff; PRO-03 will not fabricate a competing schema or editor.