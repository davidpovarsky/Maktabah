# App Shortcuts localization owner repair

## Scope

Source base: `27c4b66d51e27bfa7fbe1b2986cad665917280f3` (R2).
Fresh upstream HEAD: `4203de5fd77beb119e5826e039be1a61325f7be0`; merge base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.

The sole provider has 10 entries in R1, 7 in R2-R4, and 10 in R5. No provider, intent, entity, phrase parameter, execution target, navigation action, or engine behavior changes here.

Apple's current [App Shortcuts HIG](https://developer.apple.com/design/human-interface-guidelines/app-shortcuts) retains a maximum of 10 App Shortcuts. [WWDC25: Get to know App Intents](https://developer.apple.com/videos/play/wwdc2025/244/) requires the application-name token and permits at most one intent parameter in a trigger phrase. The existing provider definitions satisfy those source-level shapes. Generated main-app metadata and actual OS invocation remain unverified.

## Confirmed defects and minimal correction

R2-R5 had two resources named `AppShortcuts.xcstrings` in the actual `Maktabah-iOS` Resources phase. The original catalog under `UIRoutingHost/Integration` remains the sole owner. Its ten original navigation entries, including every locale/state/value, are preserved exactly. The seven background phrases move from the downstream duplicate into this owner without changing their values.

The seven background parameter summaries omitted their localization table and had no corresponding translated keys. They now explicitly use the existing `SystemIntegration` table, with English, Hebrew, Arabic and Indonesian values. Original additional-parameter key paths and intent behavior stay unchanged.

R5 additionally had three write phrase keys and translated values containing literal Swift interpolation syntax instead of the compiled `${applicationName}` placeholder. The separate R5-only follow-up adds their corrected keys/values to the same original owner; R2-R4 must not adopt that follow-up.

## Actual metadata authority

The exact keys below were read from the preserved, genuinely built R5 `MaktabahSystemIntents.appex` metadata at source `6ace315b2d33a640e322146fdf275aefb80d0470`:

`/Users/m1/builds/otzaria-system-integration-20261130/verification/r5-6ace315b2/product-metadata/MaktabahSystemIntents/Metadata.appintents/extract.actionsdata`

SHA-256: `bf510f21aee52bbcb48056f7e301557e661a2855084f36700676543b7438e77e`.

- `Find ${query} in ${library}`
- `Get books from ${library}`
- `Find ${reference} in ${library}`
- `Get text of ${passage}`
- `Get contents of ${book}`
- `Search ${library} for ${text}`
- `Get sources related to ${passage}`

The installed Xcode27 / iOS27 AppIntents SDK declares both `IntentParameterSummary.init(_:table:)` and the corresponding initializer with additional parameter key paths. This repair uses those existing declarations; it introduces no API substitute.

## Ownership and integration

| File | Ownership | Necessary change |
| --- | --- | --- |
| `UIRoutingHost/Integration/AppShortcuts.xcstrings` | Downstream original native-routing catalog | Preserve ten original entries and add the active phase's background phrases |
| `SystemIntegration/Common/AppShortcuts.xcstrings` | Downstream duplicate | Delete only this duplicate catalog |
| `SystemIntegration/Common/SystemIntegration.xcstrings` | Downstream language owner | Seven exact extracted summary keys, four languages |
| `Background/Intents/MaktabahBackgroundIntents.swift` | Downstream | Seven explicit summary table arguments |
| `SystemIntegration/Targets/targets.json` | Downstream manifest | Drop duplicate active resource and explicitly retire its generated membership |
| `Scripts/CI/system-integration-targets.py` | Original downstream generator | Bounded generated-resource retirement |
| `Maktabah.xcodeproj/project.pbxproj` | Shared integration seam | Remove only duplicate generated file/build/group/resource membership |

The `retiredAppResources` declaration names only the deleted downstream catalog. The original resource is inherited; adding it again through the generated appResources list would create another duplicate reference.

Retirement validates the generator-owned deterministic file/build IDs, exact SOURCE_ROOT path, target resource entry and generated group entry. Unexpected partial state, changed paths or references from another owner are rejected before saving. Complete retirement is idempotent.

Canonical integration must preserve each phase's current target definitions, source closure, packages and settings, then run:

```sh
python Scripts/CI/system-integration-targets.py --root .
```

R1 remains unchanged. If R5's modified duplicate catalog causes a delete/modify conflict, preserve its three write translations through the separate R5 follow-up and remove the duplicate. When merging SystemIntegration.xcstrings, append the seven summary entries to the phase's existing catalog; do not replace or discard its other R3-R5 translations.

## Verification boundary

The focused qualification uses all five actual pinned project graphs, confirms only the four expected generated objects change in R2-R5, preserves the original resource, verifies repeated retirement has no effect, and rejects cross-owner/path-drift/dangling-reference controls. The full original generator was also run once in the isolated R2 tree, and its output matched the bounded resource-retirement result exactly.

All ten original navigation entries and all seven moved phrase entries were compared to their original values. All seven summary translations preserve the exact extracted placeholder sets. Source/provider types and behavioral code remain unchanged apart from the seven table arguments.

This is source and project-generation qualification. No main-app build, App Shortcuts Preview, Siri, Shortcuts, Spotlight, simulator, device, or native runtime test was run for this repair.
