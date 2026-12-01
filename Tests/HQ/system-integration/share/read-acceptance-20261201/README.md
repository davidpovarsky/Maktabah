# Genuine Safari Read Share journeys

Source commit: 4bc85dbde241acc999f663fcfddfaaec6f4e3da4.
Parent: e45390397998bb5735e842279d9e0c05bd8050fb, an exact source-equivalent cherry-pick of5144daa17ffe117ea046648a33ee60faed67d0fe onto5053e3c90b31f357d431ce563b986ed65c2bfa8e.

## Added original-host tests

- SystemIntegrationShareAcceptanceTests/testReadShareReadsOriginalContentsAndReturnsSourceToSafariWithoutOpeningApp
- SystemIntegrationShareAcceptanceTests/testReadShareReadsOriginalRelatedSourceAndReturnsItToSafariWithoutOpeningApp
- SystemIntegrationShareAcceptanceTests/testReadShareCancelPreservesForeignHostWithoutOpeningApp

The tests use the actual existing Safari loopback page, installed extension activity navigation, original compact controls and original native backend witnesses. They verify the received author text before replacing the query. Contents and related entries use canonical source-entry IDs and the exact original bounded segment's renderer ID. Cancellation retains the real Safari host, keeps the containing app terminated, and verifies unchanged original note/receipt counts.

Each Copy journey first primes the real clipboard through Safari's existing returned-source textarea: type a current host-token sentinel, native Copy, clear, then Paste and require exact sentinel bytes. It clears the textarea and restores the authored note's DOM selection through the existing foreignSelect button before Share. After explicit Copy, it clears the output before Paste, requires exact original compact UTF8 source bytes, and refuses the sentinel. No direct UIPasteboard read, guessed Notes selector or fake UI host is used.

## Independent native compact witness

The original NativeTests exporter adds optional compact data to contents.read and related.read, leaving existing R2 text/locator contracts unchanged. Fields: locator, mode, rawSourceSHA256, text, sourceSHA256, projectedText, projectedSHA256.

These values come from the actual original coordinator section and LibraryTextSectionWindow segment, original LibraryPresentationPolicy, and original DirectionalProjection. The mode is observed from TextViewState.shared.readerTextMode and must actually be source. It does not set or override a live mode. Runtime decoding binds the optional fields to the original provenance, exact original segment identity/source bytes and digest pairs; the Read Share journeys require the compact witness.

Existing source preparation is explicit: run_phase.py at5053 line312 supplies -libraryReaderTextMode.v1 source. The original prepareRuntime launch uses the same argument. MaktabahSystemDefaults publishes this original preference key and applies its App Group projection in extensions; MaktabahSystemAppearance then reloads TextViewState before rendering. The exported witness and actual displayed bytes still have to agree.

## Cumulative capability

The .read test route uses one actual admitted Share principal/display title. R3/R4 use the standalone Read principal; R5/R6 use the Save principal containing the same reader. The four-file product818e301111e67ee08c73a33363227465de0d0d8b retains Copy in Save's existing source-actions menu. No phase skip or relabeling of Save as a different principal is introduced.

The selector successor is owned by the security agent, not this commit. Agreed bounds are300 seconds each for contents/related and240 for cancellation, all three backends. The historical43 selector binding remains historical until the separate52-invocation successor is sealed.

## Verification and limits

SWIFT-PARSE-v2.json is the actual final three-file Swift6.4.3 frontend syntax PASS at22:57:11 UTC. It is not Apple SDK typechecking or native execution. SOURCE-PREPARED-v2.json binds exact final source bytes; MODE-CLOSURE.json records the unchanged original preference path. Security reviewed the original API/target membership and identified the stale-clipboard risk, which the final source closes.

Actual new Safari tests executed:0. Actual Notes tests executed:0. No fabricated native or signed-build acceptance. Native exporter/build, contents/related/copy/cancel across three original engines, real Notes AX acquisition and iPhone/iPad checks remain with the coordinated native owner.

## Intake

Apply the three-file source delta after the exact R2 runtime source5053/94bf and5144-equivalent input assertion. Current preimages are recorded in SOURCE-PREPARED.json. Prerequisites also include original R3 Read target66bb, principal admission378cea, and Save+Copy818 for later stages. Preserve peer work; do not import the cumulative branch tree wholesale into an unrelated integration root.

Retained evidence directory:
/mnt/development/projects/otzaria-portable-source-stage-20261201/handoff/OTZ-PRO01-R3ReadShareAcceptance-20261201
