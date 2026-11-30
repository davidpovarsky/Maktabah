# Existing App Store signing selection

Source checkpoint: 22ff243b99419343dabdb5ba873ff66ecaa5a26d.
Original R1 base: f603a97f941b507cc4799ea655eb95bff00fcdf9.

This preparation selects an existing compatible App Store profile and the existing
Apple Distribution identity before requesting a new profile for that same
certificate. Only the explicit no-compatible-profile exit reaches the original
profile creation helper. Inspection or identity failures remain fatal.

The existing main-app iCloud, App Groups and production APNs predicates are
unchanged. The shared profile policy is copied byte-for-byte from accepted source
1c225999ad91e253ef6f67f61cc2ac9610ccfbb7. The original signed-app, SDK,
source, owner, native acceptance, archive, export and upload checks remain.

The manual signed preflight and archive use the same DerivedData location,
validated certificate SHA1 and provisioning UUID. Xcode performs its normal
incremental validation; no compiled image is copied or relabeled.

## Observed verification

- The eight focused profile/identity policy groups passed on Linux and Windows.
  These use synthetic metadata and are not signed-product or OS acceptance.
- All 42 workflow shell blocks passed syntax checks; the structural comparison
  found only the four documented signing steps changed.
- Exact helper bytes ran read-only against the existing Mac keychain and installed
  profiles, with the unchanged original entitlement verifier. The retained
  metadata selects the existing Distribution identity and main-app App Store
  profile. No certificate, keychain item or profile was created or imported.
- Source custody records every changed path and the unchanged original inputs.
  Application Source, Vendor, project and native/UI test source are unchanged.

The actual read-only helper qualification used in-memory source loading and
profile selection; it is not a claim that a new app was signed. No native build,
archive, IPA, upload, TestFlight processing or UI acceptance was performed.
The original complete SDK and native release gates remain prerequisites.

The archive contains source hashes/diff, raw portable controls and the metadata-only
actual selection controller/result. It contains no private key, credential token,
raw provisioning profile or certificate payload.
