# Signing for the targets present in each release phase

The shipping target manifest remains the source of truth:
`Source/ChavrusaText/SystemIntegration/Targets/targets.json`.
The signing helper reads each target's existing bundle identifier, profile key,
kind and entitlement file. An absent manifest preserves the original main-only
release path. No future Share/Spotlight profile is added to an earlier phase.

| Existing target | Existing bundle suffix | Xcode profile variable |
| --- | --- | --- |
| MaktabahSystemIntents | `.SystemIntents` | `MAKTABAH_INTENTS_PROFILE_SPECIFIER` |
| MaktabahAction | `.Action` | `MAKTABAH_ACTION_PROFILE_SPECIFIER` |
| MaktabahSpotlightPreview | `.SpotlightPreview` | `MAKTABAH_SPOTLIGHT_PREVIEW_PROFILE_SPECIFIER` |
| MaktabahShare, when present | `.Share` | `MAKTABAH_SHARE_PROFILE_SPECIFIER` |

## Existing release owners

The original main-app provisioning API client/creator remains in
`app-store-connect-provisioning.py`; its new optional name parameter retains the
original default. The original main-app entitlement validator is unchanged,
including all CloudKit, iCloud, push, application-group and distribution checks.
The runtime acceptance, source admission, archive resource checks, App Store
validation, upload and TestFlight-processing owners remain unchanged.

For phases with system extensions, the existing release workflow now prepares
qualifying profiles before its signed build. It reuses active profiles when their
actual CMS entitlements authorize the declared groups and imported Distribution
certificate. If needed, it uses the original documented API creator to issue one
new profile for a target. Enabling APP_GROUPS alone is not accepted as association.
The helper does not create certificates or App IDs, associate groups, or revoke
anything. A failed association check stops before the signed build.

The final build and export use the imported Distribution fingerprint and explicit
per-target UUIDs. Effective settings are read separately for every real scheme.
Archive and IPA validation decode each actual embedded profile, verify each
extension's signature and signing certificate, compare exact App Groups and
profile-authorized entitlements, require matching app/extension versions, and
require the exact extension set from this phase. The existing main validation
still runs first. Only profile files exclusively created by this run enter its
cleanup record; pre-existing, changed and symlinked files are preserved.

## Association prerequisite and normal Xcode provisioning

Apple documents App Group assignment as a separate operation in the App ID
configuration, and also supports configuring it through Xcode:

- https://developer.apple.com/help/account/identifiers/enable-app-capabilities/
- https://developer.apple.com/documentation/xcode/configuring-app-groups
- https://developer.apple.com/documentation/appstoreconnectapi/bundle-ids
- https://developer.apple.com/help/account/certificates/cloud-managed-certificates/

Actual Xcode 27 help distinguishes automatic Development provisioning from final
distribution export. Automatic build provisioning can update App ID settings;
automatic export of a manually signed archive does not update those settings.
The final export certificate selector/profile map are manual-signing options.
Normal automatic Development provisioning is a separate, bounded native-owner
operation, with certificate inventory before and after. It may add a necessary
Development identity after checking reuse, but must preserve every existing
Development/Distribution identity. No new Distribution identity, revocation or
replacement is authorized. A quota/revocation request ends that attempt.

Before this change, one actual API-issued SystemIntents App Store profile used
the existing Distribution certificate but had no App Groups. It was kept private
and was not installed. That is direct evidence of a missing association at the
time of issuance, not an authentication rejection or proof that manual login is
required. Subsequent native provisioning and fresh profile evidence are tracked
separately.

## Focused controls and evidence boundaries

Run the portable metadata/file controls from the repository root:

```sh
python3 -m unittest discover -s Tests/HQ/system-integration/signing -p 'test_*.py' -v
```

The fixtures are deliberately synthetic profile metadata and public-certificate
bytes. The tests check phase coverage, source-plan consistency, distribution
policy, profile variables/export maps, effective-settings parsing, entitlement
authority and file ownership. They do not mint a CMS, create a usable identity,
call Apple, sign a bundle, compile an app, or claim native runtime acceptance.

Source-bound receipts separately distinguish these controls, actual Apple API
reads/profile issuance, actual native provisioning, and eventual signed archive/
IPA validation. A passing metadata test never substitutes for any latter proof.
