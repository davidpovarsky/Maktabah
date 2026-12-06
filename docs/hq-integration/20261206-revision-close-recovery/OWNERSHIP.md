## Ownership and source admission

Task: UD-G5 / 1221057322526987. Owner: /root/core_search. Parent explicitly allocated only AnnotationOriginalEditorRevision.swift and AnnotationOriginalEditorReceive.swift plus focused fixtures/evidence.

Base: 7972b2499ced3dc80b8339a8dba8ab280a6776a2. The subsequent root G4 merge touches three disjoint product files. No frozen app or SDK producer is edited.

Fresh checks on 6 December 2026 at 18:13–18:18 UTC covered 41 prior relevant Mac1 roots and 39 Mac2 roots, plus four newly relevant roots per Mac. All scoped tracked files were clean. The active sibling owns Study/LinkedTexts; the builder owns the frozen full app. No other live owner claimed these two paths. The local branch is isolated and source-only; a native phase requires fresh original storage/peer/RAM admission.

The unchanged actual completion closure is AnnotationLocalEditorSession.linkedRevisionCompletion → AnnotationLocalEditorPersistence.completeLinkedRevision. It captures original persistence, checks prepared.original.storage identity and sealed source IDs/digests, then uses the original database serialization and connection lifetime. Ledger recordLinkedNativeReadback / recordLinkedReconciliationReadback preserve transaction boundaries and return idempotently only for the exact attempt and root/response digest. No body in that chain changes.
