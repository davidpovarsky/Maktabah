# Group B — independent QA intake and native acceptance map

**Product acceptance remains open.** This packet records actual independent evidence inspection and source review at the current recovery candidate. It does not close QL-03, QL-23, the five BATCH-B tasks, rendering performance or physical acceptance.

The base is `fb8e280c7dc06e341b3e81e180441bb2bfef84c1`. The reviewer is `agent-c203ce69a5dc437dab70a5435352a8a2`, conversation `conv-04cf8e1ad1bb45cc977bc57b0b50cbca`. The QA branch owns only this documentation directory. No product files, release gates, shared SDK files or manifests were changed. No product suite, native build, simulator job or soak was launched by this reviewer.

## Actual independent conclusions

| Subject | Actual observation | Scope and decision |
| --- | --- | --- |
| Original SQLite Darwin lifetime evidence | Original archive hash matches; all 102 payload sizes and hashes match; five terminal phases record 5,500 outcomes. | Reuse original evidence at its original source and lifetime scope. Do not replay the 5,500 operations. |
| Original QL-23 JVM evidence custody | 21 of 23 retained manifest payloads are present and exact. Two original log files are missing. | Preserve the historical component result. Fresh complete custody and remote restore remain open. It is not embedded native Rust/Tantivy acceptance. |
| Search retired callbacks | Full four-file current/original/actual-input join; 54 raw archive members checked for hash, size and mode; both compiled units reconstructed exactly from original inputs. | Qualified component evidence reuse for `fd0a51372122d6f0cca06f78289330b1923a5a86`. Original baseline 15 pass / 12 fail, candidate 27 pass / 0 fail, 234 assertions. Zero reruns. |
| Bootstrap corrupt sidecar recovery | Original Mac1 sources, 101 payloads and 102 archive files verified; raw stdout, binary digests, reports and terminal supervisors agree. | Qualified focused native component at `07905c391e3947a75cea95f88c79cfb474bdf3b9`. Actual baseline 9 pass / 9 fail, candidate 18 pass / 0 fail, 68 assertions. Zero QA reruns. |
| Original UI/Study definitions | Current manifest has 136 UI executions and two separate prototype oracles; dedicated Study gate has 22 selectors plus the embedded oracle observer. Three prepared source hashes match the current Git bytes. | Prepared source is verified. Actual current installed-product acceptance remains open. |
| Physical devices | No current physical execution is supplied by this lane. | PENDING. A simulator or successful component compile is not physical evidence. |

Details and reproducible read-only inspections are in [EVIDENCE-AUDIT.json](EVIDENCE-AUDIT.json), [SEARCH-INDEPENDENT-REVIEW.json](SEARCH-INDEPENDENT-REVIEW.json) and [BOOTSTRAP18-INDEPENDENT-REVIEW.json](BOOTSTRAP18-INDEPENDENT-REVIEW.json). The scripts inspect stored bytes and Git objects; they do not rerun the product.

### Search source review

The only production delta is four added lines in the original `SearchModeView.swift`. The original result mount captures its existing generation before publishing callbacks. Load-more, search-in-book and open-result callbacks refuse dispatch once that generation is replaced. Current-generation callbacks retain their original controller and Reader routes. No search engine, SQL, result identity scheme or Reader was replaced.

The accepted original tests actually construct SwiftUI views, but session publication, the row receiver, engine entry and Reader navigation are explicit fixture boundaries. The positive controls make an unconditional refusal fail. The original 12 failing stale-publication cases become passing while the other 15 remain passing. The fixture does not qualify rendered UI, actual engine execution, same-generation window destruction or automatic paging after a newly filtered remount. Both original compiled projections, raw runtime JSON and binary hashes were independently checked. Immutable original toolchain log whitespace is preserved.

### Bootstrap source review

The patch catches only `DecodingError` from the JSON decoder and treats it as absent resume identity. The real `Data(contentsOf:)` read stays outside that catch. The existing preparation policy retires only unidentifiable temporary download state and writes metadata for the selected release; I/O errors still propagate. The complete original DTO and download policy files are unchanged.

The same recovered original fixture executes real Foundation filesystem operations. It tests valid partial preservation, missing identity, stale progress, a changed release, six damaged JSON variants, recovery without a partial, repeat-retry idempotence, valid/corrupt offline inspection, real read/write failures and valid multipart identity inspection. Both compiled units were independently reconstructed from the exact Git inputs. The unused installation-manifest profile initializer is an explicit compile boundary.

There were no HTTP requests, real database downloads, extraction, installed-library activation, migrations or rendered UI. Actual multipart transfer and crash recovery remain product gates. Local archive integrity is verified. The producer's first encrypted upload hit Google Drive quota and remains preserved. A later bounded producer attempt actually completed offload and a separate fresh restore. QA independently read the original helper outputs and rehashed the distinct 439,211-byte restore: it equals the reviewed original archive. [BOOTSTRAP18-ARCHIVE-REVIEW.json](BOOTSTRAP18-ARCHIVE-REVIEW.json) records the completed custody without rewriting the earlier failure.

## Original evidence and relevance

The retained original Darwin container is:

`/mnt/development/projects/evidence/otz-final01-storage-20261203/sqlite-darwin-original-5500-20261203.tar.gz`

It is 1,509,113 bytes with SHA-256 `3ad241d8e3a47db8989f0bfea3bfa0e3879d8c0d5b2d36df2631693dc17deeee`. The manifest covers 102 payloads; the archive has 103 members including the manifest. The five real phases cover two lifetime cases of 2,000 outcomes each and three close/read cases of 500 outcomes each. They total 4,009 exact rows, 1,491 expected closed refusals and nine closes.

The original Linux fixed source was `f67d8f32eed70daeaa16c68c7eb60d718e10a9a4`. Original failed SIGILL evidence remains part of the record. The data owner reports that the current Connection and Error files equal the original fixed files, while Statement equals the later fidelity fix `0ad8867` with separate 17-case evidence. Consequently the entire current three-file tuple is not identical to the original 5,500-operation tuple. The data owner's exact source-equivalence receipt and the separate Statement evidence govern that join; no current full-app acceptance is inferred.

Original Linux closed evidence remains identified by:

`dev_archive_crypt:evidence/Maktabah/conv-5ee2d430ae46417b9e9d341cd2f1bd15/sqlite-f67d8f32-r2/maktabah-sqlite-f67d8f32-r2-evidence.tar.gz`

