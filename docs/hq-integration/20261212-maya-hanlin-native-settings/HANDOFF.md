# Hanlin Bridge settings in Otzaria's original Settings

## Source delivery

Owner: Maya (מיה), Otzaria PRO-02. Writer: Dana (דנה).
Reporting identity: conv-8d3e0362a1064f41b73523c466f2995d / agent-ff352dbfe55d46f3baaa4c74226610aa / chat-cfc04c2229f5402d8d8733fb3609635b.
Sentinel continuity conversation_ref: conv_e6e02ab44a061cc9a0055ee6. The reporting conversation ID is not asserted to be a native ChatGPT conversation ID.

Base: `61ef2a4e1e7f235116618cf432e9756ec60ccea4`.
Original Hanlin SDK: `284b54803ab9708526cb19afcd5b89f36b72b141`.
Intended isolated branch: `otz/maya-hanlin-native-settings-20261212-8d3e0362`.

This delivery contains four actual consumer source changes and this evidence packet. It is ready for release-owner source intake. **Compilation, native UI acceptance, signing and distribution have not been performed for this delta.** The current release candidate is not advanced by publishing this branch.

## Problem and resulting behavior

The previous host placed the SDK's always-present Bridge settings control above the application and exposed an additional Bridge settings sheet inside chat. The app's original Settings did not own that route.

The app root now uses the original `HanlinBridgeStatusStrip`. Visibility and live-lease expiry remain controlled by the original SDK. Activating its settings action opens the app's existing Settings binding. A Hanlin navigation entry in the original Settings presents the original `HanlinBridgeSettingsView` and its original actions, using the same root scene. The duplicate Bridge toolbar action and parallel Bridge sheet are removed.

The native Settings entry is a navigation destination, without a nested Form. Its identity follows `ObjectIdentifier(scene)`, so a replaced scene does not retain the preceding scene's pending action/error state. The original cleanup error has priority over the unavailable-setup notice. The latter uses normal Hebrew/English user-facing language, without implementation diagnostics.

## Source and ownership boundaries

Exactly these product paths change:

- `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatView.swift`
- `Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinExternalBridgeOwner.swift`
- `Source/Features/Setting/SettingsView.swift`
- `Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingHost.swift`

The source manifest records exact baseline and postimage Git blobs, byte sizes and SHA-256 hashes. The v2 patch SHA-256 is `9b2489d0df59a3564d349ac5e57a74b6071e16e8ce590709ddbfcb07b30b0b6e`.

Scene observation, availability and suspension remain in the root only. The availability task is keyed by both scene identity and foreground state. The same captured scene is used for the strip, environment, tasks and disappearance callback. Settings creates neither a new scene nor a second authority. The original owner retirement, joined cleanup and drain paths are unchanged; suspension is not claimed to be a drain.

The original Settings sheet attachment is inside the content wrapped by `MaktabahNativeRoutingHost`, as verified from the original source. All four files belong to the iOS app. New Settings references are guarded by `#if os(iOS)` in the file shared with Mac targets; none of these files belongs to the five extension Sources phases. The PBX, SDK sources and pins, Core actions, App Intents and Guided Tours are unchanged.

Ariel confirmed no writing overlap with his source-anchor, FTS and Actions intakes (Asana story `1221440647128486`). Eitan and the existing Codex release owner retain final integration, Apple admission and distribution ownership. No source was written to their live checkout.

## Validation actually performed

| Evidence | Result and limit |
| --- | --- |
| Exact four-file baseline / v2 identity | PASS; byte and Git blob checks |
| Patch forward application and reverse restoration | PASS; exact postimages and exact baseline recovery |
| Whitespace check | No errors |
| Yael consumer/UI/target-membership review | SOURCE_CLEAR, v1 story `1221440647048231`, v2 story `1221440754133623` |
| Omer public SDK284 API/lifecycle review | SOURCE_CLEAR, story `1221440525521987` |
| v1 to v2 comparison | Only two setup-notice literals changed; other bytes preserved |
| Live Mac2 before-source observation | Direct hashes of the four files match the baseline; no whole-checkout clean/HEAD claim |
| Original UI test route source scan | Five named files only; no changed Bridge-route literal found |
| Swift parsing / typechecking | NOT_RUN |
| Native HE/EN/accessibility/UI acceptance | NOT_RUN |
| TestFlight | No upload by this delivery |

The Mac2 direct-file observation is `script_job_70b4ff7b5f4f4eccbf3179deab4a858b`. Scoped Git status and HEAD reads timed out and are explicitly not used as proof of branch identity or clean checkout.

A separate Mac1 toolchain/availability metadata call timed out (`hreq_3dbb4f8425524b49`). It did not submit source to a compiler and no compiler was started by that call. No longer-running retry or background parser was launched.

The original workflow trigger audit covers 43 workflows at the base. This isolated `otz/maya-*` branch and these paths do not match their push triggers. No workflow is changed or manually dispatched. Publishing source is not CI or native acceptance.

## Required release-owner continuation

Intake the exact four source postimages into the owner's integrated successor after checking current ownership and overlap. Validate the genuine app on its exact integrated source and original SDK cohort. Native checks must exercise:

- The original Settings navigation and the strip's callback.
- Unavailable, offline and connected states, including cleanup-error precedence.
- Background/foreground, scene replacement and original owner retirement.
- Hebrew, English and accessibility in the original app's current journeys.

The private/current SYS-R6 journey inputs must be assessed by their owner for this route. The five-file source scan is not a complete fixture audit and does not replace those checks. Existing valid tests were not rerun.

## Scope still open

This change moves **External Bridge settings**. It does not claim to move every local assistant management surface. The local chat's tool/MCP selection, connection consent and onboarding retain their original paths.

The current `HanlinAssistantServices.sharedRuntime` facade uses callbacks bound to the live ChatSession. There is no verified root-wide management facade available without a presentation in this consumer. That producer contract remains separate; this delivery does not create a new runtime, permission authority or disconnected settings facade.

Notebook rich-draft consumer preparation is a separate, future-cohort delivery:
[`9ce086e970e736b5293b5afefa167d4ad23f677a`](https://github.com/davidpovarsky/Maktabah/blob/9ce086e970e736b5293b5afefa167d4ad23f677a/docs/hq-integration/20261212-maya-notebook-draft-next/HANDOFF.md).
Its patch is not compatible with current Notebook pin7162 and is not included in these active product changes.

## Evidence files

- `source-manifest.json`: writer's exact four-file identity.
- `native-hanlin-settings.patch`: exact baseline-to-v2 delta.
- `SOURCE-REVIEW.json`: independent reviews and execution limits.
- `v1-to-v2-proof.json` and `v1-to-v2.diff`: two-string refinement only.
- `TEST-ROUTE-SOURCE-AUDIT.json`: bounded original test-source scan.
- `WORKFLOW-PUSH-AUDIT.json`: original workflow trigger audit.

The source task UI-06 and all personal/shared mailboxes remain open. The broader AI/editors/SDK backlog is not declared completed by this source handoff.

