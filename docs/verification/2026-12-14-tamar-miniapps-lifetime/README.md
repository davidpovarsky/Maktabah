# MiniApps menu scene and window retirement

The retained MiniApps action could still dispatch after its original scene deactivated or disconnected, or its window resigned key or became hidden. Its existing Reader identity and selection lifetime checks did not record those events. Returning to the same Reader and window therefore left a stale action usable.

The original Coordinator now subscribes the menu's existing `AnnotationLocalEditorLifetime` to those four notifications. Delivery retires the lifetime synchronously through Apple Combine. The existing retirement hook cancels the subscriptions. Capturing a menu without a window or scene returns an already retired lifetime. Capture remains independent of the optional annotation database connection. The original action title, identifier, closure, Reader identity guard, source bytes/range, and `showReader` call remain unchanged.

## Source and ownership

| Path | Classification | Reason |
|---|---|---|
| `Source/UI/iOS/Wrappers/iOSIbarotTextView.swift` | Shared integration seam; existing upstream file with downstream lifecycle hooks | The original Coordinator owns the retained UIAction. A 25-insertion/2-deletion hook binds its lifetime to the original scene/window; no replacement view or navigation engine is introduced. |
| `tools/miniapps-menu-lifetime/*` | Downstream verification | Extracts exact production declarations and verifies them with explicitly documented UIKit dispatch ports. |
| This verification directory | Downstream evidence | Preserves actual results, refusals, source provenance and handoff limits. |

Base: `0783d78a0c8042a1f301558862b6a00c6d875ac2`, original PR138 source. Original wrapper blob: `2057eec16f511bef11d9faf5ac68d54763ede1d4`. Candidate blob: `43b9431fed94d7dcc137a1272c42dc40d2656d9f`; SHA-256: `2904390d2479d7fc2009ed0adf82bbb5ada1511c6bbe4ee55a414124ff74af7b`.

The real upstream main was read at `bismillah-100/Maktabah` commit `4cd8171d38be4260e00472908ff9a989868a5e37`, wrapper blob `273c0d145b1b76b1bd506b61d827c4ed8764d6fe`. That original file has no MiniApps owner. The local repository is shallow, so no merge-base claim is made. Existing upstream/legacy-debt rules and all unrelated source remain preserved. The owner authorized development under DEVELOPMENT-ONLY-V4; Ariel independently read the complete product diff and fixture and accepted the source review before publication. That review was not reported as runtime acceptance.

## Actual focused verification

Mac 2: `b9c3396a-d75c-4700-870e-9cb7387c97ae`, normal UID 501, Xcode 27.0 / 27A266a, Apple Swift 6.4. Successful provider job: `job_53d06b6cae98`, 2026-12-14 00:29:16–00:29:20 UTC.

| Check | Actual result |
|---|---|
| Unmodified PR138 baseline | All four scene/window stale-dispatch defects reproduced |
| Candidate component | 18 passed, 0 failed |
| Full candidate wrapper iOS syntax parse | Exit 0 |
| Swift 6 component compilation | Exit 0, 3.366 seconds; measured maximum RSS 292,257,792 bytes |
| Component execution | Exit 0, 0.151 seconds; measured maximum RSS 8,814,592 bytes |
| Physical process return | Six owned PID/PG identities absent at 00:31:09 and 00:32:26 UTC |

The 18 controls cover irreversible retirement for all four original events, a fresh menu after each event, isolation from other scenes/windows, dispatch with no annotation source, replacement-menu identity, explicit subscription cancellation, old-owner events after replacement, and missing-window/missing-scene captures. Foundation NotificationCenter, Combine and the unchanged Synchronization.Mutex lifetime implementation are real Apple runtime code. UIKit objects/event names, UIAction dispatch, Reader identity and MiniApps presentation entry are explicit ports. The test does not present real UIKit or execute the Hanlin MiniApps catalog.

`prepare.py` checks exact source pins and emits byte hashes for every extracted declaration. It also verifies that the real optional annotation capture still retires the previous menu before MiniApps capture. The small shell supplies that already existing call boundary; it does not compile the entire original menu or simulate AnnotationDB/Share behavior. Both annotation/Share source fields remain nil in this focused fixture. The original lifetime class and relevant capture/action/retirement declarations are copied without substitutions.

The first attempt, `job_912be965fd88`, correctly refused before parse/compile/runtime when current RAM did not fit and an unjoined foreign xcodebuild appeared. Its two toolchain metadata commands, refusal and actual closure are retained. The second attempt used identical inputs and guards after the foreign Niv job's actual terminal and two absent-process observations. No assertion, budget or deadline was relaxed to obtain the result.

## Evidence

- `RESULT.json`: SHA-256 `284c4adb99cd5291a2aa6885529eb42320027a389fbcf3ecc322cffab7bbb828`.
- Prepared input manifest: `ec880b6ae21e81fba46569258962074162fb5a893785fee22335a15ab4bd861a`.
- `raw-proof.tar.gz`: 257,560 bytes; SHA-256 `3d9a6f4c66e4d8dfdab1082f11a97820c2ce35ea45e1e7f7d7d67558b1964009`.
- `PROOF-INDEX.json` binds all 31 source/observation/log/result files in the archive and the retained compiled binary. Transport was reassembled and every indexed file reverified before publication.
- Active/reusable Mac evidence is retained at `/Users/m1/builds/otz-tamar-miniapps-lifetime-d6a5d86b`; its storage pin remains. No future test allocation remains after closure.

## Reproduction

From an authorized checkout, obtain the original baseline with `git show 0783d78a0c8042a1f301558862b6a00c6d875ac2:Source/UI/iOS/Wrappers/iOSIbarotTextView.swift`. Invoke `tools/miniapps-menu-lifetime/prepare.py` with `--baseline`, `--candidate`, `--lifetime` and a new `--output` directory. It refuses mismatched original pins. On an admitted Apple host, invoke the resulting `run.py --inputs <prepared> --output <new owned output>`. The current host/process/capacity join remains necessary; the stored result is not a future allocation. Reuse the accepted result when the bound inputs have not changed.

## Delivery limits and next work

This is source plus focused component acceptance. MiniApps44, Share55, original full-app build/typecheck, native UI, physical device and TestFlight are not qualified by it. The frozen original MiniApps44 candidate `2e73b673` and baseline `d7c032f6`, 154-file graph and 42/2→44 oracle remain unchanged. Its extractor predates the later Share fields: it must not silently receive this current wrapper. Original44 may qualify the prior Reader-identity change separately; any current-source successor needs its own declared source binding and review.

No SDK pin, original editor contract, Share witness, existing oracle or release candidate changed. Codex retains coordinated integration, release builds, signing and TestFlight. The broad MiniApps task and SDK/editor/AI tasks remain open.
