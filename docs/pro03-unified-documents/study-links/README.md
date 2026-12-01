# Original Hanlin study links in Otzaria

## Source and ownership

This downstream receiver starts from Maktabah `7576f667a27a16525bd2bc793df121beeed76d0b`. It consumes the original `TorahLibraryKit` package from Hanlin `3df10bfe03daf701a6467cde2c3aa7727e89249a`, package tree `f97749dbcd45f774651a4741f9b75561e9ecae02`. It does not copy or modify that codec, a provider, the Action Core, or the original reader. The integration owner controls the Hanlin Git pin, package product references, PBX membership and source-admission regeneration; none is changed by this branch.

Before editing the necessary Mac dispatch hook, upstream `bismillah-100/Maktabah` main was observed at `4203de5fd77beb119e5826e039be1a61325f7be0`; the merge base with this candidate is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`. The upstream commit is available locally. `AppDelegate.swift` is upstream-owned and already has a 15-line downstream difference before this receiver. The new changes there are limited to the existing URL entry points and one startup notification. No upstream merge was performed. The StudyLinks files and native routing composition are downstream-owned.

## Request and source boundaries

The original `TorahStudyDeepLink.parse` decodes the full envelope. The app retains its original URL and typed value, including generation, version, edition, title, OCR/highlight and request metadata. A Debug-only transport alias maps `maktabah-debug` to the original codec's production scheme. Release accepts `maktabah`; each build leaves the other app's scheme and all existing action/v2, MiniApps, annotation and history routes alone.

Before calling the codec, this app rejects oversized URLs, duplicate or unknown query keys, missing query values, credentials, ports, paths and fragments. These are admission checks, not an alternative field codec. In particular, an unknown future identity field is never silently discarded. Nil and empty version/edition values remain distinct.

The receiving native app issues a fresh request ID and captures its existing backend snapshot and exact original scene, session, lease and binding. The sender's request ID is display/correlation metadata and cannot authorize navigation. The existing provider resolves source data; the existing public-v2 path and canonical Core authorize the only reader mutation. Source changes after asynchronous resolution are refused. A new original reader tab is requested so a different current document is not repurposed.

| Producer identity | Receiving behavior |
|---|---|
| `otzaria` / `canonical` / canonical `book:<positive id>` / `line` | Resolve one original source row with the existing unique `resolveBook(stableKey:expectedBookId:)` boundary. Require its ID and original catalog key, then validate the unchanged line through the actual provider and Core. No default book, title lookup or inferred numeric alias is added. |
| `sefaria` / `sefaria_canonical` / canonical reference | Honor the original Hanlin provider's full-reference work identity. Let the original receiving provider resolve its catalog work, then require the exact UTF-8 canonical reference returned. No alias to `sefariaEmbedded` is invented. |
| Legacy `generation=default`, with no version or edition | Treat as the original unversioned provider contract. Capture and fence the actual native source lifetime. This does not claim that an external corpus revision was verified. |
| Explicit generation, version or edition | Preserve it and refuse opening until an original provider supplies a documented mapping. Empty explicit identifiers are not replaced by nil. |
| Unknown provider/corpus, unsupported location kind, ambiguous or missing reference | Show a concrete failure; do not guess or switch libraries. |
| `learn` or `lookup` | Explicitly unsupported by this source-opening receiver. The actual Hanlin photo-study producer uses `open`. |

Original `ReaderDestinationResolver` supplies the existing section/focus split after the source is proved. OCR/highlight text is retained as metadata; it is not used to invent a word range. Exact annotation UTF-16 source anchors remain the separate original-source bridge. This receiver makes no word-highlight acceptance claim.

## Original catalog identity mapping

Hanlin's original Otzaria producer uses `book:<id>`. The receiving native catalog uses the original source `filePath` when one exists, while its original inspector mapper still returns `book:<id>` section, segment and adjacent references. These are not assumed to be equivalent. `MaktabahOtzariaStudySource` asks the original unique resolver for the requested ID and checks the exact row's original backend locator. `MaktabahOtzariaWorkIdentity` accepts only that returned key or the exact canonical legacy key for that same row; whitespace, display titles, Unicode-equivalent alternate bytes, another row and another backend fail closed.

The live app validates the proved catalog key and exact line through the existing resolver port. An optional app-owned projection on `ActionBackendCoordinatorFacade`, wired only by `ActionLiveBackendBridge`, represents the original same-row section, segments and previous/next references using the already requested catalog key. It preserves all original text, translations, display references, versions, links and origin. The facade's ordinary default behavior, original catalog, provider and Core remain unchanged. The original facade still checks the section actually contains the requested line.

Each original-source capture retains the selected database observation, database path and generation, active data profile, and the exact original row. It rechecks those values and that row after asynchronous provider validation. The original facade's backend snapshot checks and native composition's scene/session/lease checks remain in place. The mapping is neither persisted nor used as a reusable authority token. Explicit editions and corpus generations remain unsupported rather than being mapped to the active source.

## macOS limitation

The existing `OtzariaGenericBackendAdapter` explicitly refuses catalog and section access outside iOS. The AppKit reader has legacy numeric `BooksData`/history operations, without the same native source/Core composition. Those numbers do not prove identity with Hanlin's Otzaria catalog. The Mac hook therefore parses and preserves the original envelope through startup and shows an explicit capability failure. It does not pretend to open a verified source. Full Mac passage navigation remains blocked on original provider/navigation support, not on a fabricated test success.

## Verification and remaining gates

`Tests/HQ/hanlin-study-receiver/run_checks.py` builds only the pure receiver adapters against the complete original `TorahLibraryKit` and `OtzariaActionCore` packages. It verifies exact source inventories before and after, requires a clean frozen receiver commit, preserves every attempt, and does not rerun original SDK tests. Its source manifest must bind the original Hanlin commit and package tree. The original five codec cases already accepted by the Hanlin owner are reused with their exact source scope.

The historical fourteen receiver checks passed on `47e9823cfbe98572e99bd7488d7fdd4af5266647` (receipt SHA-256 `9cea5de6e905122e37eb24f79c11c63d12b0f6434f007d19782cc06830e3e704`). They covered transport isolation, lossless original identity, ambiguity, no title fallback, canonical byte identity, numeric coercion refusal, explicit unsupported versions/generations, and the original resolver port/invocation boundary. That receipt is retained on its exact historical source and is not relabeled for the mapping changes.

For the new mapping delta, `--mapping-only` selects nine new affected cases, including actual catalog-key projection, foreign-row refusal, byte identity, same-row position/revision preservation, provider-result validation, unchanged native invocation and unsupported source boundaries. The port probe checks only this pure adapter contract. These checks neither execute the live SQLite source reader nor establish the native section projection, UI or cross-app passage-opening gates. The original fourteen checks are not repeated by this selection.

Pending gates: package graph and membership integration, Apple compilation of the three native hooks, warm/cold iOS dispatch on the exact built source pair, the exact selected library/window and new-tab acknowledgement, denied/changed source behavior, regression of existing routes, real source focus, Release scheme dispatch, and physical-device qualification when available. Mac passage navigation remains explicitly unsupported at this checkpoint. Source admission and earlier app receipts must not be relabeled for this new product source.
