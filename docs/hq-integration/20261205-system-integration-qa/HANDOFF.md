# System integration QA: immutable candidate 93f21d

This audit reads immutable source for 93f21d647c6529fef0a1d8e67c1e2d1586eb11bd in the actual Mac2 consumer. It performs no native build, simulator execution, signing or profile mutation. Root owns the subsequent Settings/CoreXLSX resolver repair and Core Bridge correction; those inputs require the final source freeze.

## Four shipping targets

Base bundle: com.davidpovarsky.chavrusatext.

| Target | Bundle suffix | Profile variable |
| --- | --- | --- |
| MaktabahSystemIntents | .SystemIntents | MAKTABAH_INTENTS_PROFILE_SPECIFIER |
| MaktabahAction | .Action | MAKTABAH_ACTION_PROFILE_SPECIFIER |
| MaktabahSpotlightPreview | .SpotlightPreview | MAKTABAH_SPOTLIGHT_PREVIEW_PROFILE_SPECIFIER |
| MaktabahShare | .Share | MAKTABAH_SHARE_PROFILE_SPECIFIER |

All four and the main source entitlements require group.com.davidpovarsky.chavrusatext, group.com.davidpovarsky.itorah and group.com.itorah.shared. CURRENT-SIGNING-PLAN.json is output from the unchanged original make_plan function after physical manifest/entitlement bytes were compared with this Git candidate. It is a source plan, not a profile grant.

## Gate and evidence mapping

| Gate | Existing evidence | Required current operation |
| --- | --- | --- |
| Source signing policy | Original policy/helper, extension entitlements and18 controls are unchanged from1c225999. Current targets.json differs. | Fresh source plan, actual qualifying profiles and effective settings for each target. |
| Archive and exported IPA | Historical profile/product receipts are scoped. One old Intents profile with no groups was correctly rejected. | Original main entitlement validator plus verify-app on both actual Archive and IPA app, exact four extensions, version, certificate/team/UUID and authorized entitlements. |
| App Intents / Action / Share / Spotlight | a23a45e8 built only unsigned SystemIntents Debug arm64: seven restricted actions/four locales. It did not execute the containing app. | Original R5:29 real OS/UI invocations and3 original hosted backend exports, zero skips, actual current source/products and real production device. |
| Runtime source | R5 policy, runner and selections equal25b3954e, but provider/Intent/Spotlight support source changed. | Reuse unchanged policy qualification only; old SDK typechecks are not current runtime acceptance. |
| SharedSettings | Adapter,8 authored test methods, catalog, Info and entitlements equal FINAL05 intake. ChatView equals reviewed R6 postimage. | Resolve Settings-iOS43824, compile current host/native bundle and execute all8. The separate local-release supplement supplies this selection. |
| Shared credentials | Eight tests explicitly use original InMemoryCredentialBackend and isolated UserDefaults. Earlier signed two-app runtime was NOT_RUN. | Actual signed shared-Keychain entitlement/profile authority and original Settings/consumer read-update-delete/locked-unavailable behavior remain separate. |

SharedSettingsKit and ITorahSharedAccountAdapter are registered only in the iOS app and native tests, with PBX revision43824c32b71f11fa0f4052f57c745a78d3030baa. At93f21d the resolver lock omitted this package. Root subsequently found CoreXLSX also missing and owns an actual Xcode-generated lock followed by the unchanged strict resolver.

HanlinScriptExtensions is a genuine direct requirement of Intents/Action/Share and is present in the original selected15 graph. No replacement module or removal is needed.

## Actual signing requirements

The original main profile selector validates distribution, three groups, CloudKit/APNs and associated domains. It does not itself prove the source's added shared-Keychain entitlement. The main source has $(AppIdentifierPrefix)com.itorah.shared.credentials alongside its original per-app group; Info.plist SharedKeychainAccessGroup must expand consistently. The old main profile receipt predates this addition and is not a current grant.

From the frozen checkout, use original commands and retain subsequent signing outputs outside sealed runtime roots:

~~~sh
python3.12 Scripts/CI/system-extension-signing.py plan \
  --source-root "$CONSUMER" --bundle-id com.davidpovarsky.chavrusatext \
  --output "$SIGNING_EVIDENCE/plan.json" --schemes "$SIGNING_EVIDENCE/schemes.txt"

python3.12 Scripts/CI/verify-ios-signing-entitlements.py \
  --profile-plist "$DECODED_MAIN_PROFILE" --app-entitlements "$SIGNED_MAIN_ENTITLEMENTS" \
  --team-id "$ACTUAL_TEAM" --bundle-id com.davidpovarsky.chavrusatext \
  --container-id iCloud.com.davidpovarsky.chavrusatext

python3.12 Scripts/CI/system-extension-signing.py verify-app \
  --app "$ACTUAL_APP" --output "$SIGNING_EVIDENCE/actual-extensions.json" \
  --plan "$SIGNING_EVIDENCE/plan.json" --record "$ACTUAL_PROFILE_RECORD" \
  --team-id "$ACTUAL_TEAM" --certificate-sha1 "$EXISTING_DISTRIBUTION_SHA1" \
  --keychain "$EXISTING_KEYCHAIN"
~~~

The original prepare owner must qualify actual CMS profiles with the existing Distribution certificate and preserve its explicit UUID record. The settings operation checks each effective target report against that same plan/record/team/certificate. verify-app requires strict codesign, exact embedded target set, profile UUID/certificate, three groups and matching app/extension versions. Independent IPA review must additionally inspect the main shared-Keychain grant and associated resources.

## R5 storage implication

The original bootstrap is databaseOnly, but R5's hosted backend exporter calls prepareOriginalOtzariaIndex. On missing/invalid index it uses the original artifact availability/install service and validates source/count. Embedded calls ensureSearchReady. Therefore18,112,962,912 bytes is the cold database preflight, not the entire search-artifact peak. Preserve the original search capacity guards and measure free space freshly. This audit admits no copied corpus, test index or synthetic installation receipt.
