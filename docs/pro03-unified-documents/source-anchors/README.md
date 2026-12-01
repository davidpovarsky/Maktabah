# PRO-03: original Otzaria source-anchor bridge

## Ownership and baseline

This additive work belongs to `PRO-03-source-anchors`, under parent conversation `conv-7ba26ad237ae4ea2a3d404a853f073cb`.

- Base: `cfda7f576b19c4507597c1bd48f36747b3627e81`.
- Branch: `otzaria/pro03-source-anchors-20261201`.
- Owned worktree: `/mnt/development/projects/worktrees/Maktabah-pro03-source-anchors-20261201`.
- Original upstream HEAD observed on 2026-12-01: `4203de5fd77beb119e5826e039be1a61325f7be0`.
- Merge base with the accepted downstream base: `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`.
- No upstream file, app database, CloudKit field, ledger, package manifest, project membership or existing route schema is changed here.

## Implemented boundary

`OtzariaSourceAnchorBridge` projects the **existing** `TorahAnnotationEnvelope.source` and original `AnnotationExchangeSourceWitness.metadata`. It does not introduce a shared document engine or another wire schema.

Local export accepts a witness captured by the original ledger and returns its metadata unchanged. It checks the metadata's state and snapshot digest against that witness. The full canonical snapshot, including its private note data, stays with the original ledger. The source metadata already omits the `note` column in `captureSourceLocked`; the new code does not reconstruct or alter it.

Import delegates to `TorahAnnotationEnvelopeCodec`. The result retains the exact original envelope bytes, including unknown keys and unsupported envelope versions. A failed locator projection keeps the entire source object. Imported data never becomes an `AnnotationExchangeSourceWitness`, CAS authorization, live navigation grant or source-existence claim.

| Original data | Preserved and interpreted here |
| --- | --- |
| Annotation UUID | Preserved separately from the document/storage mapping; never regenerated |
| `backendLocator` SQLite TEXT bytes | Retained unchanged; strict JSON validation precedes original `TextLocator` decoding |
| Backend, `workKey`, semantic `TextPosition` | Original types and `ActionAppIdentityBridge` perform the projection |
| `startIndex` / `length` | Original UTF-16 `NSRange`, with overflow validation |
| `startIndexDiac` / `lengthDiac` | Independent original UTF-16 range for diacritized text |
| `context` | Exact raw UTF-8 quotation, with no normalization or search-based relocation |
| `bkId`, `contentId`, page, part | Original integer provenance, without using legacy row IDs as cross-app authority |
| Tags and unknown columns/extensions | Full original `ActionObject`, including storage-class bytes, chapter/paragraph/semantic extensions if present |
| `snapshotSHA256` | Original annotation-row snapshot token; never substituted for a provider's text revision |

The old annotation schema does not persist a separate authoritative chapter/paragraph identity in every row. A canonical reference can already carry it; otherwise the existing live TOC/resolver must supply it. This adapter does not guess one from a display title or page number. Legacy annotations with no `backendLocator` remain intact and explicitly unresolved.

`match` compares a stored candidate with an `ActionSourceTextSegment` obtained through the original admitted source provider. It checks backend/work/position, the selected text variant, UTF-16 bounds and surrogate boundaries, then compares quotation bytes. Work keys, canonical-reference strings and provider revision tokens are compared by exact UTF-8 bytes; Swift's canonical-equivalence String equality does not authorize a different opaque token. Repeated or shifted text is not silently rebound to another occurrence. The returned reference keeps the provider's actual catalog and data revisions. The comparison is not a durable lease; host generation, rights and source checks still apply at execution.

`OtzariaSourceAnchorNavigation` composes the matched reference with an original `ActionReaderDestination` and uses `NativePublicNavigationURLV2`. Its native destination and selection preserve independently supplied section and segment revisions. The public V2 identity DTO deliberately omits those local provider revisions, as required by the original public schema. The public V2 URL reaches the section/segment; **it does not serialize the selected word range**. The native match retains that range separately. An app-level follow-up must bind it to the original reader's local selection path after fresh source validation, without exporting private `RouteSpec` state or treating imported revisions as authority.

## Focused verification

The only test owner for these new cases is `PRO-03-source-anchors`. The runner builds the existing Actions, UIRouting and ChavrusaUIRoutingHost packages and compiles the full original model, envelope and app identity bridge files together with the two new files. No model stubs or copies are used, and no old test suites run.

The 18 available focused cases cover unchanged metadata and unknown fields, exact envelope bytes, unsupported versions, missing/future locators, invalid UTF-8, duplicate/fractional locator JSON, range overflow, Hebrew/emoji UTF-16 selection, distinct diacritic ranges, stale or cross-source text, surrogate splits, byte-exact quotation and opaque identity/revision tokens, semantic references, tombstones, and original V2 route composition/revision retention.

The release coordinator must reserve an isolated Apple runner before invoking:

```sh
python3 Tests/HQ/unified-documents-source/run_checks.py \
  --source-root /absolute/verified/source \
  --source-sha EXACT_FROZEN_SHA \
  --evidence-directory /absolute/owned/new/source-anchor-checks
```

