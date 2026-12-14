# Ariel V5 — Otzaria, Zayit and VReader development checkpoint

This checkpoint records delivered product changes, their actual acceptance scopes and the remaining work. It is a development handoff, not a full-product or release acceptance.

Conversation: conv-7f1757a35c5a4a8eb58c62eff20d30ae. Root: Ariel, agent-6027374d897d47c5aa75e0999c9d0177. Maya owns SDK/consumer work; Noam owns search/SQLite/Zayit; Omer owns VReader/Readr. All three are internal domains of this conversation. The user's V5 authority permits independent development and safe development merges. Codex retains Otzaria release/signing/TestFlight responsibility.

## Published product sources

| Product | Published source at this checkpoint | Delivery |
| --- | --- | --- |
| Maktabah/Otzaria |93b2dfd2b501860f6e1c741c7f93c2854bec741d; product source unchanged from2967e776, Source tree9533ce72c4b03c690499d804261f50b167eb85a5 | Both otz/ariel-v5-product-7f1757a3 and otz/ariel-core-v2-1e6cdadf-20261213; PR138 |
| VReader/Readr | 7d1a898e721e0c4e9dc63a24f0e3158de38acbdb; tree30a95e0490d1d6618d22b6de00e5ee33201fbc0e | PR1 merged into the approved V4 development branch; V5 fast-forwarded to the same commit |
| Standalone Zayit | 6f82546ad71828c91cb900f7fb3ef7fd416a7e3d | Combined PR1; previous PR2 superseded, full parent histories retained |

Maktabah PR138 is the existing delivery route to the release owner. This work has not merged into a protected release branch, signed an Otzaria archive or uploaded TestFlight. VReader main and Zayit master were not changed by this work.

The source SHA in this table precedes this documentation checkpoint. A later documentation-only commit does not imply another runtime test or a new product source cohort.

## Otzaria product changes and exact acceptance

| Area | Product or original delivery | Actual evidence and boundary |
| --- | --- | --- |
| SQLite WAL visibility | b053bbc2 / PR141 removes the immutable read-only interpretation that hid WAL changes | Original component13/20 →20/20. Database/current-app corpus acceptance remains separate |
| SQLite cancellation | 80205801 preserves cancellation while queued and running |13/27 →27/27 component checks |
| Index ownership | ed296d36 retains original owner/generation boundaries through cancel/rebuild/install |6/20 →20/20 with180 assertions; separate managed original17/17 with183 assertions |
| History |127dafd7 / PR144 uses one captured connection for rows, pending sync and order | Fresh current composite9/17 →17/17,82 assertions and12 source inputs |
| Study source/CommunicationKit |30fb10d1 / PR143 maps the original reader descriptor and identity |18 vectors,12 identity checks and Swift/TypeScript round trips; historical producer3/3 qualified separately |
| MiniApps lifetime |180838ce / PR142 retires menu/annotation ownership with the original scene/window | Original18/18 component checks, with explicit ports; real multiwindow UI remains open |
| MiniApps attachments |67053f5b streams retained attachments in64KiB chunks |9/9 including exact64MiB+37 bytes; full Coordinator Swift6 compilation on macOS. The iOS-only caller is source-review-only; caller UI responsiveness and crash durability are outside this scope |
| Saved results |0cb9b2b5 / PR146 refreshes cached results after tree mutations while retaining the applied query during a later debounce |8/24 →24/24 plus4 qualifications; whole manager with explicit AppKit ports |
| Embedded Zayit source |e86aa450 / PR139 restores the original schema3 source |14 Swift/Rust input files matched; historical v42 full4.6GB/8,300-book/8M-document evidence, C ABI19/19 and Swift32 retained within their original scope. Current Apple binaries/XCFramework/consumer acceptance remains open |
| Share55 | Original ShareSheet method and two complete dependent files |55+3 fresh checks on the original cohort; subsequent MiniApps wrapper changes were qualified by exact affected-input comparison, not called a new full combined run |
| Hanlin query cancellation |2d097203 |7/16 →16/16 and separate complete-file iOS AppIntents Swift6 typecheck. Explicit storage ports; real Keychain/provider/Shortcuts UI is outside the component |
| Actions5 |69678551 | Original5 selectors passed,48 checks,18 HTTP requests and3 compiles via original m1 SSH. Previous SIGTRAP executions remain failures. No selector, threshold or assertion was weakened |
| Search snippets |a1b06fc4 | Boundary whitespace is preserved between highlighted fragments, with final UTF16 trimming;6/24 →24/24,72 assertions and15 original renderer controls. Readiness fixture default-argument maintenance is not new readiness acceptance |
| MiniApps original44 |bd159ba9 original fixture/evidence intake | Original42/44 →44/44,233 assertions per phase;146 product/157 fixture inputs and581 raw payloads verified. No product source changed in this intake |
| Zayit readiness stamp |e9bd7f2e | Same-size replacements within one second now retain exact Date fractional bits. Baseline3/12 on M4 and candidate12/12 on Mac2,24 identical expected assertions; host difference explicit |
| Background AppIntents queries |4815cd87, integrated by2a619b81/2967e776 | Cancellation checked at entry, after await and before publication in six Book/Location query entry points;17/30 →30/30. Five noncooperative replies still occurred once, but published zero times. Complete-file iOS AppIntents typecheck passed separately |

