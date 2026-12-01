# PRO-03 unified documents: ownership and acceptance matrix

Prepared read-only from the current user authorization and Asana evidence, 2026-12-01.
Current conversation owner: PRO-03; conversation_id conv-7ba26ad237ae4ea2a3d404a853f073cb; run_id chat-25eb55fb2d39404084987ff0b0fe285c.
This is a proposed operational matrix for root to publish after reconciling live source. It does not mark any new product gate passed.

## Master arrangement

Create a dedicated joint MASTER in the three projects and link these existing tasks:
- Notebook normal release/upgrade:1220973323922384.
- Notebook NotesSyncKit/batching/recovery:1220997607355509.
- Shared managed-storage experiment:1221023840458267.
- Otzaria Annotation Exchange/native editor:1220545194715722.
- Original D linked-sync handoff:1220942263716015.
- Other active Otzaria system integration:1221006210489998.
- Otzaria shared resource owner:1220934194215218.
- Pinkha ordinary release integration:1220972745449584.

Preserve old acceptance details and component receipts. Do not close or redefine the no-E2EE experiment through creation of the general MASTER. User now authorizes PRO-03 as the single coordinated release/merge owner; record scope and handoff with existing independent system-work owner before touching its mutable worktrees or caches.

## Proposed work packages and single owners

| ID | Work package | Implementation owner | Inputs/dependencies | Deliverable and close condition |
|---|---|---|---|---|
| U00 | Source intake, ownership and living branch map | PRO-03 | Five handoff files, live refs/processes, existing agents | Recorded live canonical roots, branches, SHAs, dirty state and leases; preserved all original work; separate source/release/experiment lines |
| U01 | Versioned Unified Documents and native-editor contract | PRO-02 author; PRO-03 consumer review; PRO-01 editor review | U00 | One published contract/schema/package pin with compatibility and authority rules; all three routes ACK exact version through Asana/shared handoff |
| U02 | Notebook original editor as consumable SDK | PRO-01 | U01 | Original editor UI/code packaged without clone; editor factory, injected document/session owner, draft export/restore, capabilities, settings, locale and assets supported; consumer compile receipt |
| U03 | Pinkha original editor SDK and shared store | PRO-02 | U01 | Original native editor factory and managed/encrypted store adapters; real runtime/account/Space/CAS/drain binding; stable logical UUID, assets/history/unknown preservation and capability matrix; consumer compile receipt |
| U04 | Otzaria editor selection and original UI hosting | PRO-03 | U01; U02/U03 interfaces; existing Annotation editor | Global default, per-document/type choice, native/Notebook/Pinkha embedded surfaces, side/window/fullscreen, restore unsaved drafts, iPhone/iPad resizing and accessible original design |
| U05 | Otzaria Unified Documents/Annotation Exchange adapter | PRO-03 | U01/U03; current exact ledger/CloudKit source | Existing SQLite/ledger/outbox/revision/CAS retained; explicit reversible enrollment and link mapping, same logical identity, local/encrypted behavior unchanged |
| U06 | Canonical Torah source anchors and cross-app navigation | PRO-03 host/source mapping; PRO-01/02 consume contract | U01/U05; native locators | Typed stable source anchor and selections; source visible in both editors/apps; exact Otzaria reopen; reverse linking of existing documents; explicit missing/changed-source outcome |
| U07 | Shared capabilities consumption | PRO-03 integration; PRO-01 NotesSyncKit owner; PRO-02 store/search/format owner | U02/U03/U05/U06 | Search/tags/folders/objects/relations/history/Markdown/AsciiDoc/assets/MiniApps wired through existing SDKs with declared support and lossless unsupported payload retention |
| U08 | Source-bound SDK intake and shared native build | PRO-03 sole shared-build owner | U02–U07 handoffs | Full exact dependency graph, package/asset hashes and toolchain, source gate, original apps/extensions compile; reuse unchanged accepted receipts |
| U09 | Three-product acceptance and actual UI evidence | PRO-03 sole shared E2E owner | U08; one frozen candidate set | Matrix below executed once against exact source; screenshots inspected; defects fixed, only affected gates repeated; no full-product credit from CLI/component tests |
| U10 | Experimental managed storage qualification and migration decision | PRO-02 implementation; PRO-03 integration/migration test owner | U03/U05/U09; P1 original gates | Separate managed candidate and synthetic data, real ACL/offline/history/migration/rollback acceptance, no automatic production adoption or existing-data transfer |
| U11 | Coordinated signing, IPA and TestFlight | PRO-03 only | U08/U09 relevant gates, signing profile mapping | Unique build numbers, signed/exported IPA with hashes, ASC COMPLETE/VALID/internal testing availability verified separately for every app; physical gaps explicit |
| U12 | Durable SDK/documentation/project guidance | Each author for own SDK; PRO-03 cross-repo policy/intake | U01–U11 as applicable | Versioned package docs/examples/migration/capability contract and project AGENTS guidance; archive/source receipts; SHA pinned downstream consumption |

