# Hanlin d95: actual Apple XCTest source check

The four complete original XCTest source files at
[d95e391614a0301e04b8b1649ea6a07028200432](https://github.com/davidpovarsky/Maktabah/commit/d95e391614a0301e04b8b1649ea6a07028200432)
passed one actual Apple source typecheck on 2026-12-01. This documentation commit does not change the tested source identity.

## Result and source binding

- Compiler: `swiftc -typecheck -parse-as-library`, real XCTest/Apple frameworks.
- Xcode 27.0 build 27A266a; Apple Swift 6.4; iPhoneSimulator SDK 27.0; arm64.
- Start: 21:11:45.551888 UTC; finish: 21:13:04.489297 UTC.
- One compiler invocation, 78.937524375 seconds, exit 0, zero errors.
- `HanlinConsumerAcceptanceTests.swift`: zero warnings, including the new continuation method.
- Source files, Git blobs, SHA-256 values, complete actual argv and toolchain probes are retained unchanged in [RESULT.json](RESULT.json). The prepared immutable input closure is [SOURCE-INPUTS.json](SOURCE-INPUTS.json).
- The exact original SDK/UI producer source provenance remains in the [native continuation source proof](../otz-pro03-hanlin-native-continuation-test-20261201/original-api-source-proof.json); the [runtime admission requirements](../otz-pro03-hanlin-native-continuation-test-20261201/RUN-ADMISSION.md) remain open.

The tested closure contains MaktabahUITestBase.swift, FaithfulReaderUIAcceptanceTests.swift, R27NativeInteractionAcceptanceTests.swift, and HanlinConsumerAcceptanceTests.swift: 495,351 original source bytes. The three base files are byte-identical to the retained earlier MiniApps source check. No stubs, source extraction, injected provider output, SDK substitutions, or warning suppression were used.

Original RESULT.json: 11,642 bytes; SHA-256 `996a2ee06fd177f68e7981deb9e64fd3c2a946982567926e5fb9b335bc226e07`.
Actual raw stderr SHA-256: `41e549b910d655397cc3c1db290f7e8287ae49c2de8b78019e76e4e9006a2c54`.

## Warning attribution

[DIAGNOSTIC-ATTRIBUTION.json](DIAGNOSTIC-ATTRIBUTION.json) was derived from the closed raw output without another compiler invocation. The original simple counter reports 2,434 lines containing a warning label. There are 1,217 located warning diagnostics:

| Original file | Located warnings |
| --- | ---: |
| MaktabahUITestBase.swift | 56 |
| FaithfulReaderUIAcceptanceTests.swift | 1,129 |
| R27NativeInteractionAcceptanceTests.swift | 32 |
| HanlinConsumerAcceptanceTests.swift | 0 |

All raw warnings are retained. No source correction or compiler rerun was needed.

## Complete evidence custody

Mac source:
`/Users/m1/builds/otz-pro03-hanlin-ui-typecheck-d95e3916-20261201/`

Google mirror:
`/mnt/development/projects/worktrees/Maktabah-otz-pro03-hanlin-20261201/build/artifacts/otz-pro03-hanlin-apple-xctest-actual-d95e3916/`

[GCP-READBACK.json](GCP-READBACK.json) records successful content readback of all 28 packaged files, totaling 4,499,741 uncompressed bytes. The 418,058-byte closed evidence archive has SHA-256:

`51452584a6c4dd94a920ffbacdde12be902d56108e1da390d2a8b5a2937b0541`

Encrypted archive:

`dev_archive_crypt:evidence/Maktabah-Otzaria/OTZ-PRO-03-Hanlin/20261201-d95-apple-xctest/hanlin-d95-apple-xctest-evidence.tar.gz`

[ARCHIVE-CUSTODY.json](ARCHIVE-CUSTODY.json) retains the original helper's VERIFIED_OFFLOAD_OK and VERIFIED_RESTORE_OK outputs and the independent restored-byte hash comparison. The Mac and Google copies remain intact. The archive includes complete actual sources, compiler stdout/stderr, actual invocation/environment, terminal notification and staging history. Its regenerable ModuleCache is excluded.

The initial one-use HTTP input transfer failed before compiler dispatch. That genuine STAGING-FAILURE.json remains in the archive. The same approved bytes were then transferred by authenticated Sentinel chunks and verified. The single compiler continued as Sentinel job `job_456d9b536361`; it was never restarted.

## Qualification boundary

Native XCTest methods executed: **0**. App builds: **0**. Provider dispatches: **0**. Simulator operations: **0**. Signing and release actions: **0**. This receipt establishes source typechecking only; generated-code isolation, full app linkage, native UI behavior, real-provider continuation and device acceptance remain separate gates. The original fixed Live runner and saved-catalog/read-revocation method were not changed.

Asana coordination task: [1221074135293128](https://app.asana.com/1/1219597879016953/project/1219602719070493/task/1221074135293128).
Lane-start story: `1221074354618215`; completion story: `1221074882615924`.
