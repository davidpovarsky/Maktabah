# OTZ-PRO-02 macOS Reader: exact editions and native publication

Base: 9ab9261f5f145eec7f1c510fa74e9076f766ca3d. Branch: codex/otz-pro02-mac-reader-20261201.

The seven-path product delta is frozen in [review4-source-manifest.json](review4-source-manifest.json) and [review4-product.patch](review4-product.patch). This is a development handoff, not release or native UI acceptance.

## Runtime changes

Rich global and within-book search results now retain their original locator and existing exact/default edition intent. Backend restoration uses the original typed Reader invocation and initial-resolver handoff. Redraw uses the Reader's owned published content. Legacy archive restoration stays synchronous and byte-identical.

A native publication retains the token issued by that original invocation. It validates Reader/book identity, backend generation, selected and published editions, destination, section, source bytes and readiness. Presentation awaits the actual original render-queue task that applied attributed content. Delayed native actions revalidate before selection, highlighting, semantic focus, scroll and find indicators.

Both original backend loader entries emit the existing empty macOS payload before suspension. The original controller binding cancels its native queue and clears old text. Actual error catches invoke the existing onError binding while the retained invocation is current; post-callback checks protect a replacement load. Cancellation before layout settles cancels the exact owned content task before invalidation.

The popover uses its existing itemDelegate for a Reader and suppresses duplicate numeric delivery. Other delegates keep the original numeric callback; original show/close behavior is unchanged.

Pending annotation/TOC actions follow the existing ReaderDestinationResolver and typed completion. Canonical semantic focus takes priority over localized title fallback. Retained note/delete/link actions and queued helpers capture the native publication and render identity. Add Note and fresh backend palettes additionally retain their displayed/source ranges.

**Open shared-owner seam:** the existing macOS AnnotationEditorVC has Void Save/Delete callbacks followed by unconditional dismissal. Root is coordinating an opt-in preflight with its original owner so refusing a stale action preserves unsaved text. The shared file is untouched here; stale Save/Delete refusal is not yet claimed complete.

## Preservation

[Source invariants](source-invariants-review3.json): 8/8 passed. Reader content outside macOS conditional blocks is byte-identical; the iOS current-locator getter and all other ReaderViewModel bytes are retained. Legacy ViewModel restore and controller selection/highlight/scroll order are byte-identical. Popover show/setup/cleanup are byte-identical. The complete original ArabicTextRenderer and SerialTaskQueue are unchanged. Only seven authorized product paths changed. Review4 adds only the immediate native pre-enqueue fence; [invariant reuse](source-invariants-review4-reuse.json) records why unaffected source comparisons and runtime suites were not repeated.

Duplicate macOS connectBookWithBundleFallback and unguarded readerState.currentLocator were source-grounded prerequisites, not previously observed Apple compiler diagnostics. Only the duplicate was removed; the original macOS owner remains.

No provider, public locator/session schema, annotation store, global cache architecture, iOS renderer, project membership, gate, signing or window owner was replaced.

## Executed Google Cloud evidence

All following executions use **Linux** Swift 6.4.3 with -j 1, Swift 6, complete strict concurrency and warnings as errors. Staged source hashes, unsuccessful attempts and raw output remain immutable.

| Receipt | Result | Meaning |
|---|---:|---|
| [baseline1](baseline1-result/RESULT.json) | Compile failed | Carrier omitted OtzariaLineAnchor; not a product diagnostic. |
| [baseline2](baseline2-result/RESULT.json) | 3 pass / 6 fail | Original same-ID edition/default, focus, restore and redraw defects. |
| [candidate1](candidate1-result/RESULT.json) | 9/9 pass | Initial component repair; native sink held. |
| [candidate2](candidate2-result/RESULT.json) | 22/22 pass | Original invocation/token, ABA, cancellation, failure, handoff, equal-body and Reader isolation. |
| [baseline3](baseline3-result/RESULT.json) | 5 pass / 10 fail | New original failure/payload/popover controls only. |
| [candidate3](candidate3-result/RESULT.json) | 15/15 pass | Real error/payload callbacks, original popover wiring/cleanup, once-only delivery, legacy/other delegates and reentrant cleanup. |
| [candidate4](candidate4-result/RESULT.json) | 25/25 pass | Coherent core after cancellation changes, including actual original layout-settle loop and exact provider cancellation. |

The portable carrier executes original loaders, edition ownership, typed adapter, request coordinator, cache and selected original delegate methods. Catalog/provider/archive/native appearance are explicit boundaries. It does not execute AppKit rendering. Accepted 54/43/34/79, old native 19/37 and broad product suites were not repeated.

## Actual Apple AppKit component evidence

Root owns every Apple execution. All three actual runs below used Apple Swift 6.4, macOS SDK 27, Swift 6 complete strict concurrency, warnings as errors and one compiler job. Compile/run stderr are empty.