These results are not summed into a fictitious full-suite total. Each directory under docs/verification retains its original source bindings, controls, raw receipt pointers and qualifications.

### Important retained failures and fixture qualifications

The BackgroundQueries component run passed30/30 but its combined wrapper then failed because the full-file typecheck fixture omitted the existing ActionSearchQuery source. Adding the complete original ActionSearch.swift resolved that fixture; the full-file compiler phase then passed separately. The runtime tests were not replayed or relabeled as a single all-pass wrapper.

Actions5's direct Sentinel and original SSH routes both had effective UID501 and console UID503. Their measured launchctl managers differed: UID0/System for Sentinel and UID501/Background for SSH. The Sentinel selectors terminated with AppSSO SIGTRAP before behavioral receipts and first HTTP; the unchanged original selectors later passed through the authorized SSH route. This is an observed launch-context difference, not a claim that the test processes ran as root or a general causal repair to AppSSO.

The original reproduction controllers and patch evidence retain their exact bytes, including harmless historical EOF/context whitespace. No controller was reformatted to improve a diff check. Source and new metadata checks are clean; original whitespace qualifications remain explicit.

PR140's original tab-reveal product postimages were already present in the development source from V4. Its native iPad hitability, geometry,1pt/2pt viewport and20-round-trip gates are still open. No duplicate UI implementation was added. PR145 was merged normally at8498cd660 after independent154 read/comparison checks. All71 added evidence blobs are exact, all four original commits are ancestors and product Source tree9533ce72 is unchanged. Its V4 FAIL0/5 is preserved separately from accepted V5 Actions5. See PR145-MERGE-INTAKE.json and PR145-INTAKE-QUALIFICATION.md.

## VReader/Readr development delivery

VReader remains the engine base and Readr remains the original interface. Original Nook/Yuedu/Foliate and AI/OCR paths were preserved; WI2/AskAI HOLD was not activated.

| Area | Change/evidence | Actual result |
| --- | --- | --- |
| Tokenizer |dda99f50 |12,848 parity cases,25,712 assertions,16 oracles and45 Swift tests. Component microbenchmarks improved94.3–96.2% against b781; this is not an application speed claim |
| Covers |f967d1fb | Minimum pixel-dimension repair, original UIKit16/18 →18/18. Four network/preview cases remain separate |
| Nook adoption |13e4f3ce / preserved original commits through3950 |154 whole-module files built and36 ReaderPresentationSession checks passed; original project memberships and112 UI tests retained |
| PDFView |dddb1d77 evidence only | Original3 component checks passed in Release/-Onone and3 in DEBUG, with product source unchanged. Full-app MLX/CudaBuild trust gate blocked before product compilation. The three historic full-app PDF/memory failures are not closed |
| TTS sleep timer |e58c56e0 | Paused/preparing states freeze time; expiration occurs through refresh without reentrant pause.79/84 →84/84 test definitions,88/88 invocations across original narration components |
| PDF selection snapshots/writer |a99bb4e3 | Original Snapshot10 plus Writer3 passed13/13 on Apple;25 whole product files and exact session-ID extraction. Gestures, clipboard, database durability and real app interaction are separate |
| EPUB anchors |f9e78b2a, merged7d1a898e | Existing corrected generator tested in a real attached WKWebView:18/18 definitions,29/29 invocations,14/14 WebKit cases,0 skip/warnings |