Its historical verified size is 2,289,279 bytes and SHA-256 `98d5184b5ed5489884ae8aeaa7f43bbc22b1f0c2505216e3648ace1c966f200d`. This lane freshly checked the retained Darwin container, not a new remote restoration of that Linux archive.

### Historical long runs

| Campaign | Original source | Historically accepted terminal result | Present relevance |
| --- | --- | --- | --- |
| QL-03 SQLite | `0fb345999ded39a2d68e91e348d449bd06b2408c` | 24 hours; 5,761 cycles, 23,044 reader transitions, 184,352 query groups, 517,926 rows; continuity with 2h and 8h recorded. | This older dev source lacked the later lifetime repair. It is not current native/full-corpus soak acceptance. |
| QL-23 JVM/Lucene | `1e503013039fe96e21b122aa7930a1a5a7d0b1f5` | 24 hours; 5,761 updates, 11,522 cancellations, 46,088 pages; 2h/8h continuity recorded. | This is standalone SeforimLibrary JVM evidence, not the embedded Maktabah engine. |

The original `accepted-24h-4.json` and `accepted-24h-5.json` paths are not present at the old GCP run root. Their original hashes remain in the task records and [EVIDENCE-AUDIT.json](EVIDENCE-AUDIT.json). These are historical accepted results awaiting fresh raw custody, not newly running jobs and not newly observed passes. No duplicate long run was started.

The QL-23 retained manifest is at `/mnt/development/projects/evidence/otz-pro03-hanlin-ql23-intake-20261202-2252/MANIFEST.json`. Its two missing files are:

| Original retained path | Bytes | Required original SHA-256 |
| --- | ---: | --- |
| `original/compile.log` | 979 | `58f88363d77c42d421f98cc334f0b8819b25a7322360649b193d86ced00c7cef` |
| `original/original-junit.log` | 17,246 | `969ecccc33f1de65d63302e19aff0bcdb665d2134adc156e3e7808d390634bdf` |

The remaining raw terminal, environment, status files, 5,000 query records, original runner and receipt still verify. The accepted 86 JUnit and 5,000 synthetic-query cohort used four caller lanes sharing one engine instance. It does not demonstrate four processes or four native OS scenes. Original compilation time 229.270 seconds and index creation time 12.686 seconds are distinct measurements.

A fresh Mac1 encrypted-archive top-level read located `dev_archive_crypt:evidence/iTorah-Quality-Lab/` and `dev_archive_crypt:evidence/itorah-quality-lab/`. A next-level read hit an actual shared-client Google Drive 403 per-minute query quota. The raw failure and bounded discovery scope are preserved in [ARCHIVE-DISCOVERY.json](ARCHIVE-DISCOVERY.json). No replacement log was generated, no old evidence was deleted and no archive authentication was changed.

## Native acceptance and correct deduplication

The original current release configurations are:

| Configuration | UI executions | Device/data profile |
| --- | ---: | --- |
| `ipad11-native` | 82 | 11-inch iPad, miniTest10 |
| `ipad13-native` | 34 | 13-inch iPad, miniTest10 |
| `ipad13-largest-text` | 1 | 13-inch iPad, accessibility extra-extra-extra-large, miniTest10 |
| `iphone-native` | 18 | iPhone, miniTest10 |
| `ipad13-production-release` | 1 | 13-inch iPad, production corpus, Release |
| **Total** | **136** | Two separate prototype oracles are additional. |

The dedicated Study gate requires 19 iPad and three iPhone selectors, real original provider/corpus oracles, canonical source/full-text agreement, actual URL/HID/VoiceOver transport and the separate embedded-text-and-relationships observer.

**The 16 overlapping selector names do not establish 16 reusable executions.** The release matrix puts its 13 overlapping iPad Study selectors on the **11-inch iPad**, while the dedicated Study gate explicitly requires an actual **13-inch iPad**. The three phone selectors may be reused only if source, app bundle, runtime, data and provider-oracle requirements all match. Do not declare that “136 plus six” completes both gates. The six name-only additions are each provider's same-book independent-tabs cold-restore case and actual VoiceOver/hardware-keyboard case.

No prepared-source pin repair is needed at the base: Sidebar11201, SystemMenuBar and StudyLayout test-file hashes all match the current manifest. The three-case debug Study inputs file is preparation for three four-mode cases; it does not replace the 22-case gate.

The Search/Data owners identified a material corpus gap: the latest production release is reported as `v42-20261206004418` from December 6, while retained native-search fixture evidence uses v40. The current-source receipt from those owners must join the exact real database, original package/index format and source locators before current production acceptance. No older corpus is promoted merely because it already has passing evidence. The root also identified a changed original TorahInspectorKit Core: current app pin fc4b0aca347e6ad9f9172231b3f06d0fba184fea has 14 Core files, while the old full-v40 Study oracle used 23db0f84 and eight inputs. Models, Repository and SourceTransfer differ. That source change needs an explicit fresh current-Core/v42 observation and cannot inherit the older eight-input receipt.

## Recovered task requirements

[TASK-INVENTORY.json](TASK-INVENTORY.json) preserves the read task identifiers, timestamps, comments observed and direct-child inventory. [NATIVE-ACCEPTANCE-MATRIX.json](NATIVE-ACCEPTANCE-MATRIX.json) maps all twelve QL children, both performance tasks, all five BATCH-B tasks and the two native UX QA children. The nested lifetime defect `1221097401313307` is joined through its data owner, avoiding a duplicate owner or retest.

