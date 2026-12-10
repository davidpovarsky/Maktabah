# Preserve backend session selection and mode

Task: **1219848601160933**. Product base: `e74e734f08ef5f8bb83acbf69c2c8afafbfe4035`. Frozen controls: `2e931ca25c438ec7459600383f8d00d23fcc8852`. Product correction: `e90a2b97053eb0c92e825f3341450148c28b5950`.

## Observed defect and original path

The current iOS navigation manager is registered as an original backend-switch participant. Its prepare method decoded and repaired the incoming session, resolved every incoming book and retained them. However, the original adapter always set `targetActiveTabId` to the first staged tab. It did not retain the incoming session's saved mode. The original publication method then selected that first tab and immediately emitted a session save. An A → B → A trip therefore lost a saved second-tab selection; the incorrect target selection and mode also reached the outgoing target snapshot on the return trip.

Ordinary startup restoration already reads the saved active tab and mode. This correction is restricted to the original backend-switch path.

## Product correction

Exactly two files change, with **16 added lines and one replaced line**:

- `Source/ChavrusaText/Navigation/BackendNavigationAdapter.swift` accepts an optional, nonescaping selection callback. It reads that metadata only after the existing incoming validator returns successfully. Callers that omit the callback retain the original first-tab fallback.
- `Source/UI/iOS/Managers/iOSNavigationManager.swift` captures the existing sanitized session only after all books resolve. It forwards its active tab and numeric mode through the already existing `PreparedBackendTransition` fields. The existing string field carries the numeric mode without changing its public type. Publication validates it using the actual `AppMode` initializer, falls back to Viewer for an unknown numeric mode, and applies it only inside the successful publication branches before the selected book is assigned.

The prepared payload, coordinator, cancellation, snapshot rollback, source identity, current reader, original selected-book/mode setters and their native routing hooks are retained. The callback has no persistence or UI effects. A destination with no saved snapshot retains the former behavior; a valid empty saved session restores its explicit mode.

## Actual paired component execution

| Measurement | Original baseline | Corrected candidate |
|---|---:|---:|
| Frozen scenarios | 14 | 14 |
| Assertions executed | 383 | 383 |
| Passing assertions | 342 | 383 |
| Failing assertions | 41 | 0 |
| Compile return code | 0 | 0 |
| Scenario return codes | seven 1, seven 0 | fourteen 0 |
| Setup errors | 0 | 0 |
| Supervisor return code | 1 | 0 |
| Peak child RSS | 228,792 KiB | 232,632 KiB |

Both runs used the retained Linux Swift 6.4.3 toolchain, Swift 6 mode, one CPU, the same unmodified driver, boundary template and runner. Actual supervisors were `job_01362902be01` and `job_182aeb94ae23`. All owned compiler/runtime process groups were drained. No original accepted suite was replayed.

The 41 baseline failures are selection/mode assertions and their emitted/persisted session consequences. All unchanged failure controls passed in both runs: late resolution of the second book, failure of a second or third participant, cancellation before publication, and failure after a real snapshot flush followed by exact file/cache rollback. Other controls cover both round-trip directions and Embedded IDs, absent/stale active IDs, a valid empty session, an invalid mode, a clean destination, and compatibility with an omitted callback.

## Exact evidence and limits

Sixteen complete source inputs are retained and joined to their actual Git commits. Fourteen original production files are compiled; twelve compilation units are byte-identical and two have exact reversible singleton-constructor substitutions for isolated roots/defaults. The complete original session DTO/repair, book model, adapter, coordinator, file rollback, neutral types and codecs remain present. Eight complete original navigation methods plus the original `ReaderTab` and `activeTab` declarations are projected verbatim. The original text-normalization helper is also retained verbatim.

Provider catalog/transport, UIKit/ReaderViewModel state, search notifications and the global iOS persistence output are explicit receivers. The global iOS manager receives and records the actual emitted session DTO; that endpoint does not claim to execute its separate persistence implementation. Backend adapter snapshot files, rollback and the isolated UserDefaults suite are real. The Linux coordinator uses its original injected snapshot owner; the UIKit-only target-catalog preflight is not compiled. Original iOS-only `AppMode.annotations/history` cases are not available on Linux.

The source check reconstructs each projected input and joins original/compiled hashes, actual binaries, numeric return codes, raw stdout and every nested runtime result. There are 378 cross-run literal expected strings and five per-process object-identity assertions. The first verification attempt incorrectly expected process addresses to match across executions. That verification-only failure and the diagnostic are retained; the final receipt requires two distinct identities retained within each run. No test, assertion or runtime was changed or repeated.

**This qualifies the bounded original Linux component.** Apple compilation, native scene/observer behavior, actual provider catalogs, iPad/iPhone UI, multi-window app interaction and physical-device acceptance remain open. The broad BATCH task is not closed.

## Retained packet

- `PAIR.json`: SHA-256 `ffadc2d73898a243ddd36b97f36aacb4a5bb927edad1014793c63bc9f0e40a87`.
- Baseline result: `2ca9a21aeb8d68f38b4215f549326131a09faeb164ed60b3ab2ac00416478c22`.
- Candidate result: `248bebe81a37e5ebf9d661a10ab713f91b9ac74d9eadbfb3b3d6e7db1215127d`.
- `backend-selection-e90a2b97-original-pair.tar.gz`: 1,746,273 bytes, SHA-256 `4618d57c96e819d2236cc16c5119faa3aae852f59208c609bfc8ba2defa5c41f`.
- The archive contains **228 independently enumerated payload files plus the inventory** (229 tar files). All payload bytes, sizes and modes were read back and verified.
- Closed original receipts remain at `/mnt/development/projects/otz-core-reader-study-04cf8e1a/backend-selection-controls-20261210`; both compiler module caches remain locally retained outside the closed packet.

Encrypted archive custody is tracked separately; this packet does not claim a remote encrypted copy before an actual verified upload/restore.

## Encrypted custody

The original 1,746,273-byte packet (SHA256 `4618d57c96e819d2236cc16c5119faa3aae852f59208c609bfc8ba2defa5c41f`) was put to the existing encrypted archive and restored into a fresh file on Mac1 at 17:31:55 UTC on 10 December 2026. Both original helper operations returned zero; source and restore hashes agree and their inodes differ. `CUSTODY.json` identifies the remote object. `custody-mac1-20261210` retains all 27 original small logs/receipts, their exact byte inventory, the terminal job result, the original quota failure, and the directory-only subpath correction. No original was deleted. This custody step executed no compiler or product tests. The separately retained APFS probe is filesystem capacity evidence only.
