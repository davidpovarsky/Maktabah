# Preserve annotation source ranges through lowercase expansion

## Problem and correction

The original cross-backend annotation resolver built its UTF-16 source-offset map before calling whole-string `lowercased()`. Lowercase can expand a scalar, such as U+0130, into more UTF-16 units. The stale map then caused an existing note to be omitted, shifted to an adjacent character, or projected beyond the intended scalar span.

This change is limited to `normalizedRange(of:in:)` and `normalized(_:)` in `Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift`. It preserves the original whole-string lowercase result and Foundation first-match search. The map repeats each original scalar start for the number of UTF-16 units emitted by its lowercase form. Range-end projection advances past repeated starts, so a result does not end inside an expansion. An identical-UTF-16 fast path retains the existing offsets for unchanged text. The original removal of marks/directional controls and its trailing source-span policy remain unchanged.

All other bytes of the resolver are identical to base `b0bd0d4b260e9b7bb5333f0ce98fa5f1f7b68a43`, including exact-first resolution, filtering, identity, ordering, metadata, and read-error handling. This is a correction to the original downstream resolver, not an upstream backport or a replacement storage implementation.

## Actual component results

| Retained phase | Product observations | Separate qualification | Status |
| --- | --- | --- | --- |
| `baseline01`, original source and runner `3effc814` | 47 pass / 33 fail | 3 pass / 1 fail | **Unqualified**: a standalone Swift lowercase-profile assumption was false. This phase is not accepted product evidence. |
| `baseline02`, original source and frozen runner `9e2f484e` | 51 pass / 29 fail | 4 pass / 0 fail | Qualified original failure reproduction. |
| `candidate01`, corrected source and the same frozen runner | 80 pass / 0 fail | 4 pass / 0 fail | Qualified correction. |

The matched pair has the same 80 ordered product controls and four qualification controls. Exactly 29 product observations changed, and they are exactly the original failures. Both compilations exited zero; runtime and strict wrapper exit changed from 1 to 0. Compiler output and runtime stderr are empty. All owned process groups were terminal, with no cleanup signals, timeouts, or altered input snapshots.

Literal controls state original UTF-16 intervals and selected excerpts independently of the production mapping. They cover Hebrew/Arabic marks, directional controls, expanded lowercase, following characters, non-BMP scalars, Greek lowercase behavior, first occurrence, missing matches, and empty/removed-only input. The unchanged resolver route is also exercised with original annotation and locator values, preserving metadata, exact-first lookup, filtering, ordering, and read-error behavior.

Two partial-expansion controls separately query literal `NSString` inputs. On this host, both prefix searches returned `NSNotFound`; the rejection behavior passed. Positive partial-prefix acceptance and its projected range were **not demonstrated** by these runs.

## Original source and boundary

The actual five-file compiler command contains these three complete original files and two explicit fixture files:

- `Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift`
- `Source/Features/Annotations/Models/Annotation.swift`
- `Source/LibraryBackend/LibraryBackendModels.swift`
- Generated `MemoryReadPorts.swift` and `Controls.swift` from the committed runner.

There is no product instrumentation, extracted replacement, or duplicated normalizer. Repository-read and cross-backend-equivalence receivers are explicit memory-only input ports; unused title-resolution metadata ports fail fast. Three additional original files (`Reader+Annotation.swift`, `SharedTorahDataDiagnosticRunner.swift`, and `LegacyIdentityRegistry.swift`) are retained as caller/contract references and are not executed.

This proves the original Foundation resolver/model component under those ports. Database access, identity-registry persistence, CloudKit, mounted editor/reader UI, App/SDK builds, and the original diagnostic campaign were not run. Recorded durations are component observations, not a performance benchmark.

## Runtime profile and retained preparation history

The first runner, `7098fe3e`, was never executed natively. Review corrected its Hebrew first-occurrence oracle: the first ברא in בראשית ברא is at UTF-16 location 0. Successor `3effc814` also preserves partial stdout/stderr and command details on timeout or launch failure.

The original `baseline01` then established that this actual Swift runtime returns `[959, 963]` (`οσ`) for `Array("ΟΣ".lowercased().utf16)`, rather than the fixture's assumed `[959, 962]`. Before the qualified pair, six Greek input needles and that standalone qualification literal were corrected. All projected original ranges, excerpts, control names, and the 80 + 4 inventory stayed unchanged. The production normalizer was not used to derive the oracle. The candidate still emits the original whole-string `lowercased()` result; no claim of final-sigma contextual behavior on this runtime is made.

`PREPARATION-HISTORY.tar.gz` preserves the three prepare-only snapshots, predecessor runner, exact fixture changes, controller refinement, and the observed profile. These are history, not additional product tests. Their original `NOT_RUN` fields describe their creation checkpoint. The final native capsule preserves the unqualified phase and the matched qualified pair without relabeling either.

## Reproducibility and qualification

`NATIVE-RAW-EVIDENCE.tar.gz` contains 92 raw files plus its index: immutable source/runner snapshots, generated fixtures, actual command arrays, complete runtime rows and streams, controller versions, capacity observations, effective environment, and process-group receipts. `PAIR-QUALIFICATION.json` records independent byte joins, original Git bindings, generated reconstruction, actual-result comparison, and the exact two-method inverse. `QUALIFY.py` is the static qualification script used with the retained absolute workspace/evidence paths; it does not invoke the native runner or compiler.

The matched runs used the same Mac2 host, Apple Swift 6.4 compiler, macOS 27.0 SDK settings, Python, and normalized effective environment. Compiler and SDK metadata hashes are in the receipts; individual OS framework binaries were not separately hashed. Each phase used its own temporary directory and module caches. Admission used actual process/cwd ownership and free + inactive + speculative pages; purgeable pages were recorded separately. Foreign jobs were left untouched.

Key SHA-256 pins:

| Artifact | SHA-256 |
| --- | --- |
| Original resolver | `58f3be9e7e1d5b9291236bbda7dd51c6aaac47664816e7c9d784833830862f55` |
| Corrected resolver | `54610a8f0acd0b8986343602f34fa7945a945bae69080128fe5037d1c621cbbd` |
| Frozen runner | `9e2f484e09e1037c1bc212ceac08d11d79dd8a4db76b35b1c7afbd048906fccc` |
| Matched-pair controller | `8f31dfcbbadef499accbe7f0d3fff80326757f696f0ec0d9adffc281b01572de` |
| Native raw capsule | `4ce3a9174f50252044a9c835c4ad3fbf498acae9b2399bd9089584e221368f04` |
| Pair qualification | `232ba36019cee7e153bfd6e40a03a55e944495dcaa52641d30d912fef8818fb6` |

The shared branch's later search-buffer integration does not change these six original inputs. This proof remains attributed to its actual immutable base; no earlier full application or native acceptance is relabeled as a run of this change.