| Original task | Missing acceptance / next accountable action |
| --- | --- |
| QL-03 MAP `1221095599107490` | Bind the final installed source/bundle/current corpus and map actual visible runtime surfaces. |
| QL-03 ACCEPT `1221095715507944` | Integrate focused peer reviews and valid original cohorts with current native receipts and verified archive custody. |
| QL-03 FLOW `1221095720466739` | Full corpus, many books, sources/commentaries, copy/annotations, provider changes and actual user-visible outcomes. |
| QL-03 STRESS `1221095673623390` | Seeded actual UI events, lifecycle/crash recovery, missing current 2h/8h/24h product receipts and separately qualified sanitizers. |
| QL-03 PARALLEL `1221095715386985` | Actual 2/3/4 OS scenes, distinct identity/geometry, resize, cancel, close during work, save/reopen and conflict behavior. |
| QL-03 PERF `1221095420633853` | Screen readiness, gesture/typing/scroll latency, CPU/GPU/RSS/leaks, hitches and original raw profiles. |
| QL-23 MAP `1221095987764198` | Separate Kotlin application, shared index and embedded native consumer; exact current package/corpus join. |
| QL-23 FLOW `1221095987996458` | Actual native current-corpus ranking, filters, Unicode/niqqud, pagination, rebuild/recovery and exact Reader opening. |
| QL-23 STRESS `1221095976698929` | Recover historic raw custody; allocate only missing current-native cases, with one execution owner. |
| QL-23 PARALLEL `1221096062949204` | Genuine independent clients/processes/shared-store races and real native scene coverage. |
| QL-23 PERF `1221095987595250` | Current index/search latency and resource observations with comparable environment and raw original traces. |
| QL-23 ACCEPT `1221095875884198` | Restore the two exact original logs and missing historical terminal checkpoint containers. |
| PERF-03 `1219613651433098` | Full long chapters in the original TextKit reader; complete text/range/RTL/selection/annotation/highlight parity, scroll preservation and actual p50/p95/hitch metrics. |
| PERF-04 `1219613602997169` | PENDING physical iPad/iPhone. Real full production corpus, 20 opens, 100/500/2,000 links, cold/warm, relaunch and raw Instruments traces. |
| BATCH-B `1219850124442105` | Rashi on Berakhot 15b segment opens the whole folio with exact focus; Genesis 1:3 opens the whole chapter; online/offline, same-section results and original search/history/tab routes. |
| BATCH-B `1219850068707719` | Hebrew/English Berakhot/Eruvin/Rashi/chapter/alt-structure TOCs; exact canonical refs, loading/empty/error/offline/retry, RTL and VoiceOver. |
| BATCH-B `1219849919983208` | Ten page transitions with the open TOC; correct selection and visible row, equal-count structure changes, late load, manual-scroll respect and stale-scroll cancellation. |
| BATCH-B `1219873565492748` | iPad TabBar, real pull threshold/retreat/canonical neighbor, UTF-16 persisted annotations, visible search highlights and clear-X behavior, Hebrew History and iPhone parity. |
| BATCH-B `1219848601160933` | Real coordinator/adapter late-resolution and participant failures; cold catalog, 2+ tabs, A→B→A, corrupted session, I/O/offline/stale token; no partial persisted session or lost old state. |
| Sidebar QA `1220037028795002` | 20 body + 20 dot transitions per language; true tree/path filtering, exact TOC state, one toolbar icon and preserved Reader state; keyboard, VoiceOver, rotation and Stage Manager. |
| Profiles/tabs QA `1220107239748221` | UUID/group/profile color/actions, cold restore, RTL/dynamic titles/recoverability, original source locators and two genuine OS windows. Original seven DuckDuckGo component cases remain separately attributed. |

The sidebar and tabs QA requirements were provided from the parent agent's current task read. Their previous Native92/Release96+2 or seven component cases are not converted into whole-product acceptance. The original DuckDuckGo receipt is `diagnostics/otz-final02-chrome-native-20261203-convbd7fa161/RESULT.json`, SHA-256 `df96dbb9a6cd0b088f716ad5302a6d08ef5d344990563760ba1bf3d1ca75c046`.

The complete native product uses Hebrew/English, RTL/LTR, Light/Dark, Dynamic Type, iPad/iPhone, rotation, Split View, Stage Manager and multiple-window dimensions. Physical and simulator outcomes remain separate. Corruption/crash injections use disposable test profiles; actual user data stays outside the test fixture.

## Ownership and continuation

PRO-01 coordinates the sole original full-app/native/release execution lane, admission and Apple resource allocation. This QA lane reviews actual source and evidence independently. Data/Library owns database/bootstrap changes and current corpus acquisition; Search owns native engines, package joins and result-action intake; the root owns Reader, Study and original native UX changes. PRO-03 owns shared SDK/Hanlin integration. This packet does not modify their files or allocate another native worker.

The immediate continuation is to deliver the two independently reviewed focused changes, bind the current v42 production corpus/package, recover original archive objects when the shared quota permits, then consume original full-app/native evidence from the coordinated lane. A historical terminal run is reused where relevant; a changed or missing case gets one named owner. Current physical acceptance remains PENDING until an actual accessible device is used.

## Follow-up review: Books Updates and search installation source ownership

The independent reviewer inspected the frozen Books Updates intake at `20c6e99a4d2159f83da5366978e993fd806a0f96` and its scalar stage `f4d2ed030fc41e95510ee4c7f5a193581bec287a`. All 54 scalar-copy and 83 NASS-conversion raw archive files match their retained hashes and sizes. The original nested native results and stdout agree. The complete generated scalar unit at the scalar stage equals the original 13/13 Apple execution; the final generated NASS unit and all 15 original projected members equal the original 8/8 Apple execution. Twelve of 14 whole NASS input files are identical; the two differing files contain the independently identified FTS and runner-union changes. The later throwing NASS binder and caller intentionally change two members in the final scalar closure, so the final 13-case closure is not called identical and no replay is claimed. See `BOOKS-INDEPENDENT-REVIEW.json` and its read-only inspection script.

The first external-database hash fix at `5643f0bd93390b89beb3ea3aee50498c46265428` has a separately retained review. All 52 raw files and both actual compiled projections were checked, with original 7 PASS / 7 FAIL and candidate 14 PASS / 0 FAIL. That review found two additional source-ownership gaps in the actual callers: an already stale initial database URL and source changes after asynchronous package staging. The source owner then implemented the successor at `c47a4611b652967ad4bf706e7076e770daea32cb` and ran justified controls for these newly changed boundaries.

The independent follow-up review verifies every hash, size and mode in the successor's 163-file raw archive, and reconstructs all four complete Swift projections exactly from frozen production inputs. Original source, driver, fixture, compiler observation and command bindings match the retained artifacts. External-source admission changes from 14 PASS / 3 FAIL to 17 PASS / 0 FAIL; original actor installation orchestration changes from 4 PASS / 11 FAIL to 15 PASS / 0 FAIL. Exact initial bookmark/URL ownership is required, and selected database plus database/lexical file identities are captured before resolution and rechecked after resolution and inside the existing publication lock before the original publisher. Rejected fixture cases publish no package, emit no readiness, and clean the fixture staging directory. See `SEARCH-INSTALL-SOURCE-INDEPENDENT-REVIEW.json`.

