# Original Settings collision continuation

The original Settings model ended `chooseAnnotationsFolder` with `false` as soon as a folder collision appeared. The later keep/overwrite retry retained only its URL, so a successful retry could not resume the original `setICloud(false)` continuation.

The repair retains the optional completion in the existing pending move, leaves it pending while the alert is unresolved, and takes that action before cancelling or retrying it. Original helper success returns `true`; failure, cancellation or no result returns `false`. Taking the pending action first prevents repeated resolution and protects a new action started by a completion. The original URL, resolution, weak captures, alerts, main-queue dispatch, `setICloud`, `refreshPaths` and remaining methods are preserved.

## Executed component pair

| Input | Baseline | Candidate |
| --- | --- | --- |
| Original model SHA-256 | `d6b3e7fb07d68a8fadecd474c428ff4b24673ddfdb377d77ea6f94517bf0f500` | `edaee06185ec277aa981be0f84505f2f7c9398bd1fc0be96b3a0b047af1b1ddc` |
| Actual checks | 461 passed / 69 failed | 530 passed / 0 failed |
| Compile exit | 0 | 0 |
| Strict runner exit | 1 | 0 |
| Compiler/runtime diagnostics | Empty | Empty |

The same 530 unique ordered checks ran in the same 23 fresh-process modes on Mac2, macOS 27.0, Xcode 27.0 (27A266a), Apple Swift 6.4. Only the model changes among nine immutable inputs. Both owned process groups were absent after completion. The original unrelated native/build jobs were preserved.

Controls cover direct successful choice, ordinary failure/cancellation, collision without a URL, both keep/overwrite resolutions and failures, retry cancellation, alert cancellation, nil-completion callers, repeated resolution while a helper is pending, completion reentry starting another collision, disabling cloud after direct/resolved choice, delayed cloud callbacks, and the original enabling/rollback paths.

## Exact execution boundary

The compiler receives the **whole original** `SettingsViewModel.swift`, `StorageError.swift`, and `AppLogger.swift`, plus `Cases.swift` and the rendered `ComponentBoundaries.swift`. No original model body is extracted or replaced. Its original private singleton initializer, Observation macro, MainActor and actual `DispatchQueue.main` completions execute. The one extracted declaration is the original `AppConfig.MigrationResolution` enum, inserted verbatim into the explicitly declared configuration port.

Chooser/configuration/cloud completions, error-alert recording and unrelated metadata are memory-only ports. Their signatures preserve the original callback contracts; successful selection supplies only its resulting metadata. Unused actions fail immediately if invoked. Three unused preference extensions and the alert-title localization symbols are declared compilation boundaries; the original theme Bool read remains unchanged. No preference mutation or persistence acceptance is claimed.

This run does **not** execute a folder dialog, file migration, database operation, CloudKit, mounted Settings UI, navigation/intent owner, App/SDK build or physical device. The strongly held original singleton is used; the weak-owner nil branch is source-reviewed, not tested by retiring an owner. The helper's established once-per-invocation completion contract is retained. Overlapping new chooser requests and a helper incorrectly calling its callback repeatedly are outside this proof. Apple framework binaries are not separately hashed.

## Reproduction and retained evidence

In an isolated copy on a Mac with the original Apple SDK:

```sh
python3 Tests/SettingsCollisionContinuation/run.py --root /absolute/isolated/source --output /absolute/new/result-directory
```

The output must not already exist. The runner snapshots all nine inputs, hashes the actual compiler, uses one compiler job and an isolated module cache, records every compile/runtime stream, validates every structured case/count/exit, and fails for missing cases, setup errors, changed inputs or any failed check.

`Evidence/DARWIN-PAIR.tar.gz` contains 137 indexed raw files plus the index itself (138 entries). Every indexed archive and unpacked file was rehashed. Executable binaries and the module cache remain in the owned Mac workspace; they are excluded from this source/receipt archive. The original failed baseline is preserved. `PAIR-QUALIFICATION.json` records the 18 input snapshots, exact generated declaration and five compiler-input joins, all three changed original units, same-host/toolchain binding and explicit limits.

## Scope and provenance

Base: `dbe965f7048db81ff3aea7448f3da0decdcd2439`. Original maintained upstream `bismillah-100/Maktabah` at `4203de5fd77beb119e5826e039be1a61325f7be0` has the identical baseline model blob `a058564182673e70a7e885dedfd7510c0fbf5ccc`. This is a narrow repair inside the original private pending-action flow; an outside wrapper cannot retain a callback already discarded there without replacing that flow.

Only the existing pending enum, collision assignment and resolver change. The existing SettingsView alert/control routing, SettingsActions, AppConfig, storage, CloudKit implementation and original native selectors remain untouched. Allocation and current-owner reconciliation are recorded in Asana comment 1221164643239035 and `Evidence/SCOPE.json`. Full product/native acceptance remains with the original owners.
