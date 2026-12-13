# Original Zayit schema 3 source intake

This isolated branch restores the original schema 3 implementation into the current Ariel Core source candidate. It does not activate schema 3 in the release branch or in PR138.

## Source identity

- Core parent: c02b16f3a19feb6ddb34e33805ccd6e5a871f026 (PR138).
- Original product donor: 37de5a19ca0b036e7fcaf6daf1843f719d71875d; equivalent compiled source 8b2437c413e204b1bc4251bac9e2299c84102ef8, whole tree 74aaa017a9f653e3ba09467340e29cb3ea9498e4.
- Recovery evidence: 31becc19f6998f47cf257a716780f708f9bec644, docs/hq-integration/20261212-ariel-zayit-intake/.
- Fourteen original product files and the original C consumer are copied by their existing Git blobs. Eight original test/runner files come from the individually recorded 3faf lineage; these tests are not attributed to the earlier 37de tree.
- EXACT-RUNTIME-GITDATA.json records every path, Git blob, mode, SHA256, source revision and recovery location. Source modifications from the metadata-size fix, if accepted, will be a separate commit with their own evidence.

## Evidence and remaining gates

The recovered original Linux execution job_f1a887a70960 passed 19/19 for its exact schema 3 inputs. That evidence is reused within its original scope. This restoration has not rerun it and does not extend that result to the current app or Apple binaries.

The current release source remains schema 2. The schema 3 Swift validators and Rust binary must be admitted together; no old schema 2 XCFramework is claimed compatible. The original three-target Apple producer, original framework-shape verifier, package binding, current Swift consumer and full app/native acceptance remain required. No allowlist, source approval, generated lockfile or threshold is altered by this intake.

SOURCE: original payload identity recovered and restored. APPLE COMPONENT BUILD: NOT_RUN. FULL APP BUILD: NOT_RUN. NATIVE: NOT_RUN. PHYSICAL: NOT_RUN. TestFlight: NOT_RUN. Integration ready: false.

Eitan and the current Codex release owner retain app build, native and distribution ownership. This branch is for scoped source integration and acceptance, not a release claim.