Assignment is recorded in task text/owner registry; do not change human assignees or due dates absent a need. User specifically authorized cross-conversation coordination via Asana/shared documents. No direct visibility into other conversations is assumed.

## Contract review checklist (author PRO-02)

This proposes required semantics, not new competing implementation:
1. Stable logical document identity independent from native object ID, local SQLite row, file path or editor; account/Space/store scope explicit.
2. Versioned source-anchored envelope retaining native opaque payload and unknown fields; ownership of metadata/content/source/link fields explicit.
3. Read/mutate operations under authenticated lease/session; revision token and compare-and-swap; operation ID; result states committed/conflict/unknown/cancelled-before-dispatch; durable ACK only after the original readback contract.
4. Editor factory accepts injected document/session handle; original view creation, capabilities and native UI state. No editor-owned alternate document DB.
5. Draft capture/restore and window ownership semantics, including pending mutations and async drain before disposal; switching editor never implies save/discard, synchronization opt-in or promotion.
6. Resource/attachment handles bound to document/account/Space/run, validated size/hash/type; controlled preview URLs and resource lifetime.
7. Source anchor supports original backend/book/work identity, chapter/page/paragraph/content ID, source revision/semantic key, exact text range and selected quote with fallback provenance. Canonical references only when verified.
8. Search/history/relations providers stay in existing SDK; unsupported content preserved with visible limitations and safe read-only/editable-capability boundaries.
9. Explicit optional migration adapter and rollback receipt. Local/encrypted entries do not enter a managed store by changing editor preference.
10. Cross-app links identify logical doc plus authorized store scope; no credentials embedded in deep links; current account mismatch is rejected or handled by explicit ordinary account flow.

## Shared acceptance execution matrix

All new integration rows start NOT_RUN. Existing receipts listed later may qualify unchanged subcomponents only. PRO-03 executes every row below unless delegation is explicitly recorded before a run.

