# Original Share principal admission

Source commit: 378ceaac332ea030b018989956e4956576e48a40
Parent: 5053e3c90b31f357d431ce563b986ed65c2bfa8e
Owner: OTZ-PRO01 / security_acceptance

## Outcome

The admission policy now recognizes the original Read Share target published in 66bbcac6 and distinguishes it from the original Save Share principal using actual shipping metadata. It no longer treats the common R4/R5 target-name set as sufficient to select a phase.

The actual focused control run passed 33 of 33 unittest methods on Google Cloud, with exit 0. The baseline policy actually rejected the exact published Read Share metadata with 'Unsupported or incomplete shipping system phase'. Both receipts and original raw logs are retained here. The candidate was independently reviewed by the root agent before this commit.

## What changed

The original target identity, source Info.plist, extension point, preprocessing and activation rules, principal-specific source membership and matching InfoPlist display catalog are checked together. Read admission retains the original shared storage environment/identity/lease files, while refusing the write execution/editor closure. Save keeps its existing reading panels and is classified by its actual Save principal.

The producer retains the actual compiled Share Info.plist as bounded inline bytes in the existing admission record. The verifier ties those bytes to both built and installed image manifests, then validates the actual bundle ID, principal module/class, extension point and activation against the admitted source. Original source hashes and Hebrew display-name labels remain bound through the incoming runtime case records. Existing contents and related-source labels now follow the same original catalog path.

## Proof and limits

- Actual job: job_d5fd8d5456a4.
- Actual run: 2026-12-01T22:42:58.642647+00:00 to 2026-12-01T22:43:22.009180+00:00.
- Result SHA256: f16f65b0ea54ad0ef3b877a36d332d90fe90c9ecfb9145cdb11daeb14ffb5ef2.
- Baseline result SHA256: 10c823df2791dc08c4c9076adc40d4b2422e51ffbfb4213861e1ad58ccede86e.
- Exactly 43 selected cases remain unchanged, with the complete v2 35+8 binding.
- The immutable fixture contains source bytes from original Read Share commit 66bbcac6. Production admission never reads that test fixture.
- Positive and adversarial compiled-image controls are explicitly synthetic. They validate the original policy behavior; they do not establish an installed extension or host UI execution.
- No Apple SDK compile, simulator run, Shortcuts UI run, database copy, Mac dispatch or release completion is claimed.

The six additional focused controls cover source/principal phase distinction, mixed capabilities, compiled principal and activation mismatch, missing retained metadata, label/input mismatch and dynamic source-input binding. Existing native/corpus/source/whole-selection controls remain in place.

## Integration

Apply the five-path source commit on the published 5053 R2-read-actions graph. The genuine Read Share product dependency is 66bbcac6; later R5/R6 builds retain their original Save principal. This change does not itself add Read UI selectors.

Native compact witnesses, the original Save+Copy composition and the three cumulative Read Share journeys are separate coordinated work. Any later selection increase requires a reviewed successor binding for the complete execution cohort. Root owns publication and Apple allocation.

REPORT.json identifies all five final source hashes. MANIFEST.json binds every retained report/evidence file. Raw evidence bytes are preserved through the directory-scoped .gitattributes.
