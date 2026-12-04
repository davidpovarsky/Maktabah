# Original Spotlight index readiness before cold native UI tests

The existing UI harness terminated the original app after its library and shared user-data publication appeared. The original Spotlight lifecycle delays indexing for one second and cancels it when suspended. The original input producer does not invoke Spotlight or publish an indexing receipt. A first-launch run could therefore terminate the app before Core Spotlight accepted either expected identity.

The two original R4 tests now wait, for at most 120 seconds, for the existing original projection store to acknowledge both independently supplied identities. The witness opens the app-specific App Group SQLite projection read-only, requires schema 1, the original backend, both exact stable identities, current payload SHA256, and matching desired/indexed fingerprints in one read transaction. The original product writes indexed_fingerprint only after its Core Spotlight sink has accepted the exact batch. The witness does not index, create a database, change product behavior, choose an oracle from the derived cache, or skip any assertion. All existing SpringBoard long-press/Quick Look, cold reader and exact category assertions remain required.

SystemIntegrationRuntimeInput.Spotlight now decodes categorySourcePath already supplied by the original categoryAndBookInput producer. The runtime driver already preserves this object. A default-nil pre-termination closure leaves other native phases unchanged.

## Executed validation

Mac 1, Xcode 27.0 (27A266a), Apple Swift 6.4; SentinelX job job_70553051d00e; first and only run on 2026-12-03 20:45:16 UTC. The exact new helper body was extracted without modification into Readiness.swift with its real Foundation/CryptoKit/SQLite3 imports. Controls.swift uses actual SQLite files, transactions, WAL and publication. Compile exit 0, runtime exit 0, eight controls passed. The job directory used 31,236 KiB; no heavyweight product build was started.

RESULT.json and STARTED.json retain the exact compiler command, source/helper/driver hashes and time. CONTROLS.json and runtime.log retain the original eight results. Readiness.swift and Controls.swift retain the actual compiled inputs. EVIDENCE.json binds the two tracked harness postimages and copied evidence bytes.

## Acceptance boundary

These results validate only the new test readiness witness. They are not an app build, signed-extension check, native Spotlight/Quick Look run, Native116 pass, or TestFlight release. The actual R4 tests must still execute against the source-bound installed host and original extensions, with existing independent source assertions and zero-skip guards. No historical 18-case portable or Xcode String Symbols 81 check was rerun.

Retained runtime directory: /Users/m1/builds/otz-final03-spotlight-readiness-20261203.