| ID | Scenario / exact pass criterion | Evidence boundary / dependency |
|---|---|---|
| A01 | Select Torah text in Otzaria → create in preferred native editor → save → reopen Notebook and Pinkha; one logical UUID and one current revision stream | Three actual built apps; source and payload readback; no standalone fixture counted |
| A02 | Create Notebook document → link source → edit within Otzaria → open/edit Pinkha → Notebook reload observes both edits | Same logical doc; exact session/account mapping and CAS results |
| A03 | Create Pinkha document → edit Notebook → Otzaria reopen/source navigation | Same logical doc; relation and native object mappings retained |
| A04 | Switch all three editors for an existing document, including unsaved draft and cursor/context where supported | No duplicate identity, silent save/discard or content downgrade; real embedded UI |
| A05 | Global default survives app relaunch; per-note override wins; clearing override returns to current default | Preferences do not alter storage class or migrate data |
| A06 | Per-document-type editor selection works and unsupported type produces an explicit lossless path | Capabilities rather than imitation editor |
| A07 | Side pane ↔ independent window ↔ fullscreen; iPad narrow/wide, iPhone and resizing | Correct window/document ownership, focus, no lost draft or leaked session |
| A08 | External app link resolves the same authorized document; return to exact Otzaria source | Deep link contains stable IDs; no path/title-only identity |
| A09 | Source anchor preserves book/chapter/page/paragraph/range/word selection and semantic IDs through all three apps | Original native source fields and diacritic offsets maintained |
| A10 | Renamed/moved/changed/unavailable source does not jump to unrelated text; explicit fallback/provenance shown | Test only existing engine-supported recovery semantics |
| A11 | Existing Notebook/Pinkha document can be linked to an Otzaria source and reopened in both directions | Explicit user action; no recreation of document |
| A12 | Hebrew/English mixed content, RTL/LTR, dark/light, large type, keyboard/VoiceOver, focus and labels | Actual UI screenshots and accessibility observations on supported platforms |
| A13 | Tables, images, files, Markdown and AsciiDoc survive cross-editor edits and app relaunch | Exact structured/opaque payload and attachment hashes retained |
| A14 | Unsupported blocks/fields survive edits elsewhere in same document without silent flattening/removal | Readback/diff of unsupported payload and supported edits |
| A15 | Hanlin MiniApp runs within note through original library, returns result to same document, survives reopen | Original MiniApps invocation/source ownership; no test mock UI |
| A16 | Shared search finds current notes/documents from all three apps with tags/folder/object/relation filters | Same store/index authority; no duplicate results from independent copies |
| A17 | History shows current and prior versions and restores through original mutation/CAS path | Restore creates valid next version; original source/attachments/metadata retained |
| A18 | Concurrent edits in two apps produce declared merge or explicit conflict, without silent overwrite | Stale token rejected; complete original/local/incoming bodies retained |
| A19 | Offline edits + reconnect/retry/replay converge without duplicate logical docs or lost data | Failure points before dispatch, after commit before ACK, after ACK before checkpoint |
| A20 | Kill/relaunch after save and after draft change gives documented durable result | Real new process; no in-memory-only acceptance |
| A21 | Cancel/switch account/close editor during async read/write honors fencing, drain and late completion | No late mutation into another account/document; unknown dispatch remains reconcilable |
| A22 | Existing local annotation opens/edits normally and CloudKit pending/history/ckRecordId stay valid | Original local/no-link path and original production mechanisms retained |
| A23 | Explicit enrollment into shared store is idempotent/reversible; unlink does not delete content/history | Stable mapping + original snapshot; rollback restores authority without duplicate writer |
| A24 | Existing encrypted Pinkha documents retain original encrypted route and keys; managed mode isolated | Plaintext only in explicit synthetic managed store; no global flag change |
| A25 | Another account/Space cannot read/write/link/replay attachment or document handles | Original auth/ACL/session checks; real outsider flow |
| A26 | Unlink/relink or consent change during editor operation cannot restore old consent | Existing D consent identity/generation guards plus new adapter boundary |
| A27 | Legacy annotations, IDs, existing Anytype links and revision history survive adapter introduction | Focus on changed current ledger/schema dependency, reuse unchanged migration parts |
| A28 | Attachment corruption/incorrect size/hash, revoke, stale token and partial upload cannot produce accepted broken content | Existing native assets journal/CAS/readback receipts reused where identical |
| A29 | NotesSyncKit import/update uses the same destination document and preserves source identity/checkpoint/ACK | PRO-01 supplies exact core tests; PRO-03 tests only new cross-app adapter boundary |
| A30 | Linked note list from Otzaria reflects shared edits/deletions/unlinks under original taxonomy | Rich annotation remains annotation; promotion explicit; highlights do not spawn docs |
| A31 | Large note/document collections preserve responsiveness and bounded resource use on actual product | Reuse Notebook10k ba65 receipt only for unchanged Store; measure new interactions |
| A32 | Supported iPad/iPhone/macOS candidates build and run original views; unsupported platform is explicit | Original support matrix, no UIKit owner presented as working macOS by assumption |
| A33 | Physical iPad/iPhone background/lock, actual Notes/Shortcuts/ActivityKit and file-provider gates | NOT_RUN_DEVICE if inaccessible; simulator cannot close these |
| A34 | Signed candidate per app matches tested product inputs, ASC processing and group availability verified | Upload COMPLETE is not enough; VALID and group availability checked separately |

