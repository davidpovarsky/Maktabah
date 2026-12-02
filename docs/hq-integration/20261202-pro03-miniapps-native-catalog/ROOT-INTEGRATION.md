# Root MiniApps source intake and iOS membership

This is source integration only. It is not an App compiler, native UI, provider,
engine cancellation, SDK activation or release acceptance.

## Immutable source

- Original accepted source: b8681b461805fca8bc0efe41edbce7dd3c663384.
- Integration base: 8783ab4f06063c5af03ad485af77f80a41fb1e13.
- Source intake: 4a95b9831139ea127e80b4e7d1e15432b69d0abc.
- The four product files and five original handoff documents are exact original
  source blobs. The original source commit remains preserved.
- The separate Library/Reader branch remains at 8783. Frozen hosted Debug 016
  and the earlier 2dc local executor are not changed by this intake.

## Ownership and minimal protected hook

The current original upstream default tip was read from GitHub on 2026-12-02:
4203de5fd77beb119e5826e039be1a61325f7be0. The actual merge base is
a0ed0df908a6cb38bc459d4baaeb400f447b2fc4. This is not an upstream sync.

| File | Classification and origin | Exact edit | Alternative and verification |
|---|---|---|---|
| OtzariaHanlinChatSession.swift | DOWNSTREAM_OWNED; introduced by e75f88b9b03e3ec3835f618e2f43539f6f0b3f67 | Exact reviewed b868 owner integration | Reuses the original AssistantServices and consumer owner; peer source review retained |
| OtzariaHanlinChatView.swift | DOWNSTREAM_OWNED; introduced by e75f88b9b03e3ec3835f618e2f43539f6f0b3f67 | Exact reviewed b868 entry and presentation | Reuses existing native menu/sheet; peer source review retained |
| OtzariaMiniAppsCatalogSession.swift | DOWNSTREAM_OWNED; new in b868 | Exact reviewed original-catalog lifetime wrapper | No copied runtime, catalog or store; SDK lifecycle gates remain open |
| OtzariaMiniAppsCatalogView.swift | DOWNSTREAM_OWNED; new in b868 | Exact reviewed original HanlinMiniAppsLibrary host | No mock UI; native acceptance remains open |
| Maktabah.xcodeproj/project.pbxproj | SHARED_INTEGRATION_SEAM; upstream tracked, original history c7b9a869db49eb38e69cd93737ec9617a76faef0 | Eight additive lines, registering two new Swift files in existing group and Maktabah-iOS Sources | Explicit PBX source membership is required; downstream Swift files cannot register themselves. Inverse removal is byte-identical to base |

The two new files are absent from upstream 4203. The existing chat adapter files
are also absent there. Existing protected-file divergence is not reclassified
as accepted. Existing PBX objects are preserved except for the two added group
children and two added Sources memberships. Their prior entries, bytes and order
are preserved; target settings, resources and package references are unchanged.

The new build references belong only to iOS target F30576DD2FA46222005732C6,
Sources phase F30576E22FA46222005732C6. File references join existing
Native Routing Host group CF0B63D48A40C4B9D6519A0C. Sources membership becomes
672 from 670. No macOS, test, extension, entitlement or signing changes occur.

## Open functional gates

The current 38d four-root SDK route does not admit this feature. The original
full Hanlin application graph and required public products must be supplied by
the original materializer owner, including coherent TorahInspectorKit 96c94
pinning, before a new admission and actual Apple compilation.

Original-provider engine launch begins before returned AnyView publication;
the SDK's opaque Open task, package management and transfer view require
producer-owned lifetime/retirement guarantees. Rejecting a stale consumer return
does not prove engine cancellation or rollback. Native narrow/wide navigation,
Close action visibility, RTL, two-window isolation, launch failures, transfer,
persistence, restart and actual engines remain unexecuted acceptance cases in
NATIVE-ACCEPTANCE.md.

No tests or evidence from the hosted 016 run are attributed to this source.
Compiler/API tests, App builds and native tests for this tranche remain NOT_RUN.
Source whitespace, exact-postimage and PBX membership checks are limited to
their stated source scope.

## Recovery

Revert the root PBX registration commit and then the source-intake commit to
return this isolated branch to 8783. Do not reset shared branches or other
agents' worktrees. Original b868, parent 8f52 and the independent Library/Reader
branch are preserved.
