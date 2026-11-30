# R6 source ownership and implementation scope

Recorded before product edits on 2026-11-30.

- Task: original Hanlin bounded passage response, compact extension presentation, and read-only result snippets.
- Base: `b83924d8b7e59eb35e400f58e8e15a3e218cc8ba`.
- Isolated branch: `codex/system-stage6-20261130`.
- Worktree: `C:\Users\DAVID\Code\Maktabah-system-stage6-20261130`.
- Live maintained upstream HEAD: `4203de5fd77beb119e5826e039be1a61325f7be0`, verified with `git ls-remote upstream HEAD` immediately before worktree creation.
- Merge base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
- Clean initial worktree; only 343,062 bytes hydrated. No Vendor, archives or generated projects hydrated.
- Original SDK source inspected read-only: HanlinSDK `9bcdecfc829d446a773a78b249e894e204b1bcaa`.

| Path / owner | Classification and origin | Necessary delta | Alternative / verification |
| --- | --- | --- | --- |
| `Source/ChavrusaText/SystemIntegration/Hanlin/**` | New downstream adapter | Explicit original namespace configuration, bounded original SDK request, intent and compact UI composition | Reuse `HanlinCompactAgentConfigStore`, `HanlinKeychainCredentialStore`, `HanlinAISDKAgentEngine`, original content service and original UI; no additional engine or persistence schema |
| `Source/ChavrusaText/SystemIntegration/Snippets/**` | New downstream system presentation | Render only retained completed answer parameters | No inference in snippet re-evaluation; useful text result remains available |
| `HanlinHostAdapter/OtzariaHanlinChatSession.swift` | Downstream; added in `e75f88b9b03e3ec3835f618e2f43539f6f0b3f67`; base blob `e9513d8443a221e5d485c4dbcbda6b85465e710d`; absent upstream | Default-off opt-in from actual native request, original issued namespace, explicit disable | Existing transient configuration and read-consent lifecycle remain default |
| `HanlinHostAdapter/OtzariaHanlinChatView.swift` | Downstream; same origin; base blob `445678e30bec6c829575421be83b344b9c70f2fa`; absent upstream | Plain-language opt-in and disable inside original form | Original secure field, connection action, composer and renderer remain |
| `HanlinHostAdapter/OtzariaHanlinModelConnectionPolicy.swift` | New downstream extraction from original session | Move original endpoint/model/key validator unchanged; retain original session forwarding API | Shared validation without compiling the full scene-bound chat in an extension |
| `SystemIntegration/Share/UI/MaktabahCompactShareView.swift` | Downstream; added in `7a3f04d34907a2c14f5332260a79711f63bdefdc`; base blob `61b80cc196298630bab571ee73edd2ff323f21f7`; absent upstream | One source-bound action/presentation hook | Existing original reader/selection and source toolbar preserved |
| `SystemIntegration/Common/SystemIntegration.xcstrings` | Shared downstream localization owner; added in `ed46fc1fc1312fa13b61183d05f7e78ec17e9aea`; base blob `46591892ca2718b822ca21f6d85868fde893e671`; absent upstream | Add R6 en/he/ar/id labels only | Preserve all existing values and sole AppShortcuts catalog; no eleventh automatic shortcut |
| `Tests/HQ/system-integration/hanlin/**` | New downstream qualification/proposal | Source-bound checks and concrete target/acceptance proposal | No native/model claim from source controls |

All shortened product paths in this table are relative to `Source/ChavrusaText`.

## Boundaries

Root retains canonical R1-R5, project generation, target/package memberships, entitlements, signing and phase gates. A separate proposal describes R6 additions; the four-target set alone cannot distinguish R5 from R6. No SDK source, package lock, dependency version, shared engine, annotation store or production provider is replaced. No model request, credential write, native compiler, simulator, provisioning operation or external publication is part of source preparation.

Actual native and OS acceptance remains `NOT_RUN` until genuine products and authorized original connection inputs are available. Required observations include completed versus incomplete/limited answers, cancellation reaching original transport, original scope/configuration isolation, three original content backends, Hebrew/RTL, and snippet re-evaluation without another model request.

## Final source preparation

The source proposal contains sixteen new product files, four modified original
downstream files, and the separate original adapter registration patch. The
central catalog adds forty-four keys in en/he/ar/id while preserving all 140
pre-existing entries. The original connection validator is extracted without a
method-body change. No original AppShortcuts definition or catalog is modified.

The lifecycle registry observes each actual `StudyWorkspaceStore` after its
successful `attach`, including the existing phone and iPad paths. It stores
observer lifetime/error state only. Unloaded, failed or uninitialized snapshots
do not revoke configurations; focus, backend changes and window retirement do
not revoke them either. Original DEBUG workspace namespaces have distinct
configuration paths and are excluded from ordinary workspace enumeration.
Failed SDK clears retain a visible error and remain eligible for retry.

Caller completion is independent of retained work: the first result wins, so a
deadline/cancellation can return without awaiting an uncooperative source read.
The same original task is cancelled, and admission remains busy until that
consumer and the original SDK's observed fetch/request/end lifecycle settle.
This is not a join of the SDK's private producer task or proof of peer network
disconnect. The central 25-second product deadline is not an OS execution
guarantee. `LongRunningIntent` is not used.

Source preparation runs no Swift compiler, native target, simulator, model,
Keychain write or provisioning action. The retained API declaration and source
controls establish source contracts only. Genuine SDK compilation, signed
group access, OS dispatch, HTTPS cancellation and UI behavior remain separate
required acceptance.
