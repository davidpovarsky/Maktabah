# Original TOC and navigation continuity

## Product gap and scope

Ordinary original backend section loading invoked `loadTOC(book:)` at its existing initial, locator and internal entry points. That operation cleared the tree and selected structure synchronously, then selected the provider's first structure again. The original TOC structure callback existed but had no production subscriber, so selecting another structure did not feed the original reader's navigation array or slider.

The product change is confined to:

- Source/Features/Reader/ViewModel/BookTOCViewModel.swift
- Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift
- The lazy tocViewModel initializer in Source/Features/Reader/ViewModel/ReaderViewModel.swift

Ordinary section navigation now asks the original TOC owner to retain its loaded/loading tree only for the same actual weak BooksData owner, exact backend locator, active backend and canonical provider generation. The explicit loadTOC operation still forces the original reload/retry path. Cleanup, replacement book ownership, source changes and provider generation changes prevent reuse. A cancelled load whose loading flag has finished remains retryable.

The existing onStructureChanged callback publishes the existing original navigationItems array. It uses the actual reader/book/TOC source predicate and retires old default-item requests through the existing ReaderContentLoadCoordinator generation. No content destination changes when a structure is selected. The original bounded initial-section resolver remains unchanged and uses its original provider response even if a later structure choice wins navigation presentation. Explicit empty structures stay empty and are not filled by a stale default response.

The patch preserves the original layout, TOC row, sidebar and toolbar geometry, provider engine, persisted IDs, annotation lifetime and release gates.

## Source and ownership

Product commit d23cff2ae0f8a7ae7d79626e5ef0e524b7a31cc6 on base52bc1cb3217b0bf8bc231be38c4237257cc6980f. The isolated branch is otz/reader-toc-navigation-continuity-e4c21e0a, Mac2 /Users/m1/builds/otz-reader-toc-navigation-e4c21e0a/source.

Both Macs' actual owned workspaces/processes and the three source paths in the original08452 and root72a worktrees were checked before writes. Root reserved these paths; core confirmed its separate annotation ownership. All compilation uses an isolated Mac1 component workspace. The full app and UI campaign remain with build_release.

The final product diff is PRODUCT.diff. Exact source bindings are retained in the preparation and result manifests.

## Native proof boundary

The component compiles complete original BookTOCViewModel and Reader+Content source, original request coordinator, SQLite identity registry, model/parser/string implementation and exact original reader current-book/edition/publication/lazy TOC/slider/page/TOC-selection declarations. The real original LibraryReaderRenderModel prepares fixture provider sections in source mode. Remaining reader carrier fields, provider transport, legacy connection and adapter integration are explicit boundaries.

Identical controls compare the baseline and candidate. Expected baseline failures are preregistered in the same unchanged assertions. Scenarios cover alternate structures, original next/previous/slider/TOC navigation, synchronous tree identity, in-flight request reuse, explicit reload and removed structure, empty selection, late default responses, initial work-root resolution, actual book replacement, provider generation, stale completion and failure/cancellation retry. The changed loader's original lifecycle assertions run separately without editing their assertion source.

Previously accepted69 TOC UI/structure controls, Study633/447 controls, menu suites and unrelated source checks are not replayed. They do not provide new UI credit for this change.

Native evidence does not establish a full app build, rendered iOS behavior, live provider transport, physical keyboard/VoiceOver, multiwindow operation, TestFlight or release acceptance.

## Preserved failed preparation

Native01 used actual Xcode27.2 build27B52 / Swift6.4.2.1.9 / macOS SDK27.2 and stopped before runtime because the explicit fixture duplicated the render model already present in the full original model source. No product assertion ran. Its source, command,3915-byte diagnostic and closed lease are preserved. The fixture correction removes the duplicate and invokes the complete original render model; all product bytes and assertion bodies remain unchanged.

## Actual verification and exact assertion accounting

The final input is committed and published as 16cac4f6b50fa6b489799ad4c4c3d65ae5af6b16. The product bytes are unchanged from d23; 18ba7, 46474 and 16cac change fixture context or the precise setup/reuse driver only.

Native03 completed on Mac1 at 2026-12-06T20:10:49Z with **PASS**:

| Scope | Executed now | Reused | Combined result |
| --- | ---: | ---: | --- |
| Original baseline controls | 21 | 198 | 123 PASS, 96 preregistered expected FAIL |
| Candidate controls, first runtime | 219 | 0 | 219 PASS |
| Original changed-loader lifecycle | 34 | 0 | 34 PASS |

The baseline's 198 reused original assertion IDs contain 102 PASS and 96 expected FAIL. The 18 refreshed assertions are the six original offline/cancellation retry scenarios across Otzaria, Sefaria and Sefaria Embedded, with the same three assertions in each scenario. The other three are the **same original fixture health IDs**, rerun for the fresh SQLite namespace:

