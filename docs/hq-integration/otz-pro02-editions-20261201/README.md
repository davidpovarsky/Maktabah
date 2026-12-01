# OTZ-PRO-02 — selected editions in the original Reader

## Delivery state

This change carries an exact Sefaria result edition through the original iPad/iPhone opening, Reader, persistence, group and Study paths. It retains the existing canonical locators, typed Reader destinations, original version service, renderer and session stores.

**Portable original-component verification passes: 54/54 checks on Google Cloud, Swift 6.4.3 for x86_64 Linux. Apple SDK compilation and installed native production acceptance remain pending the root/OTZ-PRO-03 route.** This worker issued no Mac job, push, archive, signing operation or release.

Base: **2b12e74c0886ec939f812652ec38699ed3a73004**, the committed exact-search-focus repair. Branch: **codex/otz-pro02-editions-20261201**. Source is confined to the 17 files in [FINAL-SOURCE-MANIFEST.json](FINAL-SOURCE-MANIFEST.json), with 223 insertions and 29 deletions. The resulting commit identity is supplied in the handoff, outside its own contents.

## Original defect and implementation

The original result preview already used the versioned Sefaria service. Opening the result discarded versionTitle and resultLanguage: the Search caller passed only book/content identifiers and search context. The Reader always called the default section service. Reopening an equal content identifier could suppress the load altogether.

The valid original-source negative control compiled cleanly and ran 53 assertions before product edits: **14 passed and 39 failed**. It observed DEFAULT at the held service boundary for an exact-edition hit, no additional request for a different edition at the same section identifier, missing metadata in existing session copies, and contamination of the original default raw page cache by another Reader. These are actual executions of the staged original methods with explicit provider/catalog/UI boundaries.

### Request intent and per-Reader ownership

The existing **LibraryTextVersionSelection(title:language:)** remains the stored tuple. The new internal **LibraryTextVersionIntent** distinguishes:

| Intent | Meaning |
| --- | --- |
| preserve | Keep the owning tab's choice. Ordinary same-work TOC/page navigation and existing opening callers use this default. |
| providerDefault | Explicitly clear the tuple and use the original default section service. |
| exact(selection) | Request the existing title/language pair through the original versioned service. |

The rich global and in-reader result routes follow the existing preview contract: exact selection requires the Sefaria backend and nonempty title/language. Values are retained unchanged. Other/unversioned results explicitly request the provider default.

ReaderViewModel owns the optional selection. Each actual selection change retires its original ReaderContentLoadCoordinator, cancels backendLoadTask and clears the retained publication. Thus A→B→A retires the first A invocation; tuple equality after suspension is not the lifetime fence. Changing the qualified work resets the choice.

The original asynchronous loader captures the tuple before fetching and calls the existing BackendCoordinator section(at:) or section(at:version:) method. Its original request, backend-generation, destination, book and token guards remain around preparation, body/error publication and cleanup. Claim observation also observes the owning selection. Provider implementations were not changed.

### Same content, exact focus and raw content

An existing tab applies the command before its reuse decision. A changed edition reloads even with an equal content ID; that case reloads the existing typed destination to preserve its precise segment focus. A changed selection without a supplied ID also reloads the current destination.

Session/group capture now prefers currentDestination.focusLocator over the canonical current locator. Existing restore still uses the original destination resolver. Scroll position, selected range and sidebar fields retain their original separate storage paths; no new locator or coordinate mapping was added.

The original raw BookPageCache has book/content keys without an edition dimension. The bounded repair retains loaded BookContent, its tuple and the **actual original request token** on the owning Reader. Explicit editions read that retained content and do not write the default shared raw cache. The default path keeps the original cache behavior. Neither raw nor processed cache implementation was changed.

The original MaktabahBackendAdapter.setReaderTextMode producer uses the same narrow helper. It captures the published tuple before suspension, issues its existing new token, and retains the resulting raw content on the owner. Source/Translation/Both still use the original renderer and section without an edition refetch. This second producer was necessary because it independently wrote the shared raw cache.

### Existing persistence and Study paths

The optional selection is forwarded through the existing owners:

- ReaderState: initialization, optional decode and equality.
- iOSReaderTabSession: optional field and existing initializer.
- Original iOS capture/restore and same-tab reuse.
- PreparedBackendTransition.StagedTabSession, its equality, staging copy and publication loop.
- Study group capture, hydration and ReaderDocumentTab.reidentified().
- Legacy single-state migration.
- Existing macOS state metadata capture only. The original synchronous restore method remains byte-identical to the base.

Old JSON without the field decodes to the provider default. Session/workspace schema versions, writer paths and synchronization mechanisms are unchanged. Typed selected-edition restoration on macOS and its separate original search-result delegate remain open. IbarotTextVC.restore applies selection/highlight/scroll immediately after its synchronous model restore; this change does not introduce an uncoordinated asynchronous branch into that sequence.

