# Frozen Apple XCTest typecheck handoff

Candidate: `db9e537207330541af068004dd706104071499c9`. Root integration `2cfa8b29fc877c9880954f20efeda9db8afd5a41` has identical bytes for all 37 files.

Archive: `/mnt/development/projects/otz-pro02-20261201/native-acceptance/Tests/HQ/otz-pro02-native-acceptance-20261201/apple-xctest-typecheck-db9e537207.tar.gz`
Compressed bytes: **409348**; SHA-256: `257111005d7958456f2f6e30d36dc2f3a9d2a573dc93fb4d7ea4a8aa4e01d41a`.

The original real XCTest source closure is reconstructed from exact Git bytes: 35 unchanged sources match the committed original receipt, and the two db9 UI files are the only changes. Swift source bytes: 1951279. No test, assertion or support source is removed; no substitute type or API stub is added.

The original receipt is copied unchanged, SHA-256 `49f6f607522df73661e9aa68c6cc454649338cea8d9d54d9a7b96b6911248ce7`. Root separately observed the old Mac parent absent through the established connection. No cause is inferred. This is source reconstruction, not a baseline rerun.

Extract under `/Users/m1/builds/Maktabah-otz-pro02-20261201`. The new input directory is `native-reader-uitest-typecheck-db9e537207-inputs`; preparation refuses an existing output capsule.

```bash
python3 /Users/m1/builds/Maktabah-otz-pro02-20261201/native-reader-uitest-typecheck-db9e537207-inputs/prepare-capsule.py --output /Users/m1/builds/Maktabah-otz-pro02-20261201/native-reader-uitest-typecheck-db9e537207-attempt1
python3 /Users/m1/builds/Maktabah-otz-pro02-20261201/native-reader-uitest-typecheck-db9e537207-inputs/run-apple-typecheck.py /Users/m1/builds/Maktabah-otz-pro02-20261201/native-reader-uitest-typecheck-db9e537207-attempt1
```

COMMAND.json contains the exact original actual-target compiler invocation. The Swift 6 mode, original SDK/framework/library paths, target, upcoming features, pre-existing Testing module alias and plugin path remain unchanged. Only source paths and module-cache output path move into the new owned capsule.

The runner verifies all frozen files, then records one actual compiler -typecheck invocation, complete log, input seals, toolchain/SDK, counts and exit status. It does not compile the app, execute XCTest, boot a Simulator or run native acceptance. A Simulator runtime is not needed.

**Status: AUTHORED NOT_RUN.** Root owns all Apple verification/execution. SDK success will not establish native UI or release acceptance. The original Apple oracle is already PASS and is not rebuilt; 79 historical controls and old runtime suites are not rerun.
