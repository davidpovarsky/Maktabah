# Current Sefaria build-source binding

The original HQ preparer preserved the old Sefaria gitlink even though the
reviewed current Vendor source already contains cb649. Actual HQ preparation
unconditionally requires its input gitlink to equal the committed submodule.

This change admits only the exact existing 3c919 review's 2fd173 → cb649
transition. The current Vendor guard authenticates the unchanged seven resource
contracts against actual cb649 Git blobs and the seven original GitHub download
URLs. Every URL returned HTTP 200 and exactly the original bytes.

The original prepare-system-phase-source.py remains byte-identical (a3c915).
The new driver derives that exact body with one guarded Sefaria setter and
proves the complete inverse. Its descriptor binds the actual driver, derived
body, unchanged original, current guard, and resource proof. The separate source
review must declare this exact controller; the original receipt preserves that
review. The original profiles include these controller and proof paths.

The current source build verifier separately admits only this exact gitlink
transition, then invokes the unchanged original System verifier on the explicit
historical comparison view. All other original engine, resource, artifact,
SDK and build fields remain checked.

Eight focused build-input and inverse controls passed. They use actual pinned
contract data as unit-test fixtures, and confer no physical SDK or native
acceptance. CONTROLS.json preserves the actual command, source, timestamps and
exit status; controls.stderr.log is the raw result.

This implementation commit does not itself refresh source metadata or run an
app build. Native UI, Release, signing, and TestFlight acceptance remain pending.
