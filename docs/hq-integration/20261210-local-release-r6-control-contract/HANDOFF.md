# Local-release synthetic control contract: integrated R6

Scope: **SYNTHETIC LOCAL PROVENANCE CONTROL; NEVER NATIVE/UI/SDK ACCEPTANCE.**

Base: `4f0719afc8de9516d0d3cfca7b22d7e8a797ba80`. Only the original local-release control file changes; all production gates, canonical R6 validators, original control fixtures, target selection and SDK sources remain byte-identical. REVIEW.json retains hashes for the ten directly relevant files.

## Failure and repair

The integrated original R6 policy requires 52 invocations and authenticated Hanlin transport/case records. The previous local-release control fixture supplied only the pre-R6 record schema and asserted 29 invocations. Root's retained combined-source execution recorded 1 failure and 13 errors among the original 32 controls. Its exact 35,909-byte stderr is retained here with its original absolute path and hash in RESULT.json; that failing execution was not repeated.

The test-only fixture now extends its disposable inputs using the canonical R6 owner's schema, original request body factory and original disposable certificate generator. Public certificates and explicitly synthetic transport, system-label and peer records allow the original unmocked R6 transport and case validators to inspect every current invocation. The test creates no simulator, installs no trust, opens no model connection and performs no native compilation. The disposable private certificate directory is registered for class cleanup and is outside all retained fixture artifacts. Existing native boundary doubles remain unchanged. These control inputs are never production acceptance evidence.

The unchanged positive local seal/check path now requires 136 original UI records, 2 separate oracle records and the current 52 system-surface invocations. The omission control independently rejects a missing original R5 backend case and a missing R6 case. The budget control authenticates the exact historical 29-case selection from the original Git object and hash, validates all 44 current original R2–R5 invocations plus all 8 R6 invocations through the original selection validator, preserves all six original timing constants, and requires the 79,440-second additive budget. The existing original method names remain intact to preserve the 32-control registry.

## Validation

One corrected execution: **32/32 PASS**, 9.721 seconds reported by unittest, using `/opt/homebrew/bin/python3.12 Scripts/CI/test-runtime27-local-release.py -v`. RESULT.json records exact source/test hashes, command, timestamps and raw log identities. All 32 original methods remain present; 29 method bodies are unchanged and three adapt the positive count, both-phase omission and timing/selection contract. `git diff --check` passed.

No Runtime27 product acceptance, native UI execution, signed keychain acceptance, SDK acceptance, upload or TestFlight distribution is claimed by this receipt. Root remains the final source/release owner.