The runner records the exact compiled input hashes, original package source/resource hashes, compiler/SDK, selected case names, a combined fingerprint, build log and receipt. Repeat `--case exact-case-name` to execute only changed or affected gates. Unknown, empty and duplicate selections fail before compiler dispatch and independently in the native driver. Omitting selection runs all declared cases. Supply `--reuse-receipt /absolute/accepted/receipt.json` only for an already accepted identical input/toolchain/case-selection fingerprint. Evidence/build directories are preserved for the existing Development Archive process.

At initial handoff, native compilation is pending: Google has no Swift executable. A passing focused receipt does not establish app target membership, SDK wiring, cross-app acceptance, live UI behavior, device testing, data migration safety or release acceptance.

### macOS harness deployment target

The first native attempt on `b472a0a7a884a616e74137c03b7a986f47c3cd75` stopped before executing any checks: the installed SwiftPM assigned macOS 12 to the original iOS-only UIRouting package, whose Observation code requires macOS 14. Attempt 2 on `b9cfbfdd28261fb29915fb747c823a2059e3bb5e` confirmed that the compiler accepts the explicit macOS 14 target, but the installed Swift 6.4 default `swiftbuild` backend did not forward `-Xswiftc` target flags to that dependency. It also stopped before executing the checks.

Attempt 3 on `80ab741248a9fd2b19fcf7cffcfcb305df8454c3` confirmed that the installed supported `--build-system native` route emitted the actual macOS 14 dependency target. It then exposed the original UI-routing host's `Synchronization.Mutex` requirement for macOS 15. Review of the full failure log and original package availability uses found only that higher deployment requirement; the focused cases still had not executed.

The original package manifests remain unchanged. The current isolated harness declares macOS 15 and supplies `-Xswiftc -target -Xswiftc <native-arch>-apple-macosx15.0` through the supported native build backend. The compiler's reported target, backend options and verbose build commands are retained in evidence and included in the reuse fingerprint. Acceptance requires checking the **actual dependency frontend target**, followed by all focused cases; the target diagnostic alone is not a pass. This does not change the separate iOS app deployment target or qualify the original package on an older macOS release.

### Locator token fidelity correction

Attempt 4 on `d9fd4a8b0fe8c6622f66037fc6c7b4f86e43b2f1` compiled and linked the original packages and ran the checks, then failed the retained assertion for the raw legacy-line token `43.0`. The original strict action parser intentionally classifies mathematically integral decimal/exponent tokens as integers. Its typed `.integer(43)` result therefore does not establish the original persistence token spelling. This was an adapter admission error; the complete imported and source bytes were still retained.

The adapter now checks the raw `position.integer` token after the original bounded parser has validated the JSON. Only that typed native field must match the decimal spelling emitted for its original integer value. Unknown fields, nested values and arbitrary numeric representations remain opaque and byte-preserved. The focused case retains the original rejection, adds exponent and inexact-fraction negatives, and positively checks an escaped native field name alongside unknown decimal/nested JSON. No original parser or SDK code is changed.

Attempt 5 reached a stale-text fixture whose two-character prefix put its old start inside an emoji; the test now separately requires the original UTF-16 boundary rejection and a byte-exact quotation rejection with valid boundaries. Attempt 6 exposed a real adapter error: the full revision-bearing native destination was sent to the original public V2 schema, which correctly rejected local revision fields. The corrected adapter retains that full destination locally and constructs only the permitted public identity DTO. The focused driver now reports every independent case immediately and fails after collecting all errors. Native acceptance remains pending until that changed-input run completes.

Attempt 7 on `86c59ed2a7dacd88e68a7d4c34350f0f86f53da3` passed all 16 then-existing cases against the actual original packages on Xcode 27 / Swift 6.4, with dependency frontends targeting macOS 15. Receipt SHA256: `08e3e2e88e49859b920b83623ef9eb7d148219ace13e05debe2494ca0874aff6`; fingerprint: `7b92c647001f26f97860f63d18b4211034426635dc3b6dad79598dd36b8fc804`. That receipt stays attributed to that original source.

A subsequent review found that the adapter still used canonical-equivalence equality for opaque source identifiers and revisions. Its correction changes only those local comparisons, with two new negative cases and affected positive checks. The next native run selects those affected gates; unchanged codec/export/range behavior retains the explicit source-86 baseline evidence above. The baseline receipt is not relabelled as a run on the new source, and the selected run must not be reported as an 18-case full-suite run.

## Integration still owned by the parent operation

1. PRO-02 freezes the shared provenance attachment contract and its byte-preserving storage behavior.
2. PRO-03 adds explicit app target membership and calls the adapter from admitted original annotation/editor paths.
3. PRO-03 wires native live source resolution and local word-selection restoration; public V2 stays within its current contract unless its owner approves a versioned extension.
4. PRO-03 verifies live creation/open/reverse-link flows across the three original editors and access scopes.

The scoped adapter does not write a database, migrate a legacy annotation, make a network request, open a URL, assign a shared document ID or bypass the original source witness/CAS/outbox checks.