- registry / original shared SQLite storage is active and quiescent
- provider / all controlled original requests completed
- registry / no original user defaults fallback

Thus 198 + 18 + 3 = 219 original IDs. No assertion, expected-baseline flag or health predicate was removed or substituted. REUSED-BASELINE.json records every reused and refreshed ID and hashes the unchanged scenario bodies. The driver checks all retained packet bytes, complete generated original sources, toolchain, raw failed outcome, original observations, original health block and exact retry predicate suffix before reusing anything. It preserves the original order and requires candidate IDs and expected-failure flags to be identical.

Native02 remains **FAIL**, with its raw 117 PASS / 102 FAIL outcome intact. All 96 expected product failures occurred, plus six original-failure-state setup failures. Its one-shot provider error had been armed before the original initial content pipeline, which legitimately calls the TOC path more than once. Fixture-only 16cac lets that pipeline settle before arming the original explicit failed reload. The exact error/cancellation predicates and retry assertions remain unchanged. Candidate runtime was correctly withheld until this correction was verified.

The final compilation used genuine Xcode 27.2 (27B52), Apple Swift 6.4.2 (swiftlang-6.4.2.1.9), and the explicitly resolved macOS27.2 SDK. Commands retain Swift6, complete strict concurrency and warnings-as-errors. All three final compile stderr files are empty. The supervisor's separate version query reports swift-driver version1.168.6 on stderr; it is not a compile diagnostic. No global Xcode selection changed.

The original mac-storage guard admitted 512MiB forecast with 4GiB OS margin and 1GiB reclaimable RAM requirement. Actual admission: free12,976,041,984B, required4,831,838,208B, reclaimableRAM5,604,720,640B, no peer leases or compilers. Original lease58f35c430bdb5b983221fc9e / owner84612 / runner84624 closed with exit0, estimate0, childnull at20:10:49.371544Z. Actual PIDs were absent on the following read. No app, simulator or foreign process was changed.

## Exact identities and durable custody

| Artifact | SHA256 |
| --- | --- |
| BookTOCViewModel.swift | f23544927cc280322765ffcb1ee632c5bb6e632e8c3ec5fa35656f0428a84deb |
| Reader+Content.swift | 3b1d2471ee009f58d462e7a0377701b6e33921610b01b289ece322630fd76458 |
| ReaderViewModel.swift | 7cd89e2e14541b17df487fd4daa94a59a7223a803931ee0cc397656832e21710 |
| PRODUCT.diff | 3547b07927bb86e46f5cee1a0a84d3602e4c5a71fdb38e89ff26118789353d47 |
| Final PREPARATION.json | 199244f01c7ce5b92cc32371f455d878ea493b4b9921c63ab208b9f79484ac47 |
| Final native03/RESULT.json | faa913163c06cf793c21236718e1ca321ac5f3a8ef7d14e437578d3fb1804506 |
| Final candidate/OBSERVATION.json | bf380a4eddcf58969c5047b053003253c772ffe2608a37f8c2947bb0a25f5e12 |
| Final LEASE-CLOSED.json | 3d132aa8bcd7aa1441442835544de3586ab264b2e492d17a479464329d432abb |
| Retained FAILED native02/RESULT.json | f9117c208c4efb0f90df865fb4719be4eae7dc169cb429b4083f285844c49b1d |
| Retained native02 baseline/OBSERVATION.json | 411a3c05c4dd63f95820c781ad177f866b50e566fd3da270383f01e3a98459ae |
| Complete RAW-EVIDENCE.tgz (3,032,110B) | 6a71ae93552101640ec0e5d4acc732f6f63f13dec1ac157ed53bbfcb8a78e798 |

RAW-EVIDENCE.tgz preserves 69 exact raw files (9,675,228B uncompressed): all three immutable source packets, native binaries, disposable SQLite fixtures, failed and successful observations, full commands, logs and closed leases. Reproducible compiler module caches are excluded. Text receipts are also available unpacked in raw/ for review; RAW-MANIFEST.json binds every original byte and origin path. Evidence was transported over the existing pinned GCP→Mac1/Mac2 SSH aliases with both host identities and whole-archive SHA256 verified; no Windows custody or credentials changes were involved.

Original Mac1 workspaces are /Users/m1/builds/otz-toc-navigation-native01-e4c21e0a, native02-e4c21e0a and native03-e4c21e0a. The complete raw archive is /Users/m1/builds/otz-toc-navigation-evidence-e4c21e0a.tgz. The reviewed source and published evidence live in the isolated Mac2 worktree above. Full app, original22-selector Study campaign, physical interaction/accessibility and release acceptance remain open with their original owners.
