# Original Notebook review through the scoped managed workspace

## Change and scope

The previous Otzaria review factory was explicitly unavailable. It retained a raw
`ManagedDocumentsAdapter`, queue and `NotebookUnifiedEditorStorage` for the entire
presentation. That ownership model cannot satisfy the original native workspace's
rule that the service, journal and adapters remain within one fully awaited
`performEditorOperation` callback.

This change replaces that factory with a presentation owner over the caller's
existing `AnyNativePresentationSession`. It obtains the original managed workspace
for the explicit account and Space. Every load enters the original workspace's
cancellation/drain slot, borrows the same recovery journal, constructs the original
SDK/Notebook read projection inside that callback, and returns only the original
`NotebookEditorDocument` value. No adapter, queue or projection storage survives a
completed read. There is no new runtime, account, durable journal, document store
or document serialization.

The review validates the original annotation owner and retained operation before
and after awaited work. It binds the unchanged ledger head, preparation receipt,
target, account/workspace/Space and logical annotation UUID. Its storage refuses
creation and saving before any native dispatch. Both the original Notebook
configuration and the returned provider capabilities must be read-only.

Native revocation synchronously removes the optional published session. Explicit
host retirement cancels only this review's loads and can join their completion.
The original workspace remains available to independent reviews. Its own native
drain already joins admitted operations; the consumer's native drain callback
therefore does not recursively await those same slots.

## Source and activation boundary

| Input | Exact original source |
| --- | --- |
| Application base | Maktabah `5b4958cf0f411c6ab93b241fac67f14b637f6942` |
| Scoped native workspace/lifetime contract | anytype-swift `b849ee4f42dac6a8c0ff6202f88f8ed46d8bb599` |
| Notebook value/protocol and reviewed consumer API | notebook-hebrew `7162a75e0c8d5783959aac69b7e049fea2c61165` |

This is a **next-wave source change**. It requires a coherent original provider
that exports `PinkhaAnyNative`, `UnifiedDocumentsSDK`, `NotebookUnifiedDocuments`
and `NotebookKit` with these contracts. The file is conditionally compiled only
when those original modules exist. It does not update the first release's SDK
pins, materializers, source metadata or native qualification flags. The currently
qualified 917570b6 artifact is not claimed to supply the newer managed-workspace
API. That candidate must not receive this change as an activation shortcut.

The original `AnnotationExchangeUnifiedDocumentsLedger.requireSharedAuthorityEnforcement`
still refuses shared migration authority. Its source SHA-256 remains
`d2105545bd83f66c22a3a1094948d46a3b1045440a3d4b647bdcb2930ce7e3fa`.
The original migration provider still needs real shared discovery/write
enforcement across all three hosts. A historical preparation receipt or local
ledger hold does not satisfy that gate.

For eventual host integration, retain the returned review in the same original
annotation/window owner, and mount its optional session only while `isCurrent`.
When that host's source or window owner changes, call `retireAndWait()` from the
host's close path, outside a native operation or native lifetime drain callback.
Do not retain/mount the raw session after the review has been retired. The passed
`requireCurrentOriginalOwner` must remain the actual original owner check.

## Executed focused controls

One actual Mac1 run completed on 9 December 2026 at 12:38:22 UTC:

- SentinelX job `job_1082f8f89da0`, process exit 0.
- Apple Swift 6.4, arm64 macOS 27.0; all seven fixture modules and the complete
  changed host source compiled successfully.
- **23 cases, 88 assertions, 23 PASS / 0 FAIL**.
- All source/runner/generated fixture input hashes remained unchanged.
- Compiler and runtime diagnostics were empty. The toolchain version command
  wrote its ordinary driver-version string to stderr.
- No unchanged previously accepted cohort was rerun.

The controls execute the byte-identical original `AnyNativeManagedWorkspace`
and `AnyUIPresentationLifetime`, plus the original Notebook document, capability,
storage-protocol and error definitions. They exercise the complete new host file.

The native transport, protected-journal access, presentation-session lookup,
Notebook projection/UI and Annotation Exchange are explicit in-memory test ports.
The tests prove this component's ownership and forwarding behavior; they do not
qualify real native storage, a generated SDK artifact, mounted Notebook UI,
signed App Groups, cross-application authority or a release.

The cases include per-load borrow/resource release; exact Unicode, identity and
opaque-byte forwarding; mutation refusal; account/Space/logical-ID mismatch;
missing preparation; source/head/receipt changes across suspension; held
noncooperative reads; caller cancellation; native revocation/drain without a
callback cycle; explicit close; late delivery refusal; malformed provider values;
read failure followed by a fresh review; and two independent reviews.

Run only when relevant source changes:

```sh
python3 Tests/HQ/annotations/NotebookScopedBorrowControls.py \
  --repo /absolute/path/to/this/checkout \
  --output /absolute/path/to/a/new/owned/attempt
```

The output must not exist. Each attempt keeps complete commands, logs, compiler
products, case results and source hashes. It uses no network or user data.

## Retained evidence

`EVIDENCE.json` records the input identities, unchanged ledger hash, actual result,
and SHA-256 of every raw member. `inputs/SOURCE-INPUTS.json` binds the three
unmodified original source inputs and the exact previous unavailable adapter.

`RAW-COMPONENT-EVIDENCE.tar.gz` contains all 66 raw files (including compiler
products and the actual executable), 424,030 compressed bytes. Every member was
read back and matched by size and SHA-256 before publication.

- Raw archive SHA-256:
  `67f9c81f71bfa59d0dddf19825bb87eeace7ce4f928382a1fb90764106220f66`.
- Actual `RESULT.json` SHA-256:
  `0a79ea7d21d0720d03da20e0e0379193b8920f87b94a3d68c181b8d5dfd55dd8`.

UD-G4 and UD-G5 remain open for coherent original SDK activation and actual
host/UI/storage/three-app acceptance.
