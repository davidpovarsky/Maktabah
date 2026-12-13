# Original Reader snapshot and selection validation

Owner: Reut under Ariel, conversation conv-1e6cdadff974452ebeaf152dab0f0728.
This is an isolated source candidate with **SOURCE / Swift component PASS 36/36**
from the actual run on 2026-12-13 at 05:23:10–05:23:16 UTC. See
SNAPSHOT-RESULT.md and the raw run/closure receipts. App BUILD, Native, Physical
and TestFlight remain **NOT_RUN**. The separate Capture25 component is not
included in this packet and inherits no acceptance from these DTO checks.

## Product slice

The new downstream file
Source/Otzaria/Reading/OtzariaReaderStudySnapshot.swift validates a local value
snapshot using the original OtzariaReaderSourceAnchor. It checks native book
and locator identity, exact UTF-8 render/version bytes, original displayed-text
fingerprint, and bounded UTF-16 selection. It rejects surrogate-pair splits,
negative/overflowing ranges, and offsets above the existing StudyShareSelection
limit of 10,000,000. Combining marks are not normalized or silently expanded.

The snapshot has a private initializer and no Codable conformance. It conveys
no live-reader, managed-source, session, sharing-rights, or navigation authority.
A valid decoded anchor can pass DTO checks; the fixture demonstrates this
explicit limitation. There is no namespace, wire serializer, CommunicationKit
dependency, UI/annotation mutation, PBX registration, provider, or transfer.

The selected text and source metadata remain local. A future wire adapter must
obtain actual publication/source evidence before using this data. Rights remain
unknown without the original authority; this type grants none.

selectedRange means SOURCE/backend-render UTF16 offsets in contentText.
ReaderViewModel.fetchSelectedRange returns UITextView DISPLAY UTF16 offsets;
the original renderer must map those before a native owner can use this DTO.
No native selection, scene or visibility is obtained by this validator.

## Original source and focused fixture

The original whole SourceAnchor file is copied verbatim from product
3b6f6051ee515c215afccb0bf22b55b0ead8a8d3, blob
0feb8a1c2f8fff6d74982364afb6fdb2db564b9b. On the Mac component check its existing
iOS-only service is excluded by its original platform condition. No source
method is replaced. The model fragments are exact original declarations from
LibraryBackendModels.swift blob 3c121c137f133fbeae5ef9548e2ad369a84273ff and
LibraryBackendProtocols.swift blob 78f7a23925fb5f5e733c94ec2d81ab462bfc2503.
The fragment assembly changes no declaration.

The 36-case Swift fixture exercises actual original fingerprint and version
behavior, not a Python/Node replacement. It covers exact/mismatched source,
Unicode-equivalent strings with different bytes, nil/exact versions, BiDi,
Hebrew marks, emoji/surrogates, arithmetic bounds, and the actual 10M limit.
One 10,000,001-byte string is kept in memory for that last boundary; no large
file or content transfer is created.

acceptance/run_checks.py uses the admitted original Apple compiler/SDK with
explicit -swift-version 5, -j 1, a private module cache, compile deadline 45s,
and run deadline 10s. It installs/downloads nothing. A separate finite guard
must enforce whole-phase/RSS/new-disk budgets and original owner/capacity gates.
PINS.json binds the inputs. No Mac allocation is currently claimed.

## Live capture connection: source boundary remains separate

At published intake ab9cd74cd4d4fc37e4333110427c751adf93c022,
ReaderViewModel.swift blob be2c9e8320efd0bc39ac5e16873f15ee25367e3a exposes
read-only loadedBackendContentToken and loadedBackendTextVersion, plus
hasCurrentBackendContent and contentLoadCoordinator. The token carries its
original UUID and generation; this permits exact post-await checks and rejects
A-to-B-to-A replacement. Reusing only book/title/hash equality would not.

Reader+Content.swift currently obtains a managed source observation before the
original BackendCoordinator section read, prepares its original render model,
calls OtzariaReaderSourceAnchorService.capture under that observation, and
publishes the anchor after the original request/generation fences. The
observation is local to that task and is not retained on ReaderViewModel.
Consequently this new pure DTO validator cannot claim that original observation.

The minimally scoped live capture entry belongs in a separate Reader/Core
extension, with no caller-provided source text or forged observation. It must:

1. Retain the completed original reader publication, original initial-content
   observation, loaded token, original book, locator/version and render model.
   Native selection requires its own original scene/view/render witness; a
   publication-only capture passes selectedRange=nil.
2. Obtain a new original managed-source observation, perform an original
   section read and render under it, then use the original capture service.
   This creates fresh engine evidence rather than hashing text supplied by a
   caller. Compare that fresh source and render exactly with the displayed
   publication, including corpus/book/global line, unit/render mode and bytes.
3. Recheck the same original token/current publication after each await and
   cancellation boundary. Validate the source observation after original reads.
4. Retain the actual observation and token in a process-local capture object;
   revalidate them at the original effect/consumer boundary. Never decode this
   object or substitute an externally supplied boolean for evidence.

The separate OtzariaReaderStudyCapture.swift source has been written and peer
reviewed, with25 component cases prepared. It is excluded from this packet;
no live capture implementation or acceptance is claimed by Snapshot36.
It is distinct from a visible navigation receipt and does not authorize
sharing, annotations or rights. UI/follow behavior stays with Ariel/Orly and
existing original authorization.

## Pending external contract

Proposal story 1221443177865409 and personal pointer 1221443083225152 ask Orly
to ACK/delta the new exporter namespace/framing. PR137 was reread at
d0d10e0540553f015df0c5fbdfebebec979d992e; StudyAnchor/StudyShareContract/
ContentAvailability blobs are identical to a789ec61.

The sibling framing-vectors.json, generate_vectors.py and verify_vectors.mjs
are **draft synthetic representation checks only**, not a committed namespace
or Swift acceptance. Python/Node agreed on four vectors (40 equality and four
byte-distinction assertions). Their approval status remains pending and they
are excluded from the product slice.
