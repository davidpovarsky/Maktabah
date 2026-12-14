# Canonical Study refresh regression — 2026-12-14

The local-presenter branch of the native adapter ignored the acceptance result
from `recordLocal`. With follow enabled, each identical canonical poll scheduled
another reader resolution. With follow disabled and an initially empty private
reader, the branch also populated `visibleAnchor` before restoring only non-nil
private anchors.

The adapter now calls `StudyShareSyncState.receiveCanonical`. The existing reducer
owns all validation, event-ID and UInt64 sequence rejection. Canonical refresh
navigates only for an accepted event while following; deliberate `recordLocal`
publication keeps its previous behavior. No wire schema, presenter authority,
LiveKit Room lifecycle or engine changes are included.

## Executed evidence

Mac2, Apple Swift 6.4, Swift 5 language mode, deployment macOS 13. Exact production
`StudyShareContract.swift` and `StudyAnchor.swift`, exact XCTest source and the
existing SHA-checked fixture were copied into an isolated dependency-free package.
All source SHA-256 values were verified against the Google Cloud worktree.

- Before fixing the policy: 8 tests executed, 5 failed test cases with 8 expected
  assertion failures, and 3 passing cases; exit 1, 112.309 seconds including the
  cold compiler build.
- After fixing the policy: the same 8 tests passed, none skipped; exit 0,
  3.966 seconds.
- Six added tests cover accepted-only canonical navigation, duplicates and stale
  sequences, an empty private reader, independent reading and follow changes,
  remote-to-local presenter epochs, revocation replay, and unchanged deliberate
  local publication. Two existing reducer tests were also selected.
- The retained harness occupied 128,655,360 bytes after the first run. No shared
  mutable compiler cache or previous native build workspace was used.

`result.json` records exact commands, file/log hashes and disk observations.
`pre-fix-policy.patch` changes the corrected reducer back to the adapter's
extracted original policy so the failing test can be reproduced in an isolated
checkout. It is evidence only, not a patch to apply to the accepted source.

## Reproduction

Copy the five files recorded in `preFixFileSHA256` from
`Vendor/iTorahCommunicationKit` to a fresh standalone package, preserving paths.
Use `PortablePackage.swift` as its `Package.swift`. Build with a private scratch
and cache path and the exact filtered command from `result.json`. The package has
no third-party dependencies and uses the original fixture resource helper.

This is portable reducer validation, not a full CommunicationKit, LiveKit,
application, device, production-auth or release acceptance result. The adapter
call site was reviewed against the compiled public reducer API; the next
coordinated native integration can compile and run the normal package tests.
Earlier SDK/RTC receipts remain evidence for their original commits only.