The initial 14-case raw packet remains unchanged. Its later custody supplement preserves the original runner and fixture, labels inner command reconstruction, and explicitly records that the compiler hash was not captured before those first executions. New successor controls retain the compiler/runner/argument provenance before compilation. The earlier independent review is preserved as chronology; its two source findings are resolved by the separately reviewed successor, not retroactively erased.

These are component and source-custody findings. The search fixtures have explicit source/profile, resolver, stage, lock and publisher boundaries, and do not qualify the actual original network, atomic publisher, cross-process writers or multiple OS windows. Books results do not qualify a full installed-library update or bypass provider admission. The QA reviewer ran no native compiler, product suite or accepted Quality Lab suite during these reviews. Current full-corpus workflow, engine-package version joins, native product acceptance, performance and physical-device requirements remain tracked separately.

## Current v42 component and independent corpus oracle

The current data component at source `8bed18765232659243ca5702e4396b17653b85b6` has a separate independent review in `V42-DATA-ADMISSION-INDEPENDENT-REVIEW.json`. All 21 payloads plus the embedded index match the retained native packet. Eight whole production files and the new driver equal the actual compiled inputs; numeric compile/runtime exits, empty owned process groups, binary and stdout joins were verified. Both original DTO plans match the retained official release API and two-part manifests field by field. This is Linux execution in Swift5 language mode with in-memory installation manifests; it does not execute the original release client, install a database, or qualify the app. The initial SQL aggregate error and successful bounded continuation remain separate. A later independent Mac read verified the actual distinct source and restored archive files against the original helper put/get logs; see `V42-DATA-ARCHIVE-INDEPENDENT-REVIEW.json`.

The current Reader/Study component uses source `990ffdbc876e5d811296e1da946aff0b0379fa95`, the current app-declared TorahInspectorCore `fc4b0aca347e6ad9f9172231b3f06d0fba184fea` (all 14 files), 21 complete production input files, the retained explicit unused SQLite convenience decompressor boundary, and the new component driver. Independent review identified three remaining oracle weaknesses: source text was only required to be nonempty, final graph mapping was not directly joined to the independent relationship membership, and anchored occurrence sets could mask duplicate rows. The metadata trace check also needed to distinguish schema introspection from content reads.

One independently owned immutable SQL/Zstd observation closed those gaps against the already completed component output, with no native compile or component replay. It used the raw-dictionary Zstd API separately from the product's prepared-dictionary decoder, strict UTF8, and the declared plain-text transformation order. Every source and target byte comparison, graph ID/matched side, source anchor, target coverage span, group identity and anchored-row multiplicity passed:

| Natural book ID | Complete relationships | Exact anchored occurrences | Unique hydrated targets | Verified mapped text occurrences | Complete source lines |
| --- | ---: | ---: | ---: | ---: | ---: |
| 107 | 100 | 104 | 101 | 102 | 7 |
| 6 | 503 | 567 | 461 | 505 | 28 |
| 1 | 2,039 | 2,218 | 1,993 | 2,140 | 31 |

Across these units, the independent oracle checked 2,616 unique source/target compressed lines. The metadata trace has one original window query per complete unit and zero commentary-content reads; its references to `line_content` are schema introspection only. Source/corpus identities and the absence of new database sidecars remained unchanged. Original setup failures in native01/native02/native03 are preserved, their product/Core inputs are unchanged, and the successful Core compilation from native01 is reused byte-for-byte in native04.

The terminal independent oracle is `study-v42-oracle01/RESULT.json` with SHA256 `47bcf2cc5bdf1f16780075a9df0807ca152b9f8b03a2c8db40158117d299817d`. Its complete text witnesses contain locators, byte counts, compression dictionary identities and hashes; graph witnesses contain exact locator membership. They contain no corpus plaintext. `study-v42-oracle01/EXECUTOR-TERMINAL.json` preserves the actual owned job's exit0 and result output. The source, generation, provider, cache, UI and performance boundaries remain explicit: this qualifies these complete current corpus components, not the iOS singleton/lease, generation transitions, four rendered layouts, VoiceOver, actual multiple windows, physical devices or an Apple performance SLA.

## Original Quality Lab archive continuation

Fresh encrypted-directory listings located the exact original conversation objects `components-24h-dec3.tar.gz` (1,066,546 bytes) and `closed-evidence.tar` (49,469,440 bytes) under `evidence/iTorah-Quality-Lab/conv-0d48488488a7441f8294a511fec3448d/`. Subsequent content reads were rejected by the shared Drive client's query quota. No archive-level checksum or restore is claimed from a listing. `ARCHIVE-DISCOVERY-CONTINUATION.json` preserves the exact observed locators, original 2/8/24-hour Asana checkpoint hashes, successful listings and later quota errors, without reexecuting any Quality Lab campaign.

## Closed Study packet and subsequent independent source reviews

The closed Study gzip and xz containers independently match all 204 payload files plus the original inventory, including actual native01–03 failed fixture attempts, native04 success, original source/binary/trace/text inputs, and the independent full-unit SQL/Zstd witnesses. The two containers preserve identical payload hashes, lengths and modes. `STUDY-CLOSED-ARCHIVE-INDEPENDENT-REVIEW.json` records this local custody check. Encrypted offload and distinct restore remain separately attributed to the owner and are not inferred from a local archive check.

`FULL-V42-PREPARATION-INDEPENDENT-REVIEW.json` verifies source preparation only: the complete new fixture is the original full-v40 gate with an explicit allowlist of v42 metadata, namespace, type-label and original release-parser adaptations. The pair, process fence and cold-open verification functions are unchanged. The retained gate and boundary files are byte-exact; the retained INPUTS JSON sorts keys and is value-identical, with both original and retained hashes reported. No preparer, corpus copy, compile, publication or rollback was run by this review. Current complete Search input, exact final source, coordinated Darwin execution and storage admission remain required.

`LIFETIME-NARROW-CLOSURE-INDEPENDENT-REVIEW.json` supports resolving only the original deinit self-queue lifetime defect after published source intake. It joins the original task DoD and actual historical failed-lifetime/close-read fix receipts to exact current Connection/Error source, while separately identifying the accepted later Statement fidelity change. The whole current source tuple is explicitly not identical to the original 5,500-operation tuple. No repeat run or broad QL, app, UI, multiwindow, full-corpus, performance or physical-device closure is implied.

