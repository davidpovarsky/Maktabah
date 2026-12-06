# HQ05 compiler failure, exact Clang repair, and TestFlight baseline

## Sources and current result

HQ05 genuinely ran the full original app compiler and FAILED. Its source is 04ec272b5d80e7edd294b232560a0532311feaaf. The current app consumer and all partial DerivedData remain on that source.

The repair is e1154ab20c717fd6cc435880330c45c0fb6deb4d, branch otz/resume-clang-ownership-e4c21e0a. Its final 26 portable controls passed on Mac1; evidence-only commit 239377b362dd8bfa2947c950485ba8acbd18b69e contains the complete source/command/admission/log/closure packet at docs/hq-integration/20261206-host-clang26-portable-mac1/HANDOFF.md. Neither the portable test nor this document grants full app, SDK Release, UI, archive, signature, distribution, or device acceptance.

Root's next candidate before this repair is f016fdc12f5bbfa334018937d24830e47434eb32. It has not been built by this lane. The next full compiler must bind the final composed source through the original preparer and source verifier.

## Failure and complete retention

The unchanged original compiler capacity gate passed at16:32:34 UTC with10GiB incremental forecast,4GiB OS margin and actual peer reservations. HQ05 ended FAILED at16:54:39 UTC. The app SwiftDriver encountered duplicate module definitions from genuine host SwiftPM/Hanlin maps and additionally injected original SDK maps.

FAILED-ORIGINAL-RETENTION.json authenticates complete, lossless gzip copies of both originals. Full decompressed-stream hashes equal the originals:

| Original | Bytes | SHA256 |
| --- | ---: | --- |
| Compiler log |117,700,581|56f7e27dc30b118c990efbf81855f1a5c1922b26eea65db16b4cdca28842c2b8|
| Original FAILED result |48,242,106|1197b8259229c07739d05a2f9517840fd60f6a21e9147dd301164e594398e57f|

The source files were not modified or removed. A separate repetitive derived diagnostic was compressed from165,513,474B to3,476,227B after full readback equality. DIAGNOSTIC-COMPRESSION.json records the observed161,972,224B free-space increase; the original compiler log remained unchanged.

The former seven-file generated-input blocker had passed on real original Pods outputs before this compiler failure. No compiler or runtime PASS was inferred from that preparation success.

## Exact integration repair

The six changes are CI integration and tests only. The repair preserves original product sources, SDK export, dependency pins, provider binaries, and final single-image symbol ownership algorithms.

CLANG-OWNERSHIP-TABLE.json proves15 duplicated maps defining20 modules:

- Six tracked remote maps: CAtomic, iosMath, CYaml, CSystem, cmark_gfm, cmark_gfm_extensions.
- Five tracked Hanlin maps: ExpoWorklets, ExpoNativeAPICore, Node, Python, and the six-module NativeScript support map.
- Four Xcode-generated maps: TreeSitter, TreeSitterBash, IOSSystemStreamBridge, CQuickJS.

All93 exported declarations matched host bytes. Eleven tracked maps match exactly. Four generated maps match with only their single original umbrella path relocated. Remote declarations require admitted original pins, actual host locks and actual checkout Git revisions; Hanlin requires the existing complete24,437-file Application source proof at50b69740252c519d46a46ec0e766b17cf25c8064. Each declaration is tied to its original Git blob.

All32 map identities and33 header roots remain represented. The existing5 source-proven CocoaPods projections and SDK-only declarations remain. Exact membership of each of the4 generated umbrella trees rejects extra/untracked declarations and aliases before projection and at native observation.

Tracked maps use their real host paths. Generated maps reference Xcode's own $(OBJROOT)/GeneratedModuleMaps-$(PLATFORM_NAME) products. The repair writes no module map, source export, implementation, stub, provider or signature. Actual maps and every header must be observed in the real Simulator/device embedding phase and rechecked before existing binary ownership checks.

## Actual target ordering

attempt-04/ACTUAL-XCODE-DEPENDENCY-ORDER.json binds the raw log and genuine427-node target graph. Maktabah-iOS depends on HanlinApplication-product, which owns CQuickJS/IOSSystemStreamBridge and reaches the TreeSitter/Bash targets through their package products.

