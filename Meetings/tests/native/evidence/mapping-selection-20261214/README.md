# Selection mapping parity — 2026-12-14

The original TypeScript `hasExactSelectionMap` requires both mapping selections
to be absent when the selected anchor has no selection. Swift checked
`fromSelection == anchor.selection`, but its OR condition skipped all checks on
`mappedSelection` when the anchor selection was nil. It could return a new range,
including an invalid negative range, despite no source selection.

One resolver condition now matches the existing TypeScript contract: an absent
source selection requires an absent mapped selection; a present source selection
requires the already validated exact mapping and a valid target range. There is
no new policy, wire change, provider implementation or Reader edit.

## Actual evidence

The unmodified parent resolver at f26c4b68141c46ea79f4fac470c6c351984fb449 was
executed with one regression test containing valid and invalid invented ranges,
plus two existing controls for valid selected and unselected mapping:

- Red: 3 tests executed, 1 failed case with 2 expected assertion failures;
  exit 1, 3.273 seconds.
- Corrected source: 3 passed, none skipped; exit 0, 77.426 seconds including
  compilation and test startup. XCTest itself took 0.010 seconds.
- Existing controls prove that a valid explicit selected mapping still succeeds,
  and an explicit edition mapping with no selection remains valid.

`result.json` pins the TypeScript blob, tested Swift source/fixture hashes,
commands and log digests. The same isolated Mac2 Foundation/CryptoKit harness
was reused without fetching dependencies. To reproduce red, use the added test
with the parent resolver; for green, use the corrected resolver. The manifest
is `../canonical-refresh-20261214/PortablePackage.swift`.

This is portable resolver policy validation. It is not native SDK/LiveKit,
application, actual Reader, production-auth, physical-device or release acceptance.
The previous UTF-8 suite's results remain attached to its original commit; this
run specifically validates the one changed mapping predicate and its controls.
