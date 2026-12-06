# Original group-location boundary for the isolated G4 runtime

## Observed original full compilation

Mac1 native-attempt04 compiled the complete current original Store, Repository, SQLite, local persistence/session, SaveAttempt, Environment, Storage and FileLease closure successfully with Swift 6 strict concurrency. Compile exit0,103.294567208s, sourcee58eda6a58c0c8d9ac412ba0b78165c39ab1fe05.

- Failed-runtime RESULT: /Users/m1/builds/otz-g4-save-recovery-native-e4c21e0a/evidence/native-attempt04/RESULT.json
- RESULT SHA256:5897c429f657487300ea69b2918a77061b3fb2aa64bc9cf05558812bb360e75c
- Compiled binary SHA256:90dd2f458f7633dc78b6da8aba0a8d55b7017c842343224e08852a5b032cea54
- Actual closure:2026-12-06T17:41:01.897043Z.
- New runtime cases executed:0. Native UI/SDK capture:0.
- The unchanged eight close controls were reused from attempt03, not executed again.

## Why the protection guard stopped runtime

FileManager.containerURL resolved the real application group even for the standalone macOS fixture. Runtime therefore stopped before creating its first fixture database. This was a necessary safety boundary: Environment.connectionLifetime delegates to Storage.connectionLease when storage is nonnil; that method creates its shared FileLease before reading/validating any published folder. FileLease creates the group parent directory and opens connections.lock with O_CREAT|O_RDWR. A fixture database outside that group does not avoid this write.

The original failed execution/log is retained. No live group store, file lease, migration or user database was exercised by that failed runtime.

## Correct explicit component scope

The next runtime uses an explicitly generated group-location boundary rooted at the new owned-fixtures/SharedUserData directory. The original isExtension and connectionLifetime declarations are extracted byte-for-byte and bound to their complete source hash. Complete original Storage, FileLease, Repository, SQLite, persistence, ledger, Store and Session remain unchanged.

The platform group resolver is not called. Exact platform identifiers remain recorded in the inputs. This is not signed AppGroup, extension-process, migration or native application acceptance. It is an isolated Foundation host-save control using the actual original file-lease and persistence implementations.

The14 recovery case bodies/assertions are byte-identical to attempt04 (prefixSHA2564030c4a18e781cc4a0a281786888c0a126c9aa9c890127b084a02c47d5bf38c0). The runtime entry guard now requires the exact isolated root, and the completed output must show that the original scoped connections.lock was actually created. No product source, timeout, source/revision check or workload assertion changed. The temporary unused catalog activation boundary is no longer needed by this scope.