## Original cancellation-owner component retained

`CANCELLATION25-INDEPENDENT-REVIEW.json` joins five complete current caller/adapter/model/policy source files and four original declarations at root `7ae0460850744de668104ce1116e38974fd490d3` to the actually compiled original packet. All 21 input files, 344 raw payload hashes/lengths/modes, both binary identities, all 50 case stdout/result pairs and 203 assertions per variant were independently checked. The historical qualified baseline remains 12 PASS / 13 FAIL and candidate 25 PASS / 0 FAIL; no product test was replayed.

The initial original Swift compilation failure remains 50 NOT_RUN. The later baseline explicitly captured the same original Task owner; its separate source identity is retained. Actual component execution used Swift tasks and macOS SwiftUI/Observation with explicit network, storage, engine and app-host boundaries. It does not establish iOS navigation, real installation, complete current corpus, full application, multiwindow or physical-device acceptance.

## Frozen task inventory and verified encrypted Study custody

`ROOT-TASK-MATRIX-INDEPENDENT-REVIEW.json` verifies root `a3e6e89f7f8de386e1944ef0c8ad33ff9294ac9d`: all 45 explicitly requested user task IDs, 37 direct Group-B rows, every listed descendant and the 21 independently retained QA snapshots reconcile to 73 unique records and 68 open tasks. Four previous completions are retained and only the narrow original lifetime defect is newly closed. The review identified and resolved three precision issues: the separate Study embedded observer, the actual approved Bootstrap18 Mac component allocation, and separate product implementation versus independent QA ownership. No broader acceptance status was changed.

The original 136 UI executions, two release prototype oracles, dedicated Study22 and separate embedded observer remain required. The 13 overlapping iPad selector names still require their original 13-inch route. Full VoiceOver/HID/provider/selector requirements remain linked to the original native matrix, with physical-device and all requested visual axes open. The inventory is a frozen metadata observation, not a new live fetch of every task or a product test result.

`STUDY-ENCRYPTED-CUSTODY-INDEPENDENT-REVIEW.json` and `STUDY-MAC-CUSTODY-READBACK.json` close the previously pending encrypted custody check. The original archival job succeeded with put/get exits 0; all five original Mac receipts equal their retained Git copies. Independent read-only Mac observations on 2026-12-10T16:23:10Z verified distinct source/restore inodes and the exact 2,863,232-byte xz SHA-256 `3007babc26aa9b3552732134d7e8160b5ac9aaa44d342a5cec87586fd2a4fc00`. This joins the prior complete 204-payload archive verification. QA did not repeat the helper transfer or any product execution. The older QL archive content/hash discovery remains separately blocked and is not promoted by this result.

## Current v42 Zayit source and semantics review

ZAYIT-V42-INDEPENDENT-REVIEW.json verifies the original complete producer at source fd612841a44b792b2a6b6c94429143d9c8f1f181, its actual terminal job, all 19 source inputs and four original binaries. The producer processed all 8,300 books and recorded 7,996,943 indexed source lines. Large index segment digests remain attributed to the original producer receipt; QA verified their presence and sizes and did not rehash or rebuild the 4 GB index. Reconciliation of the 5,795 source lines excluded by the original cleanup path was still pending this frozen observation.

The original C ABI query receipt has 30 passing checks. Independent read-only SQL joins verify all 287 original source locators and the original filter metadata; 55 distinct source texts were independently decoded with the same raw-dictionary Zstd route previously qualified for the Study review. All 50 quoted-phrase source results contain adjacent normalized query tokens, and the 50 Flexible-mode source results contain both required tokens. Flexible is the public scoring mode; its internal nearValue 5 is not a five-word-distance contract.

The initially named Unicode-decomposition case repeated identical UTF-8 input and therefore established repeat-query behavior only. The owner's subsequent distinct-byte probe preserves a real failure: canonical and reordered combining-mark requests both return 112,988 hits with identical first 50 IDs, while the canonically equivalent U+FB31 presentation-form request returns one hit. The three NFD strings are equal. This remains an open native search defect; neither the original 30 checks nor the focused 2-pass/1-fail result is relabeled as complete Unicode acceptance. No engine query, producer or test suite was rerun by QA.

## Current original Action intake and real-source root resolution

ACTION-V42-INDEPENDENT-REVIEW.json audits frozen 08cbc8a8e31c04308b8497c384ca08d587b96a14. Every one of the 436 retained raw files matches its hash, size and mode. The unchanged head-only resolver baseline passes 8/10 real-v42 controls and fails two whole-title requests; the candidate passes 10/10. The candidate's 52 selected Core XCTest cases pass in the original stdout. The earlier Core snapshot already contained original cancellation intake and the new controls on Git base c47; it is not an unchanged c47 tree. Its four resolver failures and separate missing-fixture setup failure remain retained.

The six cancellation product files reproduce the original 28af486 edit blocks exactly, while the current manager's three later child-cancellation handlers remain verbatim. The resolver forwards an entire known title or alias to the source's canonical TOC, preserving source existence, ambiguity and edition-budget checks. Independent immutable SQL observations verify the retained 8,300-book catalog, the complete target TOC and exact source locators: book3478 root TOC403309 proves line2302673 and chapter א TOC403310 proves line2302675. The source-derived root lineIndex0 is not fabricated.

The complete original Core executes on Linux through explicit readiness/catalog ports. App integration/facade files are inventoried source, not an Apple app compilation claim. Current manager/facade Darwin installer execution, real foreground scene wiring and the prepared optional task observer remain NOT_RUN. The focused package selection is not the entire test inventory. QA performed only retained-artifact/source review and five bounded read-only SQL observations.

## Search-history localization source review

HISTORY-LOCALIZATION-INDEPENDENT-REVIEW.json binds corrected source 3ef8ec51f2bdd2770b5c3f27b2ad570401354f8d. The exact original Hebrew full-text title is preserved through Search Book Text. All 819 original catalogue entries and their bytes remain unchanged; three new keys have English, Hebrew, Arabic and Indonesian values. Delete and Clear All reuse unchanged existing entries. The same original UILabel updates its text from the actual environment locale in both makeUIView and updateUIView, retaining its typography, Dynamic Type, sizing and accessibility identity. This is a localization-only source review; Apple compilation, displayed translations, runtime locale switching and native accessibility remain pending.

