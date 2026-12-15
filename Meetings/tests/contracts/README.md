# Contract acceptance

These tests cover portable wire validation, synchronization decisions, exact-source resolution and bounded transfers. They do not establish successful video calls, corpus licensing, physical iOS acceptance or a live cross-application content transfer.

## Executed in the GCP worktree

- TypeScript 5.9.3 focused strict typecheck: exit 0.
- Node/tsx contract suites: 71 tests passed, zero failed or skipped. The measured test-run duration was 748.209984 ms. This is test execution time, not a product latency or performance measurement.

Command from `Meetings`:

```sh
./node_modules/.bin/tsx --test tests/contracts/*.test.ts
```

## Swift source acceptance

The portable harness compiles the actual unchanged v1 source and the additive Foundation-only v2 source. It uses no LiveKit substitutes or SDK stubs. Compile those files together with `SwiftContractProbe.swift`, then pass the shared `fixtures/vectors.json` path. The probe emits JSON; run:

```sh
./node_modules/.bin/tsx tests/contracts/verify-swift-parity.ts path/to/swift-probe-output.json
```

A successful portable probe is distinct from compiling the complete iTorahCommunicationKit, integrating into the app, and running physical-device acceptance. The existing native release owner retains those gates. The XCTest additions are available to that owner; source presence alone is not a test result.

## Fixture provenance

`fixtures/shared-source.txt` contains the exact unchanged `StudyAnchor.swift` source from consumer commit `86588c64e5df5e9893c5c229d505f861aacdf9e6`. Its SHA-256 is `6197935028c8e0e3bb4d02689f6feecf91715505db67e7f795d5b3c93d025d1a`. This verifies a real selected-document identity without fabricating Torah text or book identifiers. Test room, participant and malformed input values are confined to these test fixtures and are not application seed data.

The same 33 positive/negative JSON wire vectors are consumed by TypeScript, the Swift probe and XCTest. Three valid forms exercise maximum UInt64, mixed Hebrew and a PDF-position envelope; the latter is a protocol test and is not a PDF-rendering test.
