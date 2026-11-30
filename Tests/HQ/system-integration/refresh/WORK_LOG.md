# Cross-process original user-data refresh

## Scope and source

Task owner: `/root/apple_surface_research`. Isolated branch
`codex/system-user-data-refresh-20261130`, based on
`aadff277ad3f01cfc66778ba4919bd926fea4907`. The runtime acceptance branch
remains unchanged at `4df21771b3a5c9d59565b1cbb0742d784b2b6862`.

Upstream HEAD was checked live before editing:
`4203de5fd77beb119e5826e039be1a61325f7be0`,
merge base `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
The isolated tree was clean before edits.

## Concrete defect and design

The original App-level scene phase can remain active while another iPad app
hosts the Share extension or a background intent commits user data. The existing
activation reload then does not run. Original annotations cache rows/tags and
publish process-local Combine events; original favorites reread their atomic
JSON file only when asked. A content-free Darwin notification now asks the
containing app to reload those same owners after a successful durable write.

The transport uses public `notify_post`, `notify_register_dispatch` and
`notify_cancel`. It carries no payload. The app subscribes after normal storage
setup and retains one observation for its lifetime. A fixed 100 ms window
coalesces bursts without postponing refresh indefinitely. Weak callbacks,
registration identity and task cancellation prevent callbacks after retirement.
The existing activation reload remains and retries failed registration.

Both original note insertion and original favorite persistence must return
success before publication. Notification failure cannot throw or change the
committed receipt. Replayed durable requests may also invalidate caches safely.

## Original owners retained

- `AnnotationStore.shared.reloadAfterExternalChanges()` clears the original
  caches and emits the existing `.treeInvalidated` event.
- `HistoryViewModel.shared.reloadFromDatabase()` reloads the original history
  and its `loadBooksData()` reads `QualifiedLocatorStore.entriesWithObservation()`;
  the original source/revision checks still control publication.
- `CloudKitSyncManager.shared.retryAllPendingOperations()` honors
  `AppConfig.useICloud` and coalesces pending work. The original annotation
  repository queues its upload inside the original SQLite transaction. The new
  observer only wakes that owner; it creates no CloudKit records or transport.

## Ownership matrix recorded before application edits

| Path | Classification and origin | Necessary edit | Alternative and validation |
| --- | --- | --- | --- |
| `Source/ChavrusaText/SystemIntegration/Writes/Refresh/SharedUserDataChangeSignal.swift` | New downstream module | Content-free public Darwin signal, bounded coalescing and lifetime | No new database or polling; actual SDK and two-process controls |
| `Source/ChavrusaText/SystemIntegration/Writes/Refresh/MaktabahSharedUserDataObserver.swift` | New downstream composition | Call the three existing original owners | Keeps custom behavior outside original store/UI implementations |
| `Source/ChavrusaText/SystemIntegration/Writes/Integration/MaktabahBackgroundUserDataService.swift` | Existing downstream module | Publish only after successful original commit | One shared mutation port covers both Share and intents; no store bypass |
| `Source/UI/iOS/MaktabahApp.swift` | Shared integration seam, upstream-owned path at pinned upstream | Two idempotent `start()` calls after successful setup and at activation | A lifecycle hook is necessary to retain an app observer; existing activation reload is unchanged |
| `Tests/HQ/system-integration/refresh/**` | New downstream focused tests/documentation | Actual Darwin delivery, burst/lifetime and original store reload controls | Clearly separated from native app UI, CloudKit network and hosted extension acceptance |

Root retains PBX/target manifest ownership. The shared signal belongs in the app
and native mutation targets. The original-owner observer belongs only in the
app. No localization keys or UI are added. Removing the two app hooks and the
post-commit signal restores the previous activation-only behavior without a
schema or data rollback.

## Evidence boundaries

The focused gate will compile the actual new transport with the installed Apple
SDK and run two separate real macOS processes against owned temporary files.
It must demonstrate original note-cache/tag invalidation, original favorite
reload, bounded notification bursts and observation cancellation/deallocation.
The exact original Foundation/SQLite owners are used with explicit unexercised
UI/CloudKit boundaries. A separate app/extension native runtime journey remains
required for a visible already-active iPad window and actual CloudKit delivery.
No such journey is claimed by a component or SDK pass.

## Primary API references

- https://developer.apple.com/documentation/darwinnotify/notify_register_dispatch(_:_:_:_:)
- https://developer.apple.com/documentation/darwinnotify/notify_cancel(_:)
- https://developer.apple.com/documentation/darwinnotify/darwin-notification-api
- https://developer.apple.com/documentation/swiftui/scenephase

Installed `iPhoneOS27.0.sdk/usr/include/notify.h` declares dispatch registration
available from iOS 3.2 and macOS 10.6. The callback is submitted to its specified
queue and registration cancellation releases its resources. Darwin delivery is
a best-effort invalidation hint, not a durable queue or proof of source identity.

The installed SDK exports this header through the public `notify` Clang module
(`usr/include/notify.modulemap`), so Swift uses `import notify`. No bridge header,
private symbol, dynamic invocation or SDK availability suppression is required.

## Reproduction

Use the authorized Mac and the previously source-admitted original ActionCore
build already used by the original note transaction acceptance. The new runner
records the exact reused module/object hashes and starts no package/app build:

```sh
python3 Tests/HQ/system-integration/refresh/run_refresh.py \
  --core-build /absolute/existing/ActionCore/build \
  --output /absolute/owned/refresh-evidence
```

The runner uses the installed iOS Simulator SDK for extension-safe typechecking,
then compiles the complete original store/cache owners for a small macOS
executable. Six groups execute separate child processes, original SQLite/WAL
transactions and original atomic favorite persistence. Fixture locations and
notification names are unique; no production App Group or user data is opened.
The inherited corpus/display/environment boundaries and the new unexercised
recent-color/CloudKit-import declarations are explicit. The app-only history
view model and CloudKit network owner are not substituted or exercised by this
component runner; their real integration calls remain part of native admission.