Study now qualifies a backend source against the completed original Reader publication before combining its section with rendered UTF-16 ranges. A pending B selection cannot label an old A body. The existing task identity includes the selected tuple, current/published original token identities, readiness and failure state.

The tuple is encoded as an ordered optional **[title, language]** array. Candidate diagnostics showed keyed JSON object order alternating between unchanged reads and incorrectly changing the task identity; those failed receipts are retained.

The existing Study graph key adds an optional SOURCE edition partition. The graph provider still receives its original section; commentary TARGET text retains its independent version/cache behavior. The performance presentation index is unchanged.

A separate Study owner is implementing transient Actions retirement in LibraryStudyAnnotatedText.swift; that file is not in this commit. Its internal Reader witnesses are selectedTextVersion, loadedBackendTextVersion, loadedBackendContentToken and hasCurrentBackendContent. Readiness requires a completed load, an active original token qualified for the actual book/section, the matching selected tuple and retained raw content equal to the displayed text/content ID. Actions must capture one published original token at activation and retain that immutable witness. No durable public source/editor contract was added here.

## Source ownership

| Area | Changed product paths and narrow purpose |
| --- | --- |
| Request carrier | Source/LibraryBackend/LibraryBackendProtocols.swift; Source/Features/Reader/Models/OpenBookOptions.swift: intent helper and existing opening options. |
| Original Search | Source/ZayitSearch/UnifiedSearchSessionController.swift: result tuple into the existing opening call. |
| Original Reader | Source/Features/Reader/ViewModel/ReaderViewModel.swift; Extensions/Reader+Content.swift; Extensions/Reader+iOS.swift: owner, original loader and in-reader result route. |
| Text-mode producer | Source/LibraryBackend/MaktabahBackendAdapter.swift: only existing setReaderTextMode publication. |
| Existing state | Source/Features/Reader/Models/ReaderState.swift; Extensions/Reader+macOS.swift: optional metadata and existing macOS capture compatibility only. |
| iOS sessions | Source/UI/iOS/Managers/iOSNavigationManager.swift; iOSReaderSessionManager.swift; Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift: reuse, capture, restore and migration. |
| Backend staging | Source/LibraryBackend/BackendCoordinator.swift: only StagedTabSession metadata/initializer/equality. |
| Groups | Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift; StudyWorkspaceModels.swift: capture, hydration and duplication copies. |
| Study source | Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift; LibraryStudyRepository.swift: source/range qualification and source graph partition. |

Original upstream-facing hooks are necessary at the opening options, Reader owner/loader, in-reader selection, raw publication, reuse and existing state copies. They remain localized. No UI replacement, alternate engine, editor/store/sync implementation, PBX, Vendor, SDK, gate, workflow, shared board or public source-identity change is included.

## Verification receipts

Toolchain: /mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc, one compiler job, Swift 6, complete strict concurrency, warnings as errors.

| Immutable attempt | Compile | Execution | Interpretation |
| --- | --- | --- | --- |
| Baseline 1 | Exit 1 | Not run | Two harness setup mistakes: original SearchResultItem argument order and cleanup called flushPersistence instead of actual flush. No product diagnostic; packet/logs retained. |
| Baseline 2 | Exit 0, empty stderr | Exit 1; **14 pass / 39 fail** | Valid original-source negative control before edits. |
| Candidate 1 | Exit 0, empty stderr | Exit 1; **50 pass / 3 fail** | Same-ID/group focus and Study key findings. |
| Candidate 2 | Exit 0, empty stderr | Exit 1; **51 pass / 2 fail** | Focus forwards pass; diagnostics identify nondeterministic keyed JSON. |
| Candidate 3 | Exit 0, empty stderr | Exit 0; **54 pass / 0 fail** | Ordered tuple key and focused component cases pass; new key-stability assertion included. Historical packet retains the subsequently removed macOS async branch. |
| Candidate 4 | Exit 0, empty stderr | Exit 0; **54 pass / 0 fail** | Final scope: macOS metadata only; original synchronous restore control passes; all iOS/Study/product hashes except that Mac file are unchanged from candidate 3. |

The valid baseline was not repeated. Candidate 2 corrected the group test driver to execute the exact existing deferred group-load branch instead of its previous shorthand loadInitialContent call and added diagnostics. Candidate 3 adds one unchanged-key stability assertion. Candidate 4 removes the uncoordinated macOS asynchronous restore branch after root inspected the real native caller. It replaces one overbroad Mac dispatch assertion with a control that original synchronous restore starts no backend task/service request. The original restore method is byte-identical to the base; all other 16 product hashes match candidate 3. [candidate4-mac-scope-proof.json](candidate4-mac-scope-proof.json) records that comparison. The manifests retain these differences; the final 54 checks are not described as a byte-identical fixture rerun of the baseline 53.