## Valid historical evidence to reuse

| Area | Exact receipt/source | Reuse limit |
|---|---|---|
| Notebook normal release | 1e6abbfbd22de34eef7d9ee634ec7a50000662ba;1.5.2/2026120102;ASCf214c95f-b344-4bb9-9b1d-703903d35902 | Existing normal release only; does not qualify new shared/editor candidate |
| Notebook Store | ba65eb1d51d69a41a84e3a262834998d47ec7b8b;26 tests; subsequent10k receipt on Mac | Core Store inputs must remain identical; current user confirms completion but root must read final receipt |
| Notebook rich/recovery | cc3d9d6c77da167db7f714d7e9309d297c935f35;49 component/editor tests,3 renderer screenshots | Source/dependency equality before reuse; no full apps/network credit |
| P1 Swift/native | Pinkhac94c5db54b8582e91c681d555d23ba899fbb2921;Notebook654bf64cb9817db6240128b0b4a9039f8bf3f3f0;nativeassetsfe2c7b8f8260df70af170dd1842938dda761e444 | Full mounted apps, identity, macOS and migration still open |
| P1 network | ec3aba187f608173c201fe7fc2bbbad41541a2c6;2SDKpeers+outsider | Real SDK network evidence, not3-app UI |
| P1 simulator runtime | ZIP101242437B,hasha3f0b8de79ee1a0bea25b3f5a9ff9dc829ab5541c5769eb043d356be6573b617;ABI/190MachO/singleGo | Reuse when native pin/platform matches; archive upload initially failed |
| Otzaria annotation sync | Producte6a4ea10→6527b9b1;111fresh+16reused component cases;two reopen processes | Does not qualify live CloudKit/account/native editor/fullapp/current migration |
| Otzaria consent | c765dfac3d036a6d7a60fa3c1b7c14ba4eb7ab8c;15original+7consent pass | Preserve original bodies/schema/CAS; test changed adapter path only |
| Otzaria5000 | c15e148e app/SDKe11353a4;8bcf64b8 editor reopens | Current ledger changed substantially; exact changed-boundary acceptance required |

## Single test-owner receipt

Each shared run record should contain owner PRO-03 (or one explicitly delegated subowner), gate IDs, code and dependency SHAs, product artifact hashes, toolchain/platform, exact command/selectors, start/end/exit status, assertions/counts, log/xcresult/screenshots hashes, failing attempts, and reuse rationale. Do not launch a second process for an already-running gate. Repeated tests require a changed input, a documented defect fix or a concrete remaining risk.

## Release criteria and explicit non-completion

Prepare complete candidates for all available platforms and archive SDK/code/evidence. An unavailable physical device does not halt source work or simulator acceptance, but A33 stays open. Experimental managed storage stays isolated until its full acceptance plus appropriate transition approval; editor choice never migrates old data implicitly. If required SDK/editor handoff or signing linkage is genuinely pending, report the exact gate and continue unaffected work rather than pretending the product shipped.

## Suggested immediate Asana coordination message

PRO-03 has taken the user-authorized three-app integration/release role for this operation. Existing source worktrees and system-integration owners remain protected. Request exact current SHA/worktree/lease, active process IDs, and next delivery packet from each route; mark the shared contract author as PRO-02 and Notebook editor/NotesSyncKit author as PRO-01. PRO-03 owns Otzaria adapter/host/source links and the single new cross-app acceptance run. No completion is inferred from component receipts; existing release and isolated experiment states remain separate.

