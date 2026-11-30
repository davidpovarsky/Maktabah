# Phase signing integration evidence — 30 November 2026

This packet preserves the exact integration of the reviewed existing Distribution
identity and installed main App Store profile selection into phases R2–R6.
The original extension profile preparation, exact entitlement validation, signed
app checks, per-target build settings, archive/export arguments and cleanup stay
in place. Main selection uses the validated identity fingerprint and profile UUID;
preflight and archive use the same original DerivedData directory.

The source changes and original R1 read-only selection proof were cherry-picked
and pushed separately on every phase. The original shared profile policy already
matched, so it was not rewritten. The manifest records the exact phase heads,
workflow bytes, unchanged product/native trees and the full ten-file evidence
archive. Source-level YAML and 43 shell syntax checks passed. No signing action,
new certificate/profile, native test, application build or TestFlight upload was
performed by this propagation.

The two stopped integration attempts remain in the archive: Git first required
explicit sparse staging of the one selected workflow; its Windows commit editor
then failed before committing. Both stopped states were preserved and recovered
through the supported scoped staging and a process-local editor. The final
receipt independently verifies all five clean local and live remote heads.

Historical read-only certificate/profile selection and helper controls remain
under `../existing-selection-evidence-20261130/`. Those facts retain their original
scope. Each phase still requires its current source binding, complete original
native gates, signed products and genuine processed TestFlight build.
