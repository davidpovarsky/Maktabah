# Notebook3130 — original UIKit SDK acceptance

**Accepted scope:** the original Notebook SDK at `3130f9acb75985f906a9e5a495938e96f7527c5c`, with the original UIKit test host from `b8b10bafcfd68a5f8003a26c9d2c1fad9fd8cb96`, passed strict package resolution, build-for-testing and exactly three native UIKit tests on 13 December 2026.

This receipt qualifies that SDK/host cohort. Otzaria consumer `9ce086e970e736b5293b5afefa167d4ad23f677a`, the full application, shared writer/receipt authority, physical devices and TestFlight remain open.

| Gate | Actual result |
|---|---|
| SOURCE | PASS — 435 exact source inputs, 8,866,012 bytes; source manifest and inputs unchanged |
| BUILD | PASS — original `build-for-testing`, four signature checks and framework resources |
| NATIVE | PASS — the three selectors below, each started and passed exactly once; zero failures, skips or unexpected cases |
| Otzaria consumer / full application | NOT_RUN |
| PHYSICAL device | NOT_RUN |
| TestFlight | NOT_RUN |

## Source and execution identity

- SDK: [3130f9acb75985f906a9e5a495938e96f7527c5c](https://github.com/davidpovarsky/notebook-hebrew/commit/3130f9acb75985f906a9e5a495938e96f7527c5c).
- Original iOS host/harness: [b8b10bafcfd68a5f8003a26c9d2c1fad9fd8cb96](https://github.com/davidpovarsky/notebook-hebrew/commit/b8b10bafcfd68a5f8003a26c9d2c1fad9fd8cb96). The harness source is recorded separately because it is not part of the SDK commit.
- Source manifest: `SOURCE-MANIFEST-RICH3.json`, SHA-256 `1a4d9fe24507e51b609e8a0e0ce904de852358e8e021fd7b775a62598c3e65ee`.
- Environment: Xcode 27.0 / 27A266a; arm64; iOS 27.0 Simulator / 24A434; iPad Air 11-inch (M3).
- Simulator: `60DB8DCB-EB9F-486D-AEFE-15E170806186`.
- Coordinator: Maya, `conv-6302672b71f846e3b4fe23d66b29d1e9`; root reporter `agent-65fd71f2fada479eba99a2d312831a30`.
- Execution root: `/Users/m1/builds/otz-maya-v2-6302672b/notebook3130-ios01`.
- Build products: `/Users/m1/caches/managed/derived/91834fed9472cab9a048308a/Build/Products`.

The original runner was rebound to the exact source and managed workspace. The recorded binding review preserves original selectors and all other bytes; it does not itself claim execution. Execution is established by the phase receipts below.

`native-uikit3/CONTRACT.json` is the immutable **prelaunch** binding record: `SOURCE_BOUND_NOT_LAUNCHED` and `nativeAcceptanceFor3130: NOT_RUN` describe its creation time, not the current acceptance result. `reference/CONTRACT-original.json` preserves the earlier `49242d1e…` contract. Neither historical record was rewritten; the later RESULT, exact-case and root-closure receipts establish the current SDK acceptance.

## Actual phases

Times below are UTC from the original receipts; local Asia/Hebron time is UTC+02:00.

| Phase | Started | Receipt ended | Result |
|---|---|---|---|
| Resolve | 03:56:46.403 | 03:56:54.964 | `PASS_STRICT_GRAPH`, exit 0 |
| Build | 03:58:20.148 | 04:00:30.218 | `PASS_BFT_SIGNATURES_RESOURCES`, exit 0; build command 128.548 s |
| UIKit tests | 04:03:16.680 | 04:05:25.267 | 3/3 passed, exit 0; includes owned simulator shutdown |

The unchanged xctestrun descriptor is `511d9646acc26a29f5435ef3eb4fba0db622a6eac839e1b8a7be0de1adac01d5`. The build recorded four signature checks, verified framework resources and an unchanged app manifest.

Exactly these `EditorSDKUIKitHostIdentityTests` methods ran:

1. `testSameTextUIKitReloadInvalidatesExportReceiptWithoutDiscardingEitherDraft`
2. `testSerializedPublicationRollbackKeepsMountedUIKitDraftSelectionAndUndoRedo`
3. `testSerializedRichDraftMountsWithExactBytesSelectionAndIndependentUIKitUndo`

`EXACT3-QUALIFICATION.json` and the independent xcresult summary agree on three passes, zero failures, zero skips and no unexpected tests. Earlier accepted suites are not added to this count.

## Receipts and closure

Captured JSON receipts are in the companion `maya-v2-evidence/observed` tree. Phase paths below are relative to its `notebook3130-ios01` directory; `retained/ARCHIVE-RESTORE-RECEIPT.json` is relative to `observed` itself. The Mac execution root retains the original result bundles and logs.

| Receipt | SHA-256 |
|---|---|
| `native-uikit3-resolve-01/RESULT.json` | `07810cc225c4790692459fb8403ded49cee473ada13a27557f4d34c15b884ca0` |
| `native-uikit3-build-01/RESULT.json` | `5654a00cb3132f7c5ba50712f9f491532d492626c3e4495f556127bbb5e41b0e` |
| `native-uikit3-test-01/RESULT.json` | `4f464af4f68044c754a0b2e00a113e7e52e10789899f0d18331fca8c92960ba9` |
| `native-uikit3-test-01/EXACT3-QUALIFICATION.json` | `754a7dc6d17622cfea3d556f4b2d7d0f9b6bff171da89bbc98b68cebb699c4c2` |
| `native-uikit3-test-01/PHYSICAL-CLOSURE.json` | `14b7d5c64ea140ac3399a9795661199f33e5a4ce80e2630dad35aa3cead58164` |
| `retained/ARCHIVE-RESTORE-RECEIPT.json` | `ef9fe2541bc8882356bf3a609d38bda80fc6936376d584c527157d2045f88a3f` |

All three root closure receipts record the original processes absent, the native-operation lock reacquired, no matching workspace processes and all 435 source entries unchanged. Final test closure at **04:06:42.408 UTC** records all six phase children absent, the runner absent and the owned simulator **Shutdown**. The runner's initial “awaiting root physical closure” status is resolved by this later receipt.

“PHYSICAL-CLOSURE” means process/device-resource closure. It is not physical-device product acceptance.

## Preserved products and raw evidence

The actual archive/restore receipt at **04:10:29.856 UTC** records successful creation and restoration, an exact restored app manifest and deep strict signature verification. Both archives remain at:

`/Users/m1/builds/otz-maya-v2-6302672b/retained`

| Archive | Exact bytes | SHA-256 |
|---|---:|---|
| `Notebook3130_UIKit_Products_6302672b.zip` | 79,197,324 | `43321fcf662d6f7352431ece26f9ea617d1cd3fe516bed1df00aa54f5a222d33` |
| `Otzaria_Maya_V2_Apple_Evidence_6302672b.tar.gz` | 605,400 | `92cb6ae0958b8119e24be0ca7df7d489ed31c466feee6a47dfc78fbf174101f5` |

Restored app manifest: `7a3ddd021504449b37cfa7fd0faf10a8270541ec787e58e86acaf4747954de9d`.

The receipt explicitly records **NOT_UPLOADED**: shared Google quota and HF permission blockers remain. Maya also reported that full download returned HTTP 403. This handoff contains captured JSON receipts; it does not claim a full raw/product download or a raw archive in ChatGPT Library. The verified Mac originals remain the custody source.

## Remaining acceptance

The Otzaria `9ce086e…` consumer requires the original `AnytypeOriginalEditor` module and original AnnotationStore, SQLite, CloudKit and StudyWorkspace services. A host linking only NotebookKit would skip the guarded consumer and cannot qualify it. No consumer guard was weakened, live application pin changed, shared writer enabled, full app built or TestFlight upload performed by these phases.

Original task: [UD-G4 — three editors and draft retention](https://app.asana.com/0/0/1221057624104943/f). Build receipt: `1221443317871021`; native receipt: `1221442986352614`. Eitan/Codex retain final application integration and release. This is a bounded SDK acceptance handoff; the project remains open.

