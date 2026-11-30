# System integration release readiness — 2026-11-30

This is a read-only live-host/API assessment plus one narrow release-workflow correction. It does not grant SDK, native UI, archive or TestFlight acceptance.

## Baseline and parallel ownership

The review compared app `914ac2e359a9430999638235dc99e74f4fd951ff` with its direct child `86d319e6b42939f0ef00b6462bbd81b1a6703ca0`. The child strengthens the original embedded observer and extends the existing compiler credential boundary to two original release launch sites. The existing native matrix, sixteen Study requirements and source gates remain unchanged. The integration owner was advised to adopt that complete child before the R1 native run.

Fresh independent Study agent reports and retained files showed active ownership of SDK run `46322771839`, source `a0e6cdf60d56a71c0fad67bf53b5c1d0ce595803`. No duplicate SDK repair or producer was dispatched. The actual retained 1,128-byte stderr reports a Logging symbol in `Logging_35C93DA702091ECE_PackageProduct` where the original ownership verifier requires `Logger`. The terminal packet separately reports a qualification-asset upload collision; the active owner retained a case-uniqueness control. Full SDK and Release-device acceptance remain false.

## Actual Apple CMS defect and correction

On the existing Mac, the original `security cms -D -i` command failed with a certificate-import write-permission error. The same Apple decoder succeeded on the same profile with its documented `-k` option pointing to the existing unlocked signing keychain. The nonsecret paired result is in `cms-decoder-controls.json`.

The workflow already creates and unlocks its own `SIGNING_KEYCHAIN` before all four profile decodes. The change adds `-k "$SIGNING_KEYCHAIN"` to those four existing calls. It retains the Apple CMS decoder, profile inputs, entitlement checks, codesign verification, source/owner admission and real-UI gate. It does not change the user's default keychain, export any private key, or substitute a weaker signature check.

OpenSSL was used separately for read-only metadata inventory because the default Apple decoder initially failed. Its certificate-chain trust setting is explicitly recorded; that inventory is not archive or signing qualification.

## Verified readiness

- Existing shared distribution identity: Team `NA6HPWARQ2`, certificate SHA-1 `644940FCF25D1730DBD1BF7596AEBA7229E2B8FD`.
- Current compatible main App Store profile: `ChavrusaText App Store Associated Domains 20261126`, UUID `4e665d33-3317-4924-85d5-7e786f6bbd07`, expiry 2027-09-07. It contains the actual shared distribution certificate, the three current App Groups, the current iCloud container, production APNs and associated-domain allowance.
- Existing app: `com.davidpovarsky.chavrusatext`, App Store Connect ID `6809559414`. A fresh authenticated read still reports build `11201`, version `1.0.0`, as the newest uploaded build and `VALID`.
- Exact planned extension IDs `.SystemIntents`, `.Share`, `.Action` and `.SpotlightPreview` were each absent in the authenticated Bundle ID query. They require registration, capability association and profiles when the real target entitlements are finalized.
- The old widget entitlement file belongs to the original macOS targets. The inspected iOS target has no widget dependency; those stale macOS groups must not be copied into new iOS extensions.
- The repository API reported zero registered Maktabah runners. Two unrelated existing Search Gates jobs use the same default labels as TestFlight. A generic newly registered runner could consume those queued jobs; no runner was registered and no other's job was cancelled.
- Windows' existing `scaleway-mac` SSH alias uses pinned host-key checking. The integration owner independently completed an exact-source archive transfer through that alias.

## Required next gates

The actual new SDK producer must pass its original full qualification, including the unchanged ownership checks, before committing its three source-bound Debug/Release simulator/device route admissions. The current hosted route/admission files referenced by the workflow were absent at both reviewed app commits because qualification was incomplete.

The integrated R1 candidate then needs the exact real application build and native acceptance, authentic current protected-source approval, the complete matching UI acceptance run, archive/export validation, upload, and observed Apple processing. No item in this directory substitutes for those results.

Receipts contain only public signing metadata and sanitized observations. Authentication material remained inside the existing helper process and was not saved.