## Historical archive observation at 16:30 UTC

ARCHIVE-DISCOVERY-1630.json retains the one bounded follow-up read after the newer Study archive succeeded. The older Quality Lab container still returned the original shared-client quota error, with zero bytes received. No historical container digest, restore verification, new soak or automatic retry is claimed. Existing original 2/8/24-hour evidence retains its historical source and platform limits.

## Original full v42 Otzaria producer

OTZARIA-V42-PRODUCER-INDEPENDENT-REVIEW.json verifies the actual terminal job, retained original compilation, 21 whole production Swift files plus one explicit unused boundary, complete original lock projection, actual binaries/libraries and 11 native bridge inputs. The source tuple also equals frozen root32a. Raw engine logs contain exactly 8,300 book additions totaling 8,002,738 documents; original reopen, checkpoint, zero quarantine and four bounded filtered queries agree. QA verified small metadata hashes and closed 5,605,040,035-byte inventory. Six large segment hashes remain original supervisor observations; no duplicate index rehash or producer execution occurred.

The original Rust timeout, initial missing-Crypto-module failure and successful compilation's two warnings remain retained. Current local engine checkout is clean at original d5, with all 61 tracked Rust files equal Git and filesystem change times before successful compilation. A separate original pre-build checkout hash/dirty-command receipt was not retained; that custody limit is explicit. No Apple, semantic-runtime, installation, broad query, physical-device or performance gate is inferred.

## Zayit coverage inference and selected-asset identity clarification

ZAYIT-V42-COVERAGE-INFERENCE.json supports exactly 5,795 cleaned-empty source rows from original completed SQL counts, the two unique ID primary keys, zero original orphan counts and the exact producer's sole skip branch. This is an inference, not a row-ID enumeration or validation of every cleanup decision. The separate owner's bounded counter timed out and is not treated as a successful count.

ZAYIT-V42-METADATA-IDENTITY-CLARIFICATION.json resolves the earlier field-name question. Original release/installation models preserve selected manifest asset b152, joined compressed archive bb7 and canonical SQLite a4 separately. Both original Zayit consumers compare requiredDatabase.compressedAssetSHA256 with installed.digest, which is the selected official asset. The existing b152 value is correct for this multipart native contract; no metadata edit or index rebuild is warranted. The original question and its exact source/official-asset resolution remain traceable.

## Restored original Study control ownership

STUDY-OWNERSHIP-INTAKE-INDEPENDENT-REVIEW.json verifies frozen7cd and exact final controls SHA2438664f against the original three accepted source changes. All317 payload hashes and sizes in the original39/46/232-file packets match. The original pairs remain distinct: options24PASS/16FAIL to40PASS (200assertions), mode18PASS/10FAIL to28PASS (140assertions), and defaults15PASS/8FAIL to23PASS (128assertions).

Re-evaluating only the exact original pure projection recipes with frozen immutable Git bytes reproduces all9 original compiled candidate inputs byte-for-byte. No compiler, binary, native suite or original main was invoked. The earlier book/category save callback guards also remain byte-exact from the current root source.

The original40 and28 observations use actual Apple SwiftUI.Binding with explicit Reader boundaries. The original23 uses the full Foundation preferences/store and exact callbacks through one reversible fresh-suite constructor seam. These remain separate component observations; there is no combined91-case run, rendered original options view, cold restart, physical device or multiwindow acceptance claim. The earlier15-case evidence is not newly executed or requalified by this review.

## Backend session selection: independent original component review

`BACKEND-SESSION-SELECTION-INDEPENDENT-REVIEW.json` joins the frozen `5300f3b4` packet and the two-file `e90a2b97` correction to all 228 original payloads, their hashes, sizes and modes. Both original job notifications were read independently and retained in `BACKEND-SESSION-JOB-READBACK.json`. Each run contains **14 scenarios and 383 assertions**: the original baseline has 342 passing and 41 failing assertions; the corrected candidate has 383 passing assertions. The same frozen runner, driver and explicit boundary are used. All sixteen complete original source inputs and fourteen compiled whole units were checked, including the two exact reversible fixture constructor substitutions, and the eight original navigation methods were reconstructed byte for byte.

The 378 literal expected values match across runs. The five original object identity checks correctly compare two retained objects within each process; their addresses are not required to match between different processes. The original verification-only failure from comparing those addresses is preserved. No runtime was repeated.

This result covers the original Linux component and real isolated snapshot-file rollback. Native property observers and publication hooks are preserved in product source but are plain receivers in this fixture; actual provider catalogs, the global iOS persistence writer, Apple-only modes, rendered UI, cold launch, OS windows and physical devices remain separate open gates. The BATCH parent remains open.

## Real-source Unicode control and subsequent custody

`ZAYIT-REAL-SOURCE-UNICODE-INDEPENDENT-REVIEW.json` independently joins the original `6421db1a` builder/consumer pair to 18 frozen Rust inputs, the actual job result and raw query frames. The two isolated fixture rows are byte-identical to immutable v42 source rows 6219669 and 7705839. Both compressed source values and their original dictionary were rejoined; the previously qualified independent raw-dictionary decoder confirms their complete UTF-8 text. All retained hit book/line IDs, titles, references and source bytes match. The three distinct UTF-8 queries have the same NFD form and produce the same two-hit candidate frames. The baseline's source sets remain preserved. No query, index, compiler or original test was replayed by QA.

The separate retained focused build contains four normalizer tests and two snippet tests. Its original source commit and later ordinary-message commit have identical trees; the only subsequent product input before the real-source pair is the bounded writer option. The original test-binary hash in its custody supplement remains identified as a later observation. The real-source pair still uses **schema 2** and does not qualify the later schema3 old-index rejection or a corrected full-corpus index. The actual metadata files were read separately because the original CASES recorder used an alternate filename and stored null there.

`ZAYIT-REAL-SOURCE-UNICODE-CLOSED-CUSTODY.json` provides a later read-only hash join to the retained original library, query binary, two-worker builder and dedicated consumer. It preserves useful immutable paths before the owner reuses Cargo's target directory. The exact executed QA script and the original report keep their then-valid target observations; future readers should use the supplement's closed-copy paths.