| Packet | Actual result | Evidence |
|---|---:|---|
| native3 | Compile passed; 12/13 runtime checks passed | [RESULT](apple-native3-actual-result/result/RESULT.json), [raw output](apple-native3-actual-result/result/run.stdout). |
| native4 diagnostic | Compile passed; 12/13 runtime checks passed | [RESULT](apple-native4-actual-result/result/RESULT.json), [raw diagnostic](apple-native4-actual-result/result/run.stdout), [derived diagnosis](native4-diagnosis.json). |
| native5 | **Compile passed; 13/13 runtime checks passed** | [RESULT](apple-native5-actual-result/result/RESULT.json), [raw output](apple-native5-actual-result/result/run.stdout), [43 inputs rehashed after execution](apple-native5-actual-result/SOURCE-POST-BINDING.json). |

The native4 diagnostic proves the only failed conjunct is body equality: explicit Edition A/en produces U+202A while default/he produces U+202B at the three original directional block starts. Obsolete action ownership is rejected, the stale native restore is rejected, the default selection is nil, the actual published content is current, and original token UUIDs differ with generations 3→5. The raw bodies, Unicode scalars and token witnesses remain in the original output.

The successor changes only the equal-byte scenario to exact Edition A/he, matching the unchanged controlled provider's default language. It still distinguishes explicit selection from nil/default and requires a different original publication token. The [five-line fixture correction](native5-fixture-only.patch) leaves all 13 assertion lines verbatim, all 41 source inputs and the runner unchanged. Historical failures remain retained. Product review4 stays frozen. Native5 now passes all four conjuncts: actual byte equality, obsolete-owner rejection, stale-restore rejection and nil/default selection. Actual source token UUIDs differ, generations advance from 3 to 5, and all 43 declared inputs were rehashed after execution and matched the frozen manifest.

Executed final packet: [apple-native5-inputs.tar.gz](apple-native5-inputs.tar.gz), 123869 bytes, SHA256 7b82b856e0518b5621c079d6343daf11438bb754fce41e8eec4abd5fb57eea64.

[INPUTS.json](apple-native5-inputs/INPUTS.json) SHA256: c97a5e2291528b2368cdba9a1b0456d25069a6524db9415fc3386e7c75697402.
Runner SHA256: 9957089e63e1a99e56925f3acc27a9576696690f82802942afaabb38baef3b34.

    python3 apple-native5-inputs/native_run.py --inputs apple-native5-inputs --output <new result directory> --swiftc <Apple swiftc> --sdk <macOS SDK>

There are 41 source files plus NativeQueueMain.swift, 42 Swift compiler inputs. The complete unchanged original renderer, serial queue and text/search processing execute with real NSTextView, NSTextStorage, NSScrollView and TextKit. Exact native apply/await/presentation methods and original payload binding are extracted into explicit hosts. Controls record actual selection/scroll/find callbacks, canonical non-first focus, stale helpers, reentrant selection, redraw, failure/cancellation, stale render, equal-byte exact/default and legacy behavior.

Held boundaries: provider/catalog data, annotation catalog, preferences/notifications, asset/progress display, wider app/window ownership. This is not a full app typecheck, production-body oracle, UI/VoiceOver acceptance or release gate. Inputs1/2 are preserved but were superseded before execution: first for the original preconcurrency Cocoa import, then for the reviewed immediate post-await queue ownership fence. A stale presentation must not enqueue behind B and let the original queue's predecessor cancellation affect B.

The original NSFont.withSize calls are unmodified. Repository inspection found no supplying source extension: the actual macOS PlatformFont alias and AppKit import are included in full. The widget extension only adds computedLineHeight. Actual Apple compilation now resolves the unchanged withSize calls successfully. The original imported SDK supplies the binding; no API shim was added.

## Explicit open gates and handoff

Root coordinates the shared editor preflight, integrates and publishes this completed seven-source component repair. The Apple component attempts and their unsuccessful predecessors are retained. OTZ-PRO-03 owns original-app production acceptance, including exact-edition cold restore, modes, TOC/annotation, redraw, cancellation, keyboard/VoiceOver and real data. Component fixtures do not meet those gates.

**OPEN gates:** shared macOS annotation-editor Save/Delete preflight; whole-product Apple compilation; original-app production UI acceptance, including keyboard/VoiceOver. The real AppKit component result does not close these separate gates.

Persisted annotations have no edition tuple. This repair preserves the Reader's current edition; it cannot infer an absent historical edition and does not add a storage schema.

No worker Mac job or push was dispatched. Inputs, unsuccessful attempts, raw outputs and manifests are retained. Reproducible executables/module caches remain in the isolated worktree, excluded from git; executed binary hashes remain in receipts.

Product and active test source pass the staged whitespace check. The [retained evidence formatting record](retained-evidence-whitespace.json) records whitespace emitted by the original toolchain, original source EOFs and literal unified-patch context lines. Those hashed historical artifacts remain byte-exact; no gate or Git configuration was changed.
