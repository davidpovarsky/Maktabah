# Original target generator: bounded lookup repair

The first root four-target generation timed out after180 seconds without changing the PBX. Read-only timings showed each inherited anchor scan completed in0.218-0.273 seconds and a sparse git cat-file check took0.0043 seconds. Repeated Project.target() scans of the821,985-byte project dominated per-file registration.

The original generator now caches only stable target and Sources/Frameworks/Resources phase identifiers within the Project instance. create() refreshes the target entry when it replaces the graph. Existing put/append operations still consume current object text; no PBX offsets, source content, existence results or signing decisions are cached. Object identities and emitted semantics remain unchanged. Package mappings are owned by the root integration change and are outside this patch.

## Evidence

EQUIVALENCE.json compares real original operations against the unmodified generator on the same current project: duplicate source membership, duplicate package membership, resource retirement, creation of the original Quick Look target and its14 original presentation sources. The resulting837,362-byte PBX was byte-identical. Target lookups dropped from25 to2; the bounded comparison took5.0468 seconds before and1.9131 seconds after.

The actual new generator then ran on a separate no-checkout Google worktree at867526ad21089a8c671a4f0693d3fbe034e7fcf8 with root working manifest and its corrected original SDK99 Hanlin package mappings. First generation exited0 in64.6112 seconds. The required idempotence pass exited0 in43.0745 seconds. The1,043,423-byte PBX and all four schemes were byte-identical between passes. Full source/resource/package membership and existing Bundle IDs/entitlements were checked for all four targets. RESULT.json retains every source and package binding, exact input/candidate hashes, outputs, timing and result. STARTED.json and CACHE_PATCH.json bind preparation; the JSON retains the exact original patch bytes. verify_generator.py is the actual validation driver.

SentinelX job: job_d76d64aa8e33. Retained generated project: /mnt/development/projects/worktrees/Maktabah-otz-final03-target-perf-verify-20261203/Maktabah.xcodeproj/project.pbxproj. Retained full inputs/artifacts: /mnt/development/projects/evidence/otz-final03-target-generator-20261203. Generated PBX SHA256:2494db74c7508b3742ce4f00dce39db6f728690757045b5dc3d1622181707552. Combined root+cache generator SHA256:264426b15f8fd025c5210ba4a857ecb829f7009f16522c159da2977f647bd488.

This is project-generation evidence, not an Apple build or native product acceptance. The later original Array+Chunked engine-member correction is not in this frozen input snapshot; the final source owner must generate once from the final agreed manifest before native project parsing/build. No historical native/portable checks were replayed.
