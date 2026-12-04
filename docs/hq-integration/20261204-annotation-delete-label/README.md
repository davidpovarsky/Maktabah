# Original macOS annotation Delete label

The original trailing annotation row action used the raw English title "Delete". It now calls the application's existing String.localized getter for that same key. The original main catalog already supplies Hebrew "מחק", Arabic "حذف" and Indonesian "Hapus"; English continues to use the source key.

Only Source/Features/Annotations/macOS/OutlineView/AnnotationsOutlineDelegate.swift changes. The deletion closure, destructive style, icon, row eligibility and every other byte remain identical. No catalog, helper, storage or deletion logic changes.

## Validation and scope

This is a source-only qualification of a one-line existing-helper hookup. The immutable parent is a991b9b2172c0facbaa6241d83b1ff0b47ca4b00. SOURCE-QUALIFICATION.json records the before/after Git blobs and SHA256 values, exact existing Bundle.main lookup member, catalog source language and translated entry, unchanged callback digest, and successful inverse replacement restoring all original bytes. The original catalog was parsed as JSON; no translation was added or changed. Git diff --check passed.

The exact-path ownership check reconciled 178 actual repository/common-worktree roots. All24 physical delegate copies matched the original preimage, including the clean target in PRO02 native-acceptance. Ten retained metadata/absent-path exceptions were preserved rather than assumed vacant. Current Heartbeat/Asana and reader ownership were checked; original active editor, SDK and native lanes remain untouched.

No new literal-mirroring test suite, compiler, AppKit UI, application, SDK, deletion, database or import run was performed. This does not claim that an installed application's Hebrew UI or a release build has been accepted. Those original gates remain open.

Branch: otz/completion-annotation-delete-label-20261204.
Asana allocation: 1221160297985605 under UD-G4 1221057624104943.
GCP evidence: /mnt/development/projects/evidence/otz-completion-annotation-delete-label-29cba681.

Rollback is the one title-expression reversal; no data or migration is involved.