The final checks cover:

- Rich result → original opening options → existing/new tab → original loader → captured exact tuple.
- Same-section A/B/default reload, preserve no-op and no-ID reload.
- Precise segment focus and original query/highlight fields.
- Same-work navigation, in-reader exact/default search and different-work reset.
- A→B→A during initial navigation before a section token exists.
- Held old A body and ordinary error completion while the second A request remains pending; stale publication/state/task cleanup must be rejected.
- Multiple actual Reader owners at one source using the original raw cache/getter/diacritics path.
- Original Source/Translation/Both producer, no section refetch, raw isolation and late A-mode completion after B.
- Old/new JSON and all changed manual session, staged, group, duplication and legacy forwards.
- Actual Study controller ranges, pending-edition refusal, identical-body publication/key identity, unavailable exact edition and source/target separation.

### Proof boundary

The harness stages exact original methods and full original Foundation models, renderer, raw cache, request coordinator, typed resolver and registry methods. Each INPUTS.json records full-source hashes and the extraction.

Provider/catalog/UI callbacks are explicit held boundaries. Registry persistence uses a process-specific test UserDefaults suite; legacy migration uses a temporary file. Apple UI imports/lifecycle are not claimed as executed. The iOS-only Foundation branches are enabled with the documented EDITION_IOS_BOUNDARY condition. Baseline adapters represent absent selection fields by retaining the original unversioned behavior; they do not manufacture an alternate selected-content engine.

This proves the focused portable behavior and negative control. It does **not** prove actual HTTP responses, edition disk-cache availability, production corpora, UIKit/AppKit presentation, TextKit selection, accessibility, device performance or release acceptance. Accepted 79/79 source controls and historical 19/37 suites were not rerun or relabeled as results for this commit.

## Hashes and retained artifacts

The complete attempt index is [EVIDENCE.json](EVIDENCE.json).

| Artifact | SHA-256 |
| --- | --- |
| [FINAL-SOURCE-MANIFEST.json](FINAL-SOURCE-MANIFEST.json) | 977ebd0f1e9daf95ad8dfc128c445793a1eef1cdec72bb8446bd89289f209424 |
| Valid baseline inputs | 28edc8b70de4a54f34b5cabaf6407a7574250583d8bc4dab934b17c1d9ddb9d9 |
| Final candidate inputs | 567092f2dae4bc8247ae62217a4e83dce2eeb064410dbe245022d9691763e9b6 |
| Final candidate RESULT.json | ecbde11ea9720d3989bddab8de254e43a763d2c27f23832956a15bbcc26fc011 |
| Final runner | ec448dd021c8597b2558044f125633839ada876f9283ad02387813ff3d4964d1 |
| Final executable | 5bcc2083402baf0794f27010378c3e1c7691423af02b758168f5fe52be402c81 |
| EVIDENCE.json | d682b9b4757b15fb2d81f1f13553ea8a9136ed515d50f1c0282b7e579db75b60 |

Immutable baseline-inputs-attempt* and candidate-inputs-attempt* directories retain exact inputs and runners. Matching *-linux-attempt* directories retain toolchain, commands, compile/run logs and results. Private binary/module-cache directories remain under the launch JSON's /tmp/otz-pro02-editions-* paths and are not committed.

Product/authored whitespace checks pass. The complete staged evidence check reports 18 existing EOF blank lines in exact original excerpts and one compiler-diagnostic line ending in whitespace. Those 19 findings are confined to archived inputs/raw logs; evidence bytes were not normalized, and no hooks or whitespace settings were changed.

## Root / OTZ-PRO-03 handoff

1. Integrate after 2b12e74. The Study Actions lifetime change is a separate dependent commit using the same original publication witnesses.
2. Run root-owned focused Apple SDK validation on the actual affected Reader/iOS/Study files. Include the single macOS metadata capture line in its appropriate target. Typed macOS edition restoration requires a separate coordinated original IbarotTextVC restore/cancellation change; this commit leaves that restore method unchanged. No new macOS result delegate is included.
3. Reuse the genuine production Sefaria three-edition oracle for Psalms 35:17 and original page/response custody. Existing preview acceptance must extend to opening each edition in the **original Reader**, attesting rendered body, exact destination and segment.
4. Exercise same-section A/B/default; Source/Translation/Both; independent Readers; group/duplicate/relaunch/backend-switch restoration; and exact-edition offline failure in the installed native app. A title or a fixture-only pass is insufficient.
5. Include Study identical-body transitions and transient Actions retirement under original native UI, with RTL/iPhone/iPad/accessibility behavior.
6. Root publishes the exact integrated SHA and native receipts to Asana, Heartbeat and OTZ-PRO-03. This report does not close native or production acceptance.