The final EPUB paired comparison used the same corrected fixture and changed only the original generator preimage/current input. The historical preimage passed13/29 invocations and produced measured shifts up to1,200px on prepend,160px on eviction and384px on delayed image decode. Current nonempty anchors had0CSSpx displacement in all12 applicable cases; two empty-root cases retained their original expected scroll state. The fixed1CSSpx oracle was unchanged. Original setup/fixture failures were retained.

The EPUB fixture's single font line-height correction was applied to both variants before the final paired run. It is documented as a fixture correction, not a product fix. Root independently verified131 payloads,13 Git source blobs, the paired source difference and the exact four project-file additions. The normal development merge retained the tested tree exactly.

MASTER1221011945572467, all17 direct children and7 grandchildren were read. VREADER-REMAINING-GATES.json records each task's classification and remaining scope. Readr acceptance is tracked inside VReader; it is not counted as another independently tested app.

## Standalone Zayit source and current CI

The website dependency graph had20 audit findings and10 existing lint errors. The original resolver updated i18next to compatible26.7.2 and transitive packages, without forced overrides. Audit now reports0; lint reports0 errors/0 warnings. TypeScript/Vite passed with the pre-existing bundle-size advisory. Unchanged Hebrew/English153-key catalogs passed six real React SSR/router cases and1,944 assertions; live browser animation is outside this result.

Website product fixes initialize the existing particles once per mount, move the unchanged modal/router function from the entry point, remove an unused hook export and use const for the original SEO binding.

Native configuration now references the published Jewel0.37.0-261.26222.65/icons261.26222.65 pair while preserving Kotlin2.3.21 and Compose1.10.3. The original pinned Nucleus action selects GraalVM mode only for Windows native-image rows, pairing NIK25 with MSVC. Other matrix entries, task names, release triggers, permissions and licenses are unchanged.

Current combined source6f82546a:
- JVM compile/test/Kover job151995898333 passed on run49381300104 attempt2.
- The original HTML report has1,023 reported cases:975 executed passes,0 failures,48 skipped, across95 classes. Skipped classes are listed in JVM-TEST-REPORT-SUMMARY.json and are not presented as passes.
- Linux DEB, Windows x64 and Windows ARM64 installer jobs passed; website/lint/DCO passed.
- The first JVM job failed while fetching original Kotlin plugin dependencies before app compilation. The exact URLs were later available. One failed test job was rerun on unchanged inputs and passed; the earlier failure remains preserved.
- The workflow's overall conclusion is cancelled because the original macOS job could not acquire a hosted ARM64 runner. Latest-attempt carried metadata does not establish a new Mac execution.

No release/deploy workflow was dispatched, master was not merged, and the CI installers are not published releases.

### Qualification of the 48 skipped cases

The retained original HTML artifact was independently reviewed against app6f82546a and SeforimLibrary1e503013. All48 case pages contain org.junit.AssumptionViolatedException at the original corpus guards. They are unexecuted integration acceptance, not975 additional passes or demonstrated product bugs. The95 class rows sum to1023 total,975 executed passes,48 skipped and0 failures.

The seven classes require a matching seforim.db/catalog.pb or seforim.db.lucene pair and canonical book/line/TOC IDs. CI does not restore that corpus before jvmTest. TocLineIndex8/8, CopyWithSource21/21 and CommentariesReapply12/12 are separate executed component classes. Some later integration branches may return early if a selected sample is absent; future corpus acceptance must qualify which assertions actually executed. No assumptions, source, fixtures or test counts were changed. See zayit-corpus-skip-review/README.md and its source/HTML custody manifests.

### Local macOS continuation

The original private JBR25/Node24/NIK25 setup ran21:06:22.514–21:06:49.706UTC, all13 phases successful. All624,402,778 archive bytes were retained and verified. Independent closure at21:09:21 checked14 PIDs and13 groups twice with all source/controller pins exact; closure13da3feb5032f1394f7457979c78f8498a7a153c9573d534ad3f435d1604b6cc. Sampled peak RSS51,019,776B and maximum budgeted new disk1,844,617,216B stayed inside1GiB/4GiB/900s. The earlier original2s process-census failure before admission is retained. Own actual/future allocation returned0/0.

