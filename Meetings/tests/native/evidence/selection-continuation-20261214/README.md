# Study selection continuation regression — 2026-12-14

Capability RPC completion and capability lookup completion previously rechecked
only the selected anchor. Reader resolution also checked the share ID, but not
the exact event or presenter epoch. A later canonical selection could therefore
reuse the same anchor while an older operation was still being resolved.

The adapter now retains its validated canonical snapshot before each await.
Completion requires the same room, presenter, presenter epoch, sequence and exact
`StudyPersistedShare`, including its event ID and share ID. Reader completion also
requires that follow is currently enabled and the expected anchor is still
visible. Existing generation, cancellation, admission, expiry and capability
consent checks remain in the adapter. These checks compare the latest state the
adapter has observed; they do not claim an additional server round trip at
completion or an atomic remote permission transaction.

The existing `StudyCanonicalMember`, `StudyPersistedShare` and
`StudyCanonicalRoomState` declarations were moved unchanged from the LiveKit
adapter file into `StudyCanonicalState.swift`. Their module, public API and wire
keys remain unchanged. The exact relocated declaration bytes were compared with
the previous commit; the receipt records the digest. The new predicates are
internal and shared by the existing adapter paths.

## Actual validation

The isolated Mac2 Foundation/CryptoKit harness from the preceding delivery was
reused with exact copied production source. No third-party dependency was added,
downloaded or substituted.

- Original continuation predicates extracted into the production DTO: 8 tests
  executed, 5 failed cases with 7 expected assertion failures; exit 1, 6.344 seconds.
- Corrected predicates, same tests: 8 passed, none skipped; exit 0, 3.283 seconds.
- Cases cover a new event at the same anchor, renewed/reassigned presenter epochs,
  replaced share IDs, revocation, delayed reader completion, current follow
  opt-out/private reading, harmless expiry refresh, and unchanged wire/admission
  behavior.
- The tests exercise the actual completion predicates against captured and
  superseding canonical state. They are not live asynchronous RPC or application
  tests.
- The updated native adapter source also passed `swiftc -frontend -parse`.
  This is syntax validation only, not a LiveKit module typecheck.
- Harness size at evidence capture: 128,651,264 bytes. Mac2 available disk:
  25,316,511,744 bytes.

`result.json` contains exact commands, source/log hashes, counts and scope.
The pre-fix patch restores the extracted original comparison predicates for an
isolated reproduction with `git apply --unidiff-zero`; it must not be applied
to accepted source. Use the
standalone package manifest in `../canonical-refresh-20261214/PortablePackage.swift`
with the files listed in this receipt, and select `StudyCanonicalStateTests`.

No full SDK/application build, RTC exchange, physical-device, production-auth,
signing, distribution or TestFlight acceptance is asserted. Those remain with
the coordinated integration route. The first delivery's reducer evidence remains
valid for its unchanged exact source hashes.
