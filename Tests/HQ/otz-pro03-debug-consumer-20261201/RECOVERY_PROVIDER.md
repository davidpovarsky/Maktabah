# Original MiniApps current-product intake and separate recovery case

This tranche follows immutable Debug correction `46e0b6cc370e338ce88b2422ffade1dbb87a9834` and implements the reviewed proposal with SHA-256 `161a4586e17a8e10cc9441011bf1a3619bd4702c577759978d767662ea579eb2`. It changes CI orchestration and evidence collection only. It does not change product code, the existing recovery XCTest, any SDK, producer, lockfile, project, signature or source-admission pin.

## Current source and actual exported products

The original successful build report binds exactly `Source`, `Vendor` and `Maktabah.xcodeproj`. The original product exporter separately binds `Maktabah-iOSUITests` in `native-products-manifest.json.ui_test_tree`. The former current-runner comparison tried to find that fourth tree in the three-tree build report and rejected a legitimate current build.

The optional `run_original_functions(driver, current_source=..., recovery=...)` intake now consumes the original exporter after its single ordinary export. It verifies the actual build receipt, original three product trees, separately committed UI tree, Xcode/Swift/SDK identities, generated project/workspace, embedded miniTest10 profile, all exported product bytes/modes/links, binary identities and original archive hash. It calls the unchanged `runtime27_release_handoff.original_xctestrun` guard for the unfiltered original UI target and relocatable app/runner paths. It never adds a fourth build tree, alters the original build receipt, exports a second time or invokes a build.

The preexisting current-runner entry point and default function calls retain their previous behavior. Only the explicit bounded Debug wrapper supplies the new intake. Its existing source, actual runtime, original Debug job admission, signature, host policy, pre/post ownership and product guards remain in force.

## Fixed separate iPad recovery mode

The new explicit operation is:

```text
python3 Scripts/CI/runtime27-debug-consumer.py miniapps-recovery \
  --debug-admission <original committed, currently admitted Debug selector> \
  --miniapps-inputs <original committed, currently admitted MiniApps producer selector>
```

The bracketed values are prerequisites, not new inputs supplied by this change. Root must admit the actual integration candidate and original SDK/producer before dispatch. The wrapper requires an already built current original app, UI runner and xctestrun; it performs no additional app or producer build. Retain each prior attempt's evidence before using the original fixed output locations for a new attempt.

The sole selector is `MiniAppsAnnotationAcceptanceTests/testPendingTextStudioResultResumesAfterOriginalAnnotationFolderReturns`, on the original `11-reader` iPad group. The internal driver modes `recovery-prepare`, `recovery-run`, `recovery-matrix` and `recovery-collect` support the same original subprocess chain. The three existing MiniApps selectors, iPad/iPhone assignments, original eight callbacks, five durable text/rich receipts, file acceptance, phone picker, image audits, zero-skip verifier and cleanup continue in the default mode.

`ActualMiniAppsProducer` still restores and launches the admitted original producer and runs both original image-origin observers. In recovery mode it forwards the source data container already resolved by the original matrix, validates its Apple container metadata and original miniTest10 corpus, and does not stage the unrelated File Workshop. The unchanged XCTest uses actual Settings → Files folder selection, original migration, original TextStudio, actual foreground transitions and the original bridge.

## Evidence required before recovery can pass

| Evidence | Required relationship |
| --- | --- |
| Matrix and xcresult | Exactly the declared recovery method, one actual iPad execution, zero failures/skips/not-run, original OS/runtime checks and successful owned cleanup. |
| Source container | Same original matrix-observed path and Apple bundle metadata before and after the case. |
| Actual bridge | Exactly one new request, all previous request names retained, original TextStudio annotation/insert owner, actual successful result, final acknowledgement and matching request/result identity. |
| Original A/B folders | Both are the case's isolated UUID folders within that actual app's Documents directory. The original database moves back to A; the foreign B database is absent. |
| Wrong-library attachment | Exact selected-case/device proof of unchanged note, zero result receipts and no acknowledgement while B is current. |
| SQLite | A real `mode=ro` transaction queries the original tables; exactly one request receipt, same annotation UUID and source anchors, saved result JSON equal to the actual bridge result, exact UTF-16 insertion. No app database writes are performed by the collector. |
| Repeated foreground attachment | Both original positive attachments equal that actual durable row, with the same saved result and exactly one receipt. |
| Process and native images | Three actual case process markers and named screenshots, all with the same consumer PID; the PID must be covered by the original consumer's observed UI image audit. Both original app image audits must pass. |
| Corpus and custody | Original corpus hash and installation unchanged; byte-bound original source/product intake, raw bridge record, SQLite observation, exported attachments, export process/logs and complete selected xcresult inventory. |

Capture happens before the original owned simulator cleanup. The collector retains the real wire bytes and read-only row observation in its own evidence, and later checks custody after cleanup; it does not require deleted simulator directories to remain available. Export failures and timeouts remain incomplete with their command, exit/error and stdout/stderr hashes retained. No synthetic bridge result, app-data write, standalone UI or replacement engine is introduced.

Recovery writes `build/artifacts/miniapps-native/recovery-result.json` and `recovery-wire-evidence.json`. Default acceptance continues to write the original `result.json`, `native-wire-evidence.json` and phone evidence. Recovery cannot grant the original three-case MiniApps cohort, Native116, Study22, Release or physical-device acceptance.

## Verification and remaining native work

Google Cloud on 2026-12-01 at 22:54 UTC: **33 new portable controls passed** and **9 affected original current-runner controls passed**. The new controls use explicitly synthetic files/products/xcresult attachment manifests to exercise actual original product inventory and xctestrun guards, real read-only SQLite queries and the new refusal/custody predicates. Their external attachment-export invocation is a test double. These results are source/control evidence only: **0 Apple tools and 0 native cases executed**.

`RECOVERY_CONTROLS.json` records exact source hashes, commands, receipts, logs and the bounded default-source preservation check. The previous 46e SDK correction evidence remains unchanged.

The next native attempt still requires root's current candidate/source metadata rebind, genuine original Debug admission and signature verification, admitted original producer assets and source-equivalence proof, a matching original app/runner/xctestrun, and the coordinated Apple runner. Actual Settings/Files accessibility and migration timing, TextStudio foreground behavior, process continuity, image loading, recovery UI and final durable acknowledgement remain untested on the current app until that attempt. Physical devices remain untested by this simulator route.