The concrete original packageGraalvmDmg build candidate is preserved in macos-build-preparation03/. Contract702d1b17355a98933494653dc3b3e886d0d24440719de41f00c737c9cbd0bf97 was independently source-reviewed by Ariel and Omer. Its26GiB aggregate forecast includes Gradle4G, both original Kotlin4G daemons, native builder10G and4GiB overhead; NEW is24GiB and total deadline3600s including terminal reserve. Candidate01's22GiB forecast was superseded before any build entry after the second Kotlin daemon was identified. All12 original outer resource/ownership functions and5 driver ownership functions remain byte-exact. No native build has entered.

The build preserves source6f82546a/gitlinks, original Nucleus plugin provenance, original runtime heap and Gradle/Kotlin strategy. Original local ad-hoc signing remains part of the task; Developer ID/notarization/publication are not requested. Sentry6.10.0 telemetry and auto-upload are disabled and locked through its original Property API; local includeSourceContext remains unchanged. OS HOME is retained, while Java/Gradle/Maven/Kotlin/npm/TMP state is private.

A concrete preparation defect was corrected: original Nucleus deletes its npm caches after successful packaging. The bounded observer now retains exact package/lock metadata while the unchanged child runs, checks stable1MiB reads,64 records/8MiB limits and compares with the actual logged electron-builder version and --publish never. This is dependency-resolution metadata/integrity provenance, not hashing of every installed npm module. The observer's six Linux controls passed; they are not native/product acceptance.

The original read-only route/census at21:32UTC found31,610,959,298B available on the new M4. Build26GiB+OS3GiB+the then-active UD2GiB peer did not fit. A later actual-entry delivery reported Yuval's6GiB scope at21:35:54UTC;26+3+6=35GiB exceeds32GiB physical before other peers. No active scope was stopped, no threshold reduced and no resource reservation claimed. Source-clear candidate03 did not enter during those observations. A later factual change was rechecked once: Yuval physical return3dc75eca was read directly and the original21:50:29UTC census confirmed its PIDs/groups/namespace absent. There were no observed active compilers/build workspaces, but available RAM remained29.44GiB; own26 + OS3 + retained Naama archive0.5/CoreM0.25 alone requires29.75GiB, before unresolved upcoming proposals. Yuval6 is no longer carried as a live blocker. The final natural inbox read at21:54:45UTC then supplied an authentic Roni entry at21:52:03.500UTC for4GiB RAM; own26 + OS3 + Roni4 =33GiB exceeds32GiB physical. This is owner-message evidence, not a new independent Roni census. Candidate03 closed as NOT_ENTERED_RESOURCE_FIT with no valid payload, product dispatch, standing allocation or deferred execution. See ZAYIT-MACOS-FINAL-RESOURCE-HANDOFF-03.md; all earlier observations are retained as dated history. An actual attempt still requires complete current source-backed peer forecasts, the original fresh route/capacity gate, a short-lived entry payload, actual output and independent physical closure. See ZAYIT-MACOS-RESOURCE-QUALIFICATION.json. No installer, UI or release result is claimed.

## Restored historical Zayit24h evidence

The original encrypted engines-24h-r1.tar.gz was restored by the original archive helper and read back:
-7,328,696 bytes; SHA2569b32f0e8cbb1a63f2e7234cb97df48924ba31e3cc2a973ac677524ebb9d5b330.
- accepted-24h-5.json SHA256384236b71f15da697f41ced0349dfc29039b6bd0e25259b7fc37211a11a825b2 matches the original Asana receipt.
- All5,761 raw cycle rows and2h/8h/24h prefixes were rechecked:11,522 cancellation records,46,088 pages,contiguous generation/old/new IDs and matching available digests.
- Original elapsed time86,426.588s on4,098 synthetic documents.

The original SeforimLibrary gitlink1e503013039fe96e21b122aa7930a1a5a7d0b1f5 still matches current Zayit6f82546a. The historical app SHA differs. This permits qualified reuse of the historical JVM/Lucene engine result, not current app/UI/Rust/Tantivy/Swift/native corpus acceptance.

Two process snapshots, the compiler receipt, supervisor source and originally referenced22:46 review are absent from the packet. A different original23:16 review agrees on terminal counts/digests; it is not substituted as identical evidence. The raw records establish recorded cancellation flags and counters; stronger provider-entry semantics remain attributed to the original producer acceptance. No new24h soak was run and no broad QL task was closed.

## Remaining product and acceptance work

CORE-REMAINING-ASSESSMENT.json preserves the dated26-gate search assessment. Its old archive-path absence is superseded by the restored evidence above, not silently edited.

