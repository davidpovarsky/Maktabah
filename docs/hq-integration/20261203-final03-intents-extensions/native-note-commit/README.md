# Native original note transactions — OTZ-FINAL-03

## Result and scope

On Mac 1, Xcode 27A266a / Apple Swift 6.4 compiled the actual current ActionCore with the recovered original native mutation entry. The selected original UserDataMutationTests suite executed 14 tests with zero failures. It uses explicit engine ports and validates authorization, budget, preparation cancellation/deadline, source-generation/epoch checks and the final synchronous commit boundary. It is not a complete ActionCore-suite run.

The original Darwin note-commit acceptance runner then executed its 10 original assertion groups successfully against the actual SQLiteDatabase, AnnotationRepository, AnnotationExchangeIdentity, SyncPendingStore, original connection lifetime and MaktabahOriginalNoteCommit. It verifies real SQL transactions, note/tags/identity/sync queue/receipt atomicity, replay without duplicate writes or resurrecting deleted notes, later-edit preservation, conflict rejection, cancellation rollback, injected SQLite failure rollback, retired connection rejection and real child-process cold replay (PID 64554).

This executable used only owned disposable temporary databases. The original harness retains explicit unexercised display/alert and unrelated tag/rich-editor declaration boundaries. It does not prove iOS extension process execution, access to the production App Groups, signing, Siri, Share UI, scene routing, device behavior or rich document editing. Those remain separate native acceptance gates.

## Exact source and reuse

- Current Core/source integration: 2be4349e9a8a7e4b3db1363627afe34509fc4c00, derived from verified 1642d47a25b9ea34d6743b71fad3f046654dcbc4.
- Final runner source: 11e1fa2cc7d7de61ddfdf63a994c770e6d3139ff. The only runner adaptation replaces the former ReusableFunc.swift collection dependency with the actual extracted Core/Collections/Array+Chunked.swift. No test assertion or production implementation was replaced.
- Original harness and mutation API donor: cf1557d2e4a6a5509a0b5ad17c324709058ea6b2.
- All initial/final selected source hashes are in SOURCE.initial.json and SOURCE.json; final validation found no source changes. The warm 495f23ec Core cache was inspected and rejected because its production source differs. The newly built exact Core was then reused for all note-harness compilation attempts; its 14 tests ran only once.
- No existing original 18/18 portable suite was rerun.

## Commands and retained evidence

Mac workspace: /Users/m1/builds/Maktabah-final03-2be4349e-note-commit.

`xcrun swift test --package-path Source/Otzaria/Actions --scratch-path core-build --filter UserDataMutationTests`

`python3 Tests/HQ/system-integration/writes/run_note_commits.py --core-build core-build`

Actual full commands, exit codes, timings and source identity are in RESULT.json and NATIVE-RESULT.json. The former preserves the intermediate state (Core PASS, first note compile FAIL); NATIVE-RESULT.json is the final note result. Do not treat the intermediate aggregate passed:false as the final outcome or erase it.

The first connector execution was interrupted at 20 seconds during compilation before any test ran. Incremental compilation resumed using the same owned build directory. The first note compile identified the current extracted Array.chunked dependency. The next compile showed that the old ReusableFunc.swift file now contains app UI rather than the collection helper; replacing that obsolete dependency with its actual extracted source resolved the closure. Both failure logs remain intact. No runtime assertion was weakened and no native transaction run failed before the final successful execution.

Core pass log SHA256: 92a890bd7f9e1c55fdfaa0f13d7fd5d11957b699b8dd6feffc229c4878ee8388.

Native transaction pass log SHA256: b590639e9d10aaff2e7d21a084c1f619697a31011a34661b6cb5994bc35b1a1d.

The Mac evidence archive SHA256 is d0cc1cbdba8985070af94d059a341f398c9580fa8737c9672482b790456956e9. Its twelve members were hash-verified while transferring into this directory. No build products, credentials, private keys, profile material or user databases were transferred.