`BACKEND-SESSION-ENCRYPTED-CUSTODY-REVIEW.json` verifies the later `fcb8eee2` custody records separately from the component review. All 27 original Mac metadata/log files match the frozen Git mirror; the original put/get job is terminal with return codes zero. A new read-only Mac observation hashes both the local source and the distinct restored file: 1,746,273 bytes each, SHA-256 `4618d57c96e819d2236cc16c5119faa3aae852f59208c609bfc8ba2defa5c41f`. The original shared-client 403 failure remains preserved. QA performed no new archive upload/download or native build.

`SEARCH-INDEX-LOCALIZATION-INDEPENDENT-REVIEW.json` covers the single English/Hebrew update-guidance entry at `58e23b0b`. Its 729-byte insertion reverses to the original catalog exactly; all 822 old entries and bytes remain unchanged. The new key matches the actual NSLocalizedString caller at `5a32b3cd`. This is source-only review; runtime compatibility and native localization presentation remain separate gates.

## Schema 3 admission and isolated package

`ZAYIT-SCHEMA3-INDEPENDENT-REVIEW.json` independently reviews the original terminal `job_60cbea0ad127` execution at source `33f6f451` / product `5a32b3cd`. It joins all 18 Rust inputs and seven contract inputs to immutable Git, reconstructs the complete original manifest declaration, and verifies five closed binaries and the original command/log receipts. The **33 original passing checks** remain explicitly partitioned: six real-source pair checks, eight native admissions, seventeen Swift manual/managed/constant checks and two package checks.

The seven negative native cases return the C consumer's normal exit code 3 with structured schema/metadata errors and no missing database inputs. They are not crashes or silent setup failures. Each variant's non-metadata index payloads match its original control, and the changed/missing metadata matches the intended case. The two Swift entry points use the complete original validator; the full distribution service and session/cache lifecycle remain source-only joins.

The isolated package retains two actual source rows under its explicit test profile. QA independently hashes and decodes its fourteen small Zstd parts, compares every decoded byte with the complete nonoverlapping source ranges, and recomputes its artifact identity. The original schema2 package is rejected before an output directory appears. The already independently decoded v42 source witness is reused through exact fixture/database/record hashes; no source SQL decoding or engine query was repeated. The 289 raw regular-file/symlink entries are inventoried as a fresh QA observation; they are not presented as a pre-execution archive manifest.

The corrected complete production index/package, original corpus installation transaction, Apple compilation, native localization, scene/cache lifecycle, full UI, real OS windows, VoiceOver and physical-device gates remain separate. This result does not change the scope of the preserved schema2 observation.

## Apple Zayit artifact route and original full-v42 native hit joins

The schema3/normalizer Apple route is source-reviewed in ZAYIT-APPLE-ARTIFACT-ROUTE-REVIEW.json. The original build script produces the device and two simulator architectures, and standard CI keys cover corrected Rust sources and Cargo locks. The current focused local-artifact route remains bound to the older reviewed Rust tree; PRO01 must admit a genuinely matching newly built Apple framework and exact source contract. No Apple build, guard modification, simulator, UI or shared-SDK native acceptance was performed by QA.

OTZARIA-V42-NATIVE-QUERY-INDEPENDENT-REVIEW.json joins the original Search-owned job job_991a32e66bf1 and its 16 retained observations to the actual immutable production-v42 source. All 350 retained hit instances match 245 unique lines across 64 books: actual catalogue-derived native IDs, book titles, source locators, zero-based line indices and raw HTML heading references. The heading witness read exactly 57,010 relevant indexed prefix rows; it did not replay an engine or whole-corpus occurrence scan. The first 150 pagination IDs are distinct. All 50 retained advanced distance0 hits have ordered adjacent-word witnesses. The unpointed, pointed and presentation-form requests return identical full pages and totals.

All 350 visible snippets are substrings of their normalized actual source. The 53 snippets requiring one HTML entity decode are original expected renderer escaping, not a product defect; the initial raw comparison and its correction are retained. Reviewer-only setup failures are recorded separately in QA-REVIEW-SETUP-FAILURES.json: an incorrect static map cardinality stopped before SQL, followed by the first 55s bounded SQL deadline. Memoizing the hash of immutable dictionary bytes let the unchanged indexed-prefix witness complete in 15.251s. No original native execution was repeated.

The full global occurrence oracle and Torah count receipt are separate Search-owned gates. The original current d5/schema4 producer and retained query observations do not confer Apple application, device, current managed-install transaction, UIKit rendering or physical acceptance. OTZARIA-NATIVE-QUERY-QA-PACKET.json binds the closed private witness packet; encrypted offload remains explicitly pending the owner.

## Complete original v42 occurrence counts

OTZARIA-V42-GLOBAL-OCCURRENCE-INDEPENDENT-REVIEW.json independently audits the original Search-owned full scan and native query receipts. All 81 retained partition files match their original hashes. Their ordered coverage headers sum to 8,002,738 rows; the original executed driver additionally re-read every primary key, checked each coverage digest, exhausted the key cursor and required 8,300 distinct books before COMPLETE. QA did not repeat that SQL scan.

The 228,509 retained positive line-multiplicity records independently reduce to the exact native results: בראשית has 150,752 token positions in 109,501 live documents, and אברהם has 184,284 positions in 119,008 live documents across the complete current source. The separate original Torah scanner covers the actual 6,038 rows of canonical books1–5 and gives משה 616 positions in 569 documents, with all five per-book totals preserved. All 150 previously source-qualified pagination rows have positive multiplicities in the complete SQL oracle.

The three oracle modules and original validation archive join immutable commit8c801452 byte for byte. Their 5,000 grammar,18 scanner,11 CR and2 LF controls were reused explicitly for the global run. Its actual current cross-checks are 1,007 normalization comparisons,1,251 regex/scalar token comparisons and32 raw/prepared dictionary comparisons. The seven current CR-containing rows carry37 carriage returns; LF document-boundary rejection remains intact. The separate Torah scan executes the original scanner's own18 self-checks and32 dictionary comparisons.

All61 current engine source copies match immutable d5 Git, and the normalizer matches the retained original source hash. This snapshot predates the SQL oracle; it does not retroactively change the separately documented earlier native-build source-custody limitation. The original output-parent setup failure, which stopped before SQL scanning, remains retained. The three actual job outcomes are recorded in OTZARIA-GLOBAL-ORACLE-JOB-READBACKS.json.

These are qualified counts for the three named queries and their stated scopes. They do not close all search semantics, semantic-vector engine, performance SLA,2/8/24-hour soaks, managed install, Apple framework/UI or physical-device gates. Closing and encrypted custody of the complete original owner packet remain separate.

