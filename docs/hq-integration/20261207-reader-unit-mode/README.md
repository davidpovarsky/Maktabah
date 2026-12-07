# Original Reader unit-mode publication

Product commit: `8b167b69c74538cfaef16afbdb16200f1a0372b2`. Base: `7e9909992589ce51a06dc3937a110fb9235f3a84`. Branch: `otz/reader-unit-mode-9227dcfc`.

## Reproduced and corrected

The existing Otzaria unit action used the legacy connection after a qualified backend load. Its numeric currentContentId is then an original identity-registry surrogate, so that read does not represent the source line and does not refresh the original retained publication. The action now keeps the current qualified destination (including a pending navigation target) and calls the existing backend loader. If that destination is unavailable, the existing fetchContentById registry/resolver route owns resolution. The same original invocation coordinator owns replacement, cancellation, selected edition and final publication. The legacy path stays unchanged; stale/foreign source entry is refused.

The original Otzaria mapper can correctly return a paragraph/chapter beginning before the requested line. The private retained-content predicate previously required their locators to be identical, leaving Study unable to accept that loaded source. It now accepts this Otzaria case only when the actual returned original segments contain the exact requested locator, the returned section and content share a locator, and backend/work, token, edition, content ID and text remain current. Sefaria retains exact section equality. No token or publication owner is replaced.

## Qualified Apple component result

The identical fixed95 assertions ran once before and once after the product correction under Apple Swift6.4.2 and macOS27.2 SDK on Mac1. Original baseline:63passed32failed; compile0/runtime1. Candidate:95passed0failed; compile0/runtime0. Both had zero setup errors, empty compiler/runtime stderr, zero held provider callbacks, a quiescent original identity persistence queue and an emptied disposable defaults suite. Both original mac_storage leases closed with zero remaining reservation.

Two of37 bound inputs differ: the two allocated product files. All35 other inputs and the exact fixture/generated controls are identical. Tests cover all six line/paragraph/chapter changes, negative registry IDs, destination recovery, a held old callback released after a newer mode request, inactive/missing/foreign readers, preserved legacy behavior, original unit normalization, retired requests, foreign work, missing requested line and changed displayed text.

Whole original Reader+Content, request coordinator, identity registry/SQLite, TOC/model dependencies and exact original Reader publication declarations execute. The actual original Otzaria mapper constructs the sections. Provider rows, transport, bridge preference, legacy read port and remaining UI carrier are explicit fixture boundaries. This does not attest real corpus queries, mounted iOS UI, Study19+3, device acceptance, SDK Release, archive or TestFlight. Those gates remain with the main execution owners.

## Evidence and reuse

`NATIVE-RAW.tgz` preserves both raw attempts, all original/generated inputs, immutable packet manifests, exact commands, result/observation logs, binaries and admission/lease evidence. `RAW-MANIFEST.json` records every SHA-256 and complete archive readback. The32 baseline failures remain original. Accepted visibility42/328 and column51,676/202,662 suites were not replayed.

The final fixture preparer also recognizes the build-owner relocation of the unchanged shared TOC selection type. It compiles that original type once; no duplicate declaration is introduced. Static re-preparation produced byte-identical compiled inputs and controls to the successful candidate, so no runtime replay was warranted. Those receipts remain bound to their exact original driver.

See OWNERSHIP.md and the live upstream/GitHub comparison for the narrowly unavoidable private downstream predicate in upstream-owned ReaderViewModel.swift.
