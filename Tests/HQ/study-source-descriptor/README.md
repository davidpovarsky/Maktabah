# Original Otzaria reader to Meetings source descriptor

This tests the pure descriptor authorized in the original Meetings proposal
Asana `1221443177865409` and ACK `1221450477915217`. It uses the original
`OtzariaReaderStudySnapshot` validator and full original source files, not a
replacement reader, source-anchor model, SDK, or wire format.

## Inputs and boundaries

- Host source: `bac73d06ff259e82f985f1448f8faeb51e98a897`.
- Original CommunicationKit contract and TypeScript protocol:
  `b4e88b876e400cd77da295cce345376fc5b15ad0`.
- Full original host files: LibraryBackendModels, LibraryBackendProtocols,
  OtzariaReaderSourceAnchor, and OtzariaReaderStudySnapshot.
- Full original SDK file: StudyShareContract.swift.
- New product: OtzariaStudySourceDescriptor.swift.
- New driver: DescriptorChecks.swift.

The Apple component compiles these seven complete files on macOS. The original
iOS-only source-capture service stays behind its original platform conditional.
No UIKit ports or shadow source models are introduced. This component does not
execute the actual reader, a network provider, an entitlement, a permission
grant, the iOS app, or TestFlight. It does not repeat the prior Snapshot36,
Capture25, Share55, or full app acceptance suites.

The driver explicitly imports the original CoreGraphics overlay. Its
CGPoint: Equatable conformance is required by the unrelated restoration DTO
in the complete original SourceAnchor file. Attempt01 omitted this dependency,
failed compilation and did not execute the tests. Attempt02 adds only this
import to the Swift driver; product, original inputs and assertions are
unchanged. This is the same dependency repair documented in the original
`docs/verification/2026-12-13-ariel-study-snapshot/SNAPSHOT-RESULT.md` and its
accepted full-source fixture. No replacement conformance is supplied.

## Oracle

VECTORS.json contains 18 fixed independent Python reference vectors for the
approved UTF-8 byte-length framing, canonical decimal strings, sorted location
JSON and unpadded base64url. The Node verifier independently recomputes these
vectors and validates them with the unchanged original TypeScript contract.
DescriptorChecks.swift executes the new product against those fixed vectors,
performs 12 identity comparisons, and uses the original Swift SDK validator and
event encoder/decoder. Its actual output is then decoded by the original
TypeScript contract. A Node-only pass is not a Swift product pass.

Inputs cover exact Hebrew and combining Unicode, fields with ambiguous plain
concatenation, absent versus explicit empty versions, rendering and unit mode,
global line identity, ordinal hints, 64-bit IDs above JavaScript's safe-integer
range, text line endings, whitespace, case, archive and work identity.

## Product integration

The new descriptor is a pure internal value with a private initializer. Its
only factory accepts an already validated original snapshot. It is not Codable
and does not create StudyShareAnchor or claim availability. The actual host
must independently revalidate the original capture and view witness after
each await, then adapt these fields using the original SDK. Selection remains
absent until an actual source-range mapping is supported. Edition mapping,
remote lookup, transfer, and rights are not inferred.

This first source slice deliberately does not register new app build inputs or
repin a provider SDK. Codex/Meetings integration remains subject to the original
source approval and app acceptance gates. Unfollow retains the current page and
cancels pending work; return to a surviving private tab is an explicit user
action in the host, not an action of this mapper.

## Verification commands

Materialize the exact full original source files from the named Git commits,
retain their byte and Git-blob hashes, and compile them with the two new Swift
files. Run the resulting binary with VECTORS.json and a new output JSON path.
The Apple owner must retain the complete command, source manifest, logs,
resource observations, result and independent process closure.

Run the cross-language check with Node 24, passing the unchanged original
Meetings/packages/communication-core/index.ts as the second argument:

```sh
node verify_vectors.mjs VECTORS.json /absolute/original/index.ts /absolute/swift-output.json
```

The original finite Apple component envelope for this new slice is 512 MiB RAM,
128 MiB new disk, 120 seconds whole work, 45 seconds compilation and 5 seconds
execution. This is a new forecast, not a reservation or a recorded measurement.
Fresh joined host capacity and independent closure are required.
