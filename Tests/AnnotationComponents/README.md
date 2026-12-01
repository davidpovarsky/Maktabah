# Original annotation component acceptance

This package compiles production Otzaria source files directly and runs the two
existing acceptance suites: nine first-Save cases and thirteen shared-ledger
cases. It does not use the earlier HQ boundary fixtures, replace the original
owner or model types, generate a sliced copy of production source, or implement
another storage engine. Its module is named `Maktabah` so the original tests keep
their existing `@testable import Maktabah` and conditional module imports.

## Source and ownership

The isolated source base is `724d1f939dfc7749b0bafe4d50b79a6e8e0319ad`:
canonical `7576f667a27a16525bd2bc793df121beeed76d0b`, with the reviewed inactive
first-Save prerequisite `7fb7a62ab11d36c831074eacca79a41cd9ac1a24` and shared-ledger
prerequisite `3114f2e0510961b53d87801fc6aaa7e5d4292ec5` merged with their ancestry.
The persistence files and both test suites are unchanged from those prerequisites.
Their production activation and the global shared-authority cutover remain off.

The root integration owner registers new production files in the three existing
Xcode targets. `xcode-additions.json` identifies the exact files and source phases.
Existing source memberships stay in place. This package does not edit the Xcode
project or qualify an application build before that registration occurs.

Only the designated Mac execution owner may resolve, compile and execute this
packet. Source verification on Google is not a Swift compilation or a test pass.
The already accepted producer SDK tests, prior host checks and 10,000-note tests
are not part of this execution request.

## Production separation

The following definitions have one production implementation each. Their old
source files are reconstructed byte for byte by `verify_packet.py`; the checked
body hashes and original file hashes are in `source-separation.json`.

| Original source | New production source | Preserved behavior |
| --- | --- | --- |
| `Annotation.swift` | `Annotation+LibraryResolution.swift` | The existing catalog/UI resolution extensions move out of the original value model. |
| `ReusableFunc.swift` | `ReusableFunc+Alerts.swift` | The original `@MainActor ReusableFunc` type and actual AppKit/UIKit alert implementations remain intact; other methods remain in its original file as a same-type extension. |
| `ReusableFunc.swift` | `Array+Chunked.swift` | The original collection helper moves without a replacement implementation. |
| `String+Arabic.swift` | `String+ArabicDigits.swift` | Original digit conversion and its private helpers move together, keeping repository row decoding independent of reader typography. |

The original `ReusableFunc.swift` and `String+Arabic.swift` were byte-identical to
the upstream source observed at `4203de5fd77beb119e5826e039be1a61325f7be0` before
this separation. The annotation value already contained downstream fields and a
downstream resolution extension; these are preserved, not reverted to upstream.
No SQLite, ledger, CAS, original owner, source validation, pending cloud queue,
Zstd wrapper or acceptance-test body is changed by this separation.

## Genuine dependency closure

The root `Package.swift` selects whole production files by their existing paths.
Directory enumeration only excludes unrelated application inputs; it does not
generate compiler inputs. The target uses the original `OtzariaActionCore`
package, the original Zstd 1.5.7 product and unchanged production wrappers, and the
actual `UnifiedDocumentsSDK`, `UnifiedDocumentsProvenance` and `PinkhaAnyEngine`
packages with their original sibling dependencies.

Set `OTZARIA_COMPONENT_SHARED_ROOT` to an absolute, physically available original
anytype-swift checkout. `dependencies.json` records the exact module trees from
producer commit `3067d5a3c02194fa5663ee3b24d881f14014d614`. A different repository
HEAD is acceptable only when every recorded module tree and worktree input is
identical. A partial copy, changed module, missing provenance module or silently
compiled-out suite is not an accepted execution.

The original SDK/provenance locks resolve Swift Crypto 3.12.3, Swift ASN.1 1.7.6
and TorahInspectorKit revision `6da2de8fdc8eb8961f7b331d5ffbb3cf2737b5de`.
The root package retains these constraints and adds the application's original
Zstd 1.5.7 pin. The expected four external revisions are recorded explicitly.
Older sibling-package locks are not evidence that a different dependency graph
is equivalent. No peer package or lock is edited by this packet.

## Execution handoff

After the root approves the frozen source and the Mac owner admits the task:

1. Transfer the exact committed source and original provider modules through the
   existing archive/workspace route. Preserve the source SHA, toolchain identity,
   provider trees and command/output receipts in the assigned evidence directory.
2. Run `python3 Tests/AnnotationComponents/verify_packet.py --shared-root "$OTZARIA_COMPONENT_SHARED_ROOT"`
   from this checkout. An optional `--output` path creates a new receipt without
   replacing an earlier one.
3. Resolve this root package using the assigned Apple toolchain and isolated
   build/evidence paths. Then rerun source verification with
   `--resolved /absolute/path/to/Package.resolved` before compiling or testing.
   Keep the actual resolved file and verification receipt. A pin mismatch is a
   source/dependency change to review, not permission to revise the producer.
4. Execute only `AnnotationFirstSaveAcceptanceTests` and
   `UnifiedAnnotationLedgerAcceptanceTests` with the original SwiftPM XCTest
   runner. The expected inventory is exactly 9 + 13. A skipped suite, zero tests,
   conditional-import omission or merely successful build is not a pass.
5. Return the actual source/dependency hashes, exact command, exit status, test
   counts and failure or success evidence to the root. Diagnose only concrete
   failures; do not repeat already accepted producer or unrelated app suites.

The packet deliberately provides no second build daemon, fake native service or
test-only implementation. The existing Mac runner remains the execution owner.

## Acceptance boundary

These tests exercise the genuine original SQLite transaction and CAS behavior,
atomic first-Save persistence, retained original mutation intent, historical
commit proof, additive shared-ledger consent and revocation, and actual producer
provenance callbacks. The real macOS owner-lifetime implementation is compiled.

They do not execute the iOS-specific Anytype SDK token, the MainActor
`AnnotationFirstSaveSession`, `AnnotationStore` publication, CloudKit delivery,
the original editor presentation, shared migration, a live native engine,
Notebook's retained adapter operations, or any three-application UI flow.
Unchanged queue rows and rollback behavior are component assertions; they are
not evidence of network synchronization or cross-application acceptance.

At source freeze, native compilation, all 22 native cases and application UI are
**NOT_RUN**. The verification script always reports that boundary truthfully.
