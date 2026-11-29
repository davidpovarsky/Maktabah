# Final Library query: one focused Apple job

The verification branch is based directly on integrated product commit `d200024721ec390d8e1657546ce94bce1094e504`. Product dependencies are W2 `84da118e4130081868e2e60f3c4f4803e0dbd4c3` and W3 `88d4034d49b1080bbfc8d0dbd35318dfc9dbb5f4`, already adopted in that integrated source. This commit changes only verification code and evidence.

Push branch `codex/otzaria-library-query-apple-20261129` in the existing `davidpovarsky/Maktabah` repository. The workflow `.github/workflows/otzaria-library-query-apple.yml` runs one job on the existing `xcode-27` lane. It binds `github.sha`, verifies unchanged product handoff hashes, compiles the original complete 53-file Host package for the iOS 27 simulator SDK, parses the 16 changed/composed Swift product inputs, checks the canonical PBX Sources membership for QueryBinding, and compiles the actual application localization catalog.

The same job then runs 31 actual package publication/service controls and eight source-derived canonical category controls on macOS. The latter extract exact original planner, CategoryData, child-publication hooks, ScopeCatalog, source observation and query-base restoration declarations from this checkout. The capsule contains explicit boundary declarations for UIKit availability, model loading, backend fixtures, book records, normalization and lookup rebuilding. The generated source/extraction hashes, complete command diagnostics and individual XCTest names are retained. The capsule does not reproduce a replacement category planner or filter.

The macOS test manifest supplies the actual complete Core (31 files), UI (13 files) and Host (53 files), including original Core/UI resources; only its platform and test target composition are verification scaffolding. The iOS package build uses the original package manifests directly.

Local preparation passed on Oracle: 132 input files were bound, 39 test methods identified, exact source excerpts generated, product hashes verified, and tracked source remained unchanged. This was preparation only: every Apple stage is still NOT_RUN in that receipt. The historical nil-only Host52 and syntax results do not qualify the final category implementation. Mac ENOSPC stopped the later final extraction before the compiler; this job is the single bounded fallback, with no local retry.

No original application binary, native UI, production v40/v32 corpus, download/install flow, Groups100, performance or TestFlight acceptance is claimed by this job. Root owns those original-app gates after final SDK integration.
