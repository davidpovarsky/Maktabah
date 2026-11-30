# Actual original-target Development provisioning attempt

Source: `68a9d3d79755b263b61c5ba8565098ef98694959`.
Target: `MaktabahSystemIntents`, original Debug/iphoneos workspace, generated Pods,
compatible existing DerivedData, original source environment and package guards.
This was a bounded provisioning attempt, not an archive, runtime test or release.

The original xcodebuild command exited **65 after 48.49 seconds**. Apple reported
that the account had reached its certificate limit and required choosing a
certificate to revoke. The attempt stopped; no certificate was revoked, replaced
or created, including every one of the twelve existing Development certificates.
The existing Distribution identity remains `644940FCF25D1730DBD1BF7596AEBA7229E2B8FD`.

The approved signing keychain was temporarily selected as user default, then the
exact earlier login-keychain default was restored and independently checked.
All existing installed profile bytes and the exact source/generated PBX/Pods/
lockfile hashes remained unchanged. The owned process terminated. A separately
owned test process on another workspace was observed and left untouched; it does
not hold the Maktabah source or DerivedData. The Maktabah native lane was returned.

After that failure, a documented App Store profile POST with the same existing
Distribution certificate succeeded (201). The actual CMS again contains **no App
Groups**, so the failed automatic Development attempt did not complete the
required association. The new profile is `342KTTR3M6`, UUID
`8bbe5e88-d3cb-47dc-ac16-6274713f9a89`; it is retained privately and uninstalled.
The earlier empty-group profile is also preserved privately.

The public API authentication works. This is an observed certificate-quota and
App ID association prerequisite, not an observed sign-in failure. Recovery of an
existing Development private key or a supported authenticated group-assignment
route may resolve it. No browser session was probed and no manual-login-only
claim is made. The original main-app release profile/path is independent.

The retained JSON/log/script contain no tokens, private keys or profileContent.
Authentication argument values are redacted. Raw diagnostic output and the actual
CMS profiles stay only in their protected Mac signing directories. No later
native attempt, revocation, archive/export or upload is implied by these receipts.
