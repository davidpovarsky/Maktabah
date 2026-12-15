# Exact UTF-8 provider identity — 2026-12-14

The approved provider contract (Asana ACK 1221450477915217, proposal
1221443177865409) requires exact UTF-8 identity and preserves original bytes.
The accepted Reader snapshot/capture source at 1e866157 already compares bytes.

CommunicationKit's resolver instead used synthesized Swift `Equatable` for
`StudySharedSource` and ordinary `String ==` for locations and mapped
engine/book/edition IDs. Canonically equivalent Unicode strings could therefore
be accepted as the same source despite different UTF-8 identifiers.

Only the resolver and its tests change. Source identity now compares all five
source fields and location as UTF-8 byte sequences. Edition mappings require the
same exact engine/book IDs and a distinct exact edition ID. No normalization,
trimming, case conversion, wire/schema/API change or Reader rewrite is included.
The provider protocol comment also records that original reader observations and
handle authorization must still be current.

## Executed evidence

The exact unmodified `ContentAvailability.swift` from parent commit
2825c6d841b40ce75a5d3cebd22cd16c01410785 was tested first with the added tests:

- Red: 13 tests, 4 failed test cases with 11 expected assertion failures;
  exit 1, 8.926 seconds.
- Corrected source: the same 13 tests passed, none skipped;
  exit 0, 4.215 seconds.
- Five added tests cover UTF-8 identity in each Unicode-capable source field,
  location equality across local/mapping/remote/transfer facts, mapped engine/book
  identity, explicit mappings between canonically equivalent edition IDs with
  different bytes, and a local-only policy with no remote/transfer fallback.
- All eight existing resolver tests also ran: expiry after async lookup,
  cancellation before lookup, exact local zero transfer, mismatched edition,
  verified selection mapping, remote origin/expiry and transfer consent/rights.
- Remote and transfer values here are inert local fixtures. No network retrieval,
  transfer or message occurred.

The existing isolated Mac2 harness was reused; exact source and fixture hashes,
commands and log hashes are in `result.json`. Its measured size was
129,744,896 bytes, with 23,735,197,696 bytes available on the host.

For a red reproduction, put the added test file into an isolated package with
the parent commit's original resolver source. For green, use this commit's
source. The standalone package manifest is retained at
`../canonical-refresh-20261214/PortablePackage.swift`; copy the files listed in
this receipt preserving their paths and select `ContentAvailabilityTests`.

## Remaining integration boundary

The native Otzaria consumer still belongs to its original Reader owners. It must
capture and revalidate through the accepted Reader APIs, create only the approved
framed identities, return local availability only, leave editionMapping/remote/
transfer nil, use maxTransferBytes=0 and keep unknown rights ungranted. The generic
resolver's independently verified mapping functionality does not enable mapping
for that local-only consumer. Original scene/view/render/menu witnesses and
action authorization must be checked again at actual handle use.

This result validates the portable resolver only. It is not live Reader/provider,
LiveKit, application, production-auth, physical-device, signing or release
acceptance. Existing SDK/RTC evidence retains its original source scope.
