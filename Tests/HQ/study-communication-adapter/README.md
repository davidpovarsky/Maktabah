# Original reader descriptor to CommunicationKit

## Change and API

`Source/Otzaria/Reading/OtzariaStudyCommunicationAdapter.swift` is a value-only
host bridge over the original `OtzariaStudySourceDescriptor`. It imports
`iTorahCommunicationKit` and returns the original SDK types:

- `sharedSource(from: OtzariaStudySourceDescriptor) throws -> StudySharedSource`
- `anchor(from: OtzariaStudySourceDescriptor) throws -> StudyShareAnchor`

The bridge preserves the descriptor's five source fields and location exactly.
It uses the original SDK constructors and `isValid` validation. The anchor has
content type `text`; selection, document/file/page, commentary, layout, tab,
scroll and pointer remain absent. The API accepts no caller-supplied selection,
currentness flag, permission or navigation destination.

The descriptor is a historical value. Publishing or using the anchor still
requires the original host capture/view witness and action authorization.
This bridge supplies no availability, rights, provider, navigation or task.
Unfollow/cancellation behavior remains in the original adapter and host:
cancel pending work, retain the current page, and return to an existing private
tab only through an explicit user action.

## Exact source and ownership

Host base: `a0269da84537effbcac2f51ba55a2888bdd193e1` (PR143).
Descriptor product SHA-256:
`d7b83c7c23243e8ba8cadc803083ef0edfca34c6c4f48feee78abd95217955b7`.
Ariel's subsequent `4a1877551195004ff6ae6d63ec5a47bb609f41fa` only repairs
his test driver's CoreGraphics import; the descriptor product is unchanged.

SDK contract input: `b4e88b876e400cd77da295cce345376fc5b15ad0`,
`Vendor/iTorahCommunicationKit/Sources/iTorahCommunicationKit/StudyShareContract.swift`,
SHA-256 `885cf5b1ad26f2373d6cec4200f0fb771019d8b5105bd355405d3bae624112b0`.
No SDK source is copied into this host change or repinned.

| Files | Ownership | Change |
| --- | --- | --- |
| New OtzariaStudyCommunicationAdapter.swift | Downstream Otzaria host integration | Add the original-type value bridge |
| This test directory | Downstream component verification | Three checks and source-bound evidence |
| Descriptor, Snapshot, SourceAnchor, LibraryBackend source | Original host inputs | Unchanged |
| CommunicationKit contract | Original SDK input | Unchanged; compiled in the isolated check only |
| Upstream UI, PBX, package manifests/locks | Original integration owners | No change |

The observed upstream HEAD was `4cd8171d38be4260e00472908ff9a989868a5e37`;
the merge base is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
No upstream sync or merge was performed.

## Focused checks actually executed

Apple Swift 6.4 (`swiftlang-6.4.0.34.1 clang-2100.3.34.1`), macOS arm64,
Swift language mode 5. The original SDK contract file was compiled as a small
module, and the adapter imported that module. This verifies the real type/API
boundary of that contract file, not the full SDK package or LiveKit.

`AdapterChecks.swift` uses the complete original LibraryBackend models and
protocols, SourceAnchor, Snapshot and descriptor files. It introduces no source
model, UIKit port, geometry conformance stub or SDK substitute.

| Check | Result |
| --- | --- |
| Descriptor identity survives the adapter and original SDK event encode/decode | PASS |
| A historical snapshot's valid selection does not acquire wire selection or reader capabilities | PASS |
| Two descriptors retain independent identities across successive mappings | PASS |

There are **3/3 adapter checks**, not an execution of Ariel's 18 descriptor
vectors or 12 identity comparisons. `DescriptorChecks.swift` and
`verify_vectors.mjs` were not run here.

Attempt01 at 2026-12-14 01:45:36 UTC compiled the original SDK contract
successfully, then failed while compiling the original SourceAnchor because
the component driver did not import CoreGraphics for CGPoint Equatable.
**Zero adapter checks ran in that attempt.** The raw failure is retained.

The only correction was `import CoreGraphics` in this test driver, using the
original Apple overlay. Product and original input bytes did not change.
Attempt02 at 01:47:03 UTC compiled the component and passed all three checks.
It reused the successful exact SDK object/module from Attempt01; it did not
recompile that input. Artifact hashes and commands are recorded in RUN.json.

- Attempt02 compile: 4.060 seconds, maximum resident set 216,154,112 bytes.
- Attempt02 check execution: 0.308 seconds, exit 0.
- SDK module first compile: 3.754 seconds, maximum resident set 287,522,816 bytes.
- Retained harness at independent closure: 34,611,086 bytes.
- All eight inputs in each attempt remained byte-identical after execution.
- Four process groups were absent both at completion and in the independent
  closure observation at 01:48:00 UTC.

## Reproduction and evidence

`SOURCE-INPUTS.json` pins the complete current inputs by original Git ref,
path, Git blob and SHA-256. Materialize those exact inputs into a private
directory. Compile StudyShareContract.swift as the
`iTorahCommunicationKit` module, then compile the seven host/adapter/driver
files against it. Execute the binary with a new output JSON path.

The full exact commands are in `evidence/attempt01/RUN.json` and
`evidence/attempt02/RUN.json`. The first command is the SDK module step; the
second attempt records the reused artifact hashes. The driver includes the
real CoreGraphics import. Keep the output path new to preserve previous runs.

The evidence directory retains both attempts' input manifests, logs,
preflights, measured results, the one-line dependency patch and CLOSURE.json.
No original descriptor vector acceptance is claimed from these three checks.
Raw compiler-log and patch whitespace is retained exactly. An unfiltered
Git whitespace check reports those evidence lines; product, driver, README
and current input manifest pass the focused whitespace check.

## Remaining integration

The host's original SDK dependency and build membership must be connected by
the coordinated Codex integration. This change adds no PBX registration and
does not make the current app target consume the new file automatically.

Actual capture/view/action lifetime, local provider handles, rights and
navigation remain separate original-host integrations. Full SDK, iOS app,
live Reader/Room, physical-device and TestFlight acceptance were not run.

Coordination: Asana proposal1221443177865409; ACK1221450477915217;
source delivery1221451478712661; adapter scope1221451857246983;
Ariel ACK1221452016079330.
