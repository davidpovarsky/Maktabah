# Blocked refresh identity follow-up

## Problem and scoped correction

Parent review identified a concrete gap in e6f69ea881d13cc9e5bfc22565ecaf1b74705905: refreshLifetime retired an invalid owner and unconditionally assigned a new Lifetime, even when source readiness was false or activation failed. Because the native text block uses ObjectIdentifier(owner) as its SwiftUI identity, blocked refreshes could repeatedly replace its coordinator. Appearance callbacks made repeated replacement a lifecycle risk.

Only refreshLifetime in LibraryStudyAnnotatedText.swift changes. It now retires the invalid owner, keeps that same object while blocked, and assigns a replacement only after sourceIsCurrent is true and next.activate followed by next.matches establishes a qualified publication. Repeated blocked callbacks therefore cannot change the native block identity. Qualified recovery replaces the owner once; subsequent harmless refreshes retain it.

Latest product SHA-256: c6c151d5e0d081eaec24d80e365bf2a6700e6cacbe1e5bb2c10108fb2b3f041a.
Edition prerequisite remains 7418804067d5b8824e4d7d4b9fdcd54c51a76804.

The runner mechanically proves that substituting the exact new refreshLifetime block into the predecessor file produces the entire candidate file. All other product bytes, including immutable token capture, currentness and validation, remain unchanged.

## Actual focused evidence

Final receipt: refresh-02/RESULT.json.
Final receipt SHA-256: 8ce66007fe47df59937fbb54594d5504426844189356e58d5a644e7682d09fe3.

| Source | Controls | Passed | Failed |
| --- | ---: | ---: | ---: |
| Predecessor e6f69ea | 34 | 28 | 6 |
| Follow-up source | 34 | 34 | 0 |

For each of source-blocked, pending, failed and backend-transition states, 32 calls to the actual predecessor refresh body caused 32 owner replacements. The follow-up caused zero replacements during those same calls. Recovery caused exactly one replacement in each case; the next 31 calls kept that new owner.

Additional controls verify initially blocked/unpublished ownership on every individual refresh, valid new actions after qualification, and permanent rejection of captured old actions. Checking every call avoids an ObjectIdentifier endpoint comparison being fooled by allocator address reuse.

The actual source methods compile verbatim inside the established Foundation boundary carrier, using original request coordinator/token and canonical/range types. The new test adds object-identity observation to the carrier only; it does not rewrite tested product methods. Swift 6.4.3 x86_64 with -j1 and complete strict concurrency compiled and ran successfully. Compile duration: 29.157 seconds; execution duration: 0.022 seconds. These are component-harness timings, not native Reader measurements.

The earlier 43-control proof and all its raw receipts remain byte-for-byte unchanged and were not rerun. This follow-up runs only its 34 new controls for predecessor and candidate.

## Retained preliminary refresh run

refresh-01 is retained with its raw receipt and original follow-up harness snapshot. Its four repeated-blocking comparisons already reproduced the churn and passed for the fix. Two extra initial-state assertions checked only the final address after repeated refreshes, allowing predecessor address reuse to hide intermediate replacements. Those assertions were strengthened to check every refresh for refresh-02. Product bytes were unchanged between runs. No receipt was overwritten or relabeled.

## Native boundary

No SwiftUI/UIKit lifecycle execution took place. There is no exact native lifecycle evidence that changes the parent's churn assessment; the predecessor's repeated owner replacement is directly reproduced by its actual method. Whether callbacks formed an unbounded live SwiftUI loop is not claimed.

Parent owns the integrated Apple product typecheck and native menu/editor/selection lifecycle checks described in the original README. Include blocked appearance/refresh stability and qualified recovery in that acceptance. No Mac job, push, historical79 gate, planner suite or scope expansion occurred here.