Priority remaining work:
1. Current Otzaria app with original schema3 Apple binaries/XCFramework and matched production database/index; exact hit opening/highlight, stable IDs,50/100/150 pagination,metadata across >100 rows,requery/retry,cancellation and index-status UI.
2. Full-corpus SQLite concurrency, lock waits/RSS/responsiveness; upgrade/recovery, paired installation and multiple windows. The legacy Books Updates CSV does not supply the required authenticated backend/schema/source-digest/migration contract; preserve the original refusal.
3. Four original study layouts, commentaries/Mikraot Gedolot/comparison/Sefaria/navigation synchronization, Sidebar/native tabs/Command Palette/global search/profiles/Inspector: current UI matrices, iPad/iPhone, HE/EN/RTL/accessibility, two windows and cold restart remain native acceptance gates. Existing source/state/component proofs are retained.
4. App Intents/Spotlight/QuickLook/Share/Action/background/Guided Tours: the new component fixes do not replace installed-system, provider, user permission or physical-device acceptance.
5. Unified Documents/Notebook/Pinkha/Hanlin: keep original producer contracts. SDK3's client/decoder/admission result is not live-engine/storage/UI consumer acceptance. The managed accessor's same-owner native consumer gate remains open, so the existing unavailable path stays. No replacement document engine was written.
6. Hanlin package-risk producer PR114 d8098128 is source-review-only as of20:48UTC. It does not authorize upgrading the consumer's native acceptance or removing any guard. The Otzaria read-only catalog adapter does not reproduce that producer bug.
7. VReader current full app: original MLX/CudaBuild trust boundary, PDF Loading reproduction on the exact user-file path, three full-app memory failures, real RTL/multicolumn selection/clipboard/storage, Original Pages ↔ Reading View, TOC/bookmarks/search and native resize/accessibility.
8. VReader physical narration/ListenBar/Now Playing/lock-screen/local-voice/SleepTimer acceptance; original2h/8h/24h stress, sanitizer and multiwindow gates. Current component tests do not close them.
9. Standalone Zayit macOS package and native UI after original resource admission. Browser animation, release and publishing remain outside current CI acceptance.

The late UnifiedDocuments postmerge19 receipt was independently read at the end of this run. It is a real19/19 Host8/style1/SDK3/CAS7 plus public API compile on producer54f64c3f. Its866-input manifest excludes PinkhaAnyNative; the selected cases do not call performManagedWorkspaceOperation. The original contract still leaves Apple consumer compilation and same-owner host acceptance pending. Otzaria consumer SHA53764e18 and its original @available(*, unavailable) guard remain unchanged. See udsdk-postmerge19-review/QUALIFICATION.md.

Quality Lab coverage is recorded per original campaign: QL03 Otzaria, QL09 Readr inside VReader, QL10 VReader, QL23 Zayit and the consumer portions of QL06 Unified Documents/QL07 TorahInspectorKit. SQC and Dependency Watch classifications already reside in ../2026-12-14-ariel-v5-inventory/. Historical logs and mailboxes were not converted into duplicate development tasks. Existing completed F01/F02/F04/F08 state is preserved.

## Recovery and operation

Current identities, source refs, exact source/evidence hashes, task IDs and recovery paths are in CHECKPOINT.json and INPUT-MANIFEST.json. Full original raw archives remain at their pinned GCP/Apple/encrypted-archive locations. Public projections do not include unrelated raw mailbox records or temporary artifact-download credentials.

Mailboxes and six project delta lists were refreshed during the active run, with all pages and relevant recursive children reviewed. The counts280 core records,216 Quality Lab records and87 SQC/dependency records overlap and must not be added into a unique-task claim. Development Heartbeat and owner-authorized status email record actual work only.

This checkpoint does not promise background work after the active conversation. A future continuation must read current source/PR/inbox state and use fresh original resource admission before any new native phase.

## Active-run disposition

The tested development intakes and source-qualified evidence are published in the approved development refs. The final late UnifiedDocuments19 review did not open its managed-accessor consumer gate; the original unavailable guard stays exact. The concrete macOS build preparation is delivered but not executed because the complete original resource fit was not obtained. Current and future Apple allocation for Ariel, Maya, Omer and Noam-search is0/0. No waiting loop or later run was scheduled. The remaining app/native/corpus/device/release gates above are open, not completed tasks. The latest eight mailboxes and six project-delta pages were read again at21:57UTC, with no new scoped product task or owner instruction in that delta.