## Closed schema2 expanded-index retirement evidence

Independent metadata review joins all 59 original expanded source files to the original complete 56-file package stream and three retained excluded metadata/lock files. All 72 verified Mac payloads match the original GCP inventory. The successful encrypted put/get job job_c7eb9c82cb04 restored a distinct 3,181,660,160-byte tar with SHA-256 1627b8e614fc980a4e517285f5b7042ee97f9c7930f7cfa9836660c3b28aafec; the original quota-403 attempt is retained.

Only the exact two obsolete expanded roots are eligible for a root-coordinated action after an immediate privileged holder and alias recheck. All compressed parts, original binaries and source/result logs, unique interrupted 63,201,280-byte part, databases, Mac containers and encrypted archive are excluded. QA performed no deletion, data rehash, package replay or restoration. Historical schema2 Unicode failures remain; this is custody/reconstruction evidence, not corrected schema3 or native product acceptance. See ZAYIT-EXPANDED-RETIREMENT-INDEPENDENT-REVIEW.json and original job readbacks. The initial metadata-only QA observation-field mismatch is preserved separately.

## Original QL timed-workload admission audit

Read-only source, checkpoint and ownership recovery did not establish an unchanged current native Otzaria d5 + v42 2/8/24-hour runner. Historical QL-03 is a dual-schema SQLite fixture; QL-23 is Kotlin/JVM Lucene. The retained full-v40 Reader stress is a 24.57-second component gate. Current native regex benchmarks use two warmups and five measured runs. The recovered Mac timed supervisor targets Hanlin exclusively and cannot be relabeled as Otzaria.

The original engine runner directory is absent locally. A fresh read of the 1.07 MB components archive succeeded but contains other components; the separately located 49.47 MB closed-evidence object returned quota403 with zero bytes. Both observations and the no-retry boundary are retained. No engine soak was observed on GCP/Mac1, but stale heartbeat/lock text is not a live-owner clearance. PRO01 remains the Apple coordinator. No new soak, runner edit, simulator/process/lease mutation or corpus operation occurred. See QL-CURRENT-NATIVE-SOAK-ADMISSION-REVIEW.json for original requirements, exact source/runner identities, checkpoint references and the remaining admission conditions.

## Native Zayit source identity and cancellation review

The independent source and receipt joins are in ZAYIT-NATIVE-SOURCE-ADMISSION-INDEPENDENT-REVIEW.json. All 25 compiled input files match original Git bytes, closed copies and the clean publication source; all four closed binaries and all 18 equivalent publication trees were independently checked. The retained wrong-source control changes from 1/2 to 2/2, nine focused Rust controls pass, and the persistent-engine controls reject three actual source changes after successful queries. The eight original job terminal readbacks are retained separately.

The first cancellation control remains 8/13 failed. The later two-CPU control is 14/14; the final independent dispatch-controller control is 10/10 on one CPU and includes an actual MainActor queue witness. Native SHA remains synchronous and non-interruptible. Its 4.159-second observed interval covers the whole native factory on a 512 MiB padded two-row fixture, not the full production database or a hash-only benchmark. The first live-source setup failure did not preserve its initial returned frame; the report records that limit explicitly. No Apple framework, app, UI latency or soak gate is claimed.

Source and retained evidence are clear for the one coordinated prepared full schema-3 producer at 09104eb57, after the execution owner checks current capacity and applies the original 3,300-second bound. QA did not execute the producer or replay these controls.

QL-23-FRESH-PARENT-SOURCE-ADDENDUM.json binds the newly available minimal Asana parent snapshot. It confirms the original consumer separation, single-owner rules and terminal evidence requirements; current native performance and timed soak gates remain open. The preceding read failures and QL-03 source limit remain preserved.

## Reader navigation title generation and update-phase evidence

READER-LABEL-GENERATION-INDEPENDENT-REVIEW.json verifies the complete 98-payload original archive, 28 source-to-Git joins, each retained binary and raw runtime report, and exact inverse of the one platform-conditional adaptation plus passive probe. The accepted original Combine pair is 17/4 to 21/0; the justified exclusive-update phase pair is 23/2 to 25/0. Each pair keeps identical controls and ports; the two process-specific host identity values are compared within their actual runs. The initial Observation port attempt is preserved as unqualified, and the original 21 controls are preserved in the 25-control follow-up.

The original whole SwiftUI label now observes backend generation, includes it in its task/state key and refuses a new title lookup while the resource-update phase is preparing. The title policy is unchanged. Actual retained NSHostingView/AppKit lifecycle and passive title/state values support this bounded component result. The original coordinator remains a source contract reference, not a compiled database transaction. Existing detached I/O may still finish; its obsolete result is publication-fenced. Actual iOS visuals, accessibility, corpus replacement and physical devices remain open.

READER-LABEL-ORIGINAL-JOBS-AND-CUSTODY.json retains the seven original terminal readbacks and independently reviewed encrypted put/get receipts. The exact 636,609-byte archive SHA a8229ee1 was restored to a distinct inode. The original first quota error remains visible in the put log. QA did not rerun a component, restore or upload.

## Apple source closure, compressed baseline custody, and bounded QL recovery

The Apple source bundle review binds all 23 actual Git inputs, its 18-tree publication ledger, original build script/verifier and historical receipt limits. All payloads were deliberately transported as mode 0444; original Git modes remain provenance. The original three-target Apple build is still pending PRO-01 allocation, and the old focused reuse guard is not widened. The 94.808-second historical framework build has no recorded peak RSS or target-workspace size and cannot qualify the corrected schema3 consumer.

The compressed baseline review clears only the explicit 100 aliases of 56 closed parts, subject to separate root authorization and an immediate complete owner preimage/FD/mmap census. All 56 archived hashes join the original complete roundtrip and independently restored encrypted container. All 24 noncandidate files remain, including the unique failed part0044 and invalid128-byte control. A changed Mac source-tar inode is explicitly excluded from current proof; the independently restored container has unchanged size, device, inode, mtime and ctime. No payload rehash or deletion was performed by QA.

The one newly authorized GET of the original 49,469,440-byte Quality Lab closed archive failed HTTP403 before receiving any bytes. Both original attempts and their source/log hashes remain retained. Recovery stopped; no current native timed soak is admitted from unavailable original runner source.