Xcode WriteAuxiliaryFile occurred at lines5213,5238,9881,10491; Copy into GeneratedModuleMaps at5234,5259,9893,10503. The app SwiftDriver began at244749 and already included one automatic canonical flag for each map. These are actual observations from the failed build, not a successful-build claim.

The first source-only extractor looked for WriteAuxiliaryFile at the final destination and missed the separate Copy step. That failed extraction is retained in attempt03; attempt04 documents its correction.

## Validation and held attempts

Final26 controls passed against exact e115 Git blobs on Mac1 via authorized GCP-to-Mac SSH, job job_b08f104a38a0,17:31:33–17:31:35 UTC,1.8199s actual process. RESULT SHA c7aeb38e8ceb39dae522123f923ea40d19c21e77f04041358decbbba643a473e. Lease70cbfed9610932c5e9fd1066 closed exit0, zero estimate and no child. All peer reservations,4GiB OS margin,64MiB fixture forecast and RAM admission applied.

Controls include wrong pins/checkout/source, altered header/map, original Git-blob absence, map membership, path escape, missing/altered generated map, empty inventory, generated-map alias, wrong platform, aliased OBJROOT, and an extra umbrella header before/after projection. Two real Clang syntax invocations reproduce the competing-owner failure and accept the identical canonical map passed twice. Scope remains portable host fixtures.

Mac2 independently verified actual15-map/93-header bytes and generated maps. Routing14 and hosted-device13 controls passed after correcting their invocation/fixture setup. Existing device signature23 controls and original Ruby syntax passed and were reused by exact unchanged source equality. The stale routing fixture was supplied its required distribution_root and an explicit no-expansion assertion; no production gate changed.

All attempts are retained. Attempt01 held before lease/test on insufficient capacity. Attempt02 exposed temporary-path aliases, a stale routing fixture and a test invoked without required CLI arguments; none was represented as acceptance. Attempt03 passed the corrected22-control predecessor and relevant existing controls. Attempt04 held before lease/test at3,988,025,344B free versus4,362,076,160B required; its final26 cases then passed independently on Mac1.

## Current TestFlight baseline

asc-baseline11301 retains all five successful original GET response bodies, request paths/timestamps/hashes, unchanged verifier result and tooling provenance. No authentication header, token, private key or credential value was recorded.

At17:09:05 UTC on6December2026, app6809559414, bundle com.davidpovarsky.chavrusatext, version1.0.0, build11301 was VALID, unexpired and IN_BETA_TESTING. Build UUID1b6d6d0f-e994-45cb-9b8c-f1fe2ea0658e was listed in internal group04958ecd-edac-4820-b277-8cc626e1ff64, חברותא. No write, allocation, upload or physical-device acceptance occurred.

Original verifier SHA256:8f2e997aaa0246ef3ab379d422dc58c25a986c084914ba17e328772cd581c4b2.

## Capacity and continuation

A foreign Lorvex Release compiler ran while the mac-storage lease list was empty; empty leases were not treated as an idle host. Mac2 fell below the original4GiB OS margin, so new native work stayed on HOLD. The three large managed DerivedData directories in MANAGED-DD-OWNER-BINDINGS.json all belong to foreign Hanlin projects and remain preserved.

PRODUCER-DISTRIBUTION-FINAL-REFERENCE-CHECK.json records zero actual argv/open-file references to the old SDK producer distribution at17:32:14 UTC, and proves the current consumer distribution is a distinct physical directory. It is a point-in-time observation, not retirement authorization. Root separately archived/retired the qualified producer duplicate; actual reported gain was1,056,768B due to APFS shared extents, not the logical2.1GB payload size.

Next: use root's single final source containing accepted product changes and e115, run original preparation/admission, then the full original app compiler under a fresh valid capacity plan. Retained outputs may be reused normally by Xcode. Original hosted observer, full Study22, original SDK Release variants, signing/archive and new TestFlight/group verification remain required. No old-source acceptance, reduced margin or weakened gate is substituted.
