# Original Inspector: shared search, source identity and native scope

Base: public `541e120f0371385bc4e4f2eaa93915d22740b980`, tree
`b88e2fdee9b89cbc44effe4432b23c1ccc039393`. This app-adoption branch is separate
from the original paired-installer branch and does not change reserved native
routing composition, SDK materialization, signing, or package pins.

The original upstream `bismillah-100/Maktabah` advertised `main` at
`4203de5fd77beb119e5826e039be1a61325f7be0` during the read-only source intake on
2026-12-02. This is a scoped fork feature delta, not an upstream synchronization
or an ancestry/merge acceptance claim.

| Scope | Ownership | Change boundary |
| --- | --- | --- |
| `Source/Features/Reader/iOS/iOSReaderWorkspaceView.swift` | Shared protected UI integration seam | One constructor callback into its existing native alert; no annotation, layout or navigation implementation moved here. |
| Three existing `Source/Otzaria/Reading` Inspector/provider files | Downstream original adapters | Reuse original sessions, engines, source guards and native actions. |
| `Source/Otzaria/SharedCorpus/OtzariaCorpusProvider.swift` | Downstream original reader export | Admit only the equivalent local no-fill projection. |
| `Tests/OtzariaSharedCorpusTests/OtzariaSharedCorpusTests.swift` | Downstream existing fixture/target | One new bounded method; existing fixture and cases unchanged. |
| This guide | Downstream evidence/handoff | Exact scope and unexecuted gates. |

The protected callback is necessary because the original workspace owns the
native note alert; adding a competing alert in the adapter was rejected. Its
recorded one-hunk delta can be ported independently during a future upstream
merge. All actual application/device behavior remains unqualified here.

## One actual registry and the existing engines

The retained `MaktabahTorahInspectorSession` creates one Core registry before
its UI repository. The original Otzaria and Sefaria adapters use that registry;
Zayit retains its actual original scene controller. For a backend other than
the foreground backend, the session reuses the existing
`BackendCoordinator(initialBackend:)` and `BackendComposition.registerAll(with:)`
construction already used by `MaktabahBackgroundLibraryService`. Those original
registrations use the same shared engines. They neither select nor persist a
foreground backend.

Kit's original search surface provides provider filters, real continuation
cursors, exact edition display and same-stack reads. Its UI owner key and
validator capture the original reader, tab, session, repository, backend/mode,
source selection, content presentation and original Zayit controller. A changed
controller retires the previous adapters and original Inspector session before
replacement. Provider callback registration performs no text query, download or
Hanlin permission grant. The reused original backend composition can initialize
its singleton's existing checked shared-storage preparation; this change does
not replace or bypass that original migration/readiness contract.

Legacy linked-source references deliberately do not inherit the originating
book's edition. They are routed through the same retained original backend
sessions and their existing reference-only reader/relationship methods. Exact
selections and source-context continuation use the Core registry. These paths
do not recurse through the UI repository.

Exact local provider reads call the original session mapper/query directly,
rather than reuse its legacy reference cache, whose key has no corpus
generation. The session's original locator/unit/relationship caches clear when
the actual validated Core generation changes. This prevents relabeling old
Inspector-cached bytes with a new generation; it is not a new cache or reading
engine.

The original bridge's retained SQLite connection is a separate, unresolved
integration boundary in this checkpoint. `OtzariaMaktabahBridge.openIfNeeded()`
reuses the open database when its URL equals the restored URL; it does not bind
that handle to the current Core generation or to the newly published file's
identity. The paired publisher resets its own process bridge only. Therefore
these Inspector cache changes do not establish that another process's retained
same-path connection/catalog reads the new generation. This checkpoint must not
be credited as generation-correct local app admission across replacement until
the original bridge owner supplies and reviews the corresponding admitted
reopen/identity seam. `OtzariaAppContainer.swift` is not modified here. No second
reader, inferred cache witness, or restore-on-absence workaround is introduced.

## Actual corpus availability and strict local projection

Availability forwards Core's actual availability result between the existing
original engine/snapshot validations. Zayit preparation stays outside the
shared read lease; the prepared search stays inside the original Core snapshot
scope. Ready is never inferred from a registration or from file existence.

The current original managed database selection must already be established.
The adapter does not invoke `restoreDatabaseIfPossible()` for an absent
selection: that original method can restore an external bookmark or publish a
managed selection. This source does not create that authority, install a
corpus, or select a fallback database. Missing/incompatible data remains
unavailable. The paired database/index publication and actual two-reader crash
acceptance remain separate original producer/device gates.

The original Otzaria point/range reader has no missing-segment substitution
path. Its adapter now accepts `fillInMissingSegments: false` for the same
original Hebrew projection, retaining all provider/book/reference/base-edition/
profile/generation checks. Other languages are still refused. The shared reader
export receives the same narrow change; no SQLite/decoder implementation is
copied.

## Exact Sefaria contract

This adapter consumes the separately owned original engine source
`e14ac51d032f537ea728ec29fd438cfa5c0737e1`:
`SefariaBackend.shared.remote.exactText(reference:edition:)` and stateless
`exactSearch(_:)`. It maps genuine canonical reference, section, index title,
version language/title/family, segment ordinals, attribution and original JSON
values into Core. It does not claim those re-encoded values are wire bytes.

New exact editions use the existing shared sorted JSON representation
`{language,title,family}`, including the original Pinkha/Notebook escaping
policy. Historical Maktabah `{language,actualLanguage,versionTitle}` identifiers
are explicitly refused before network I/O; their bytes and original ReaderState
are not rewritten. An exact read requires a real named edition. Original
unbound reader display modes retain their existing API and are not described as
equivalent to a named-edition read. The stateless search helper does not reset
the original foreground Boolean-search continuation or visible results.

The UI registry contains the supported local and online sources together. The
original Hanlin installation remains limited to its authenticated current-work
Otzaria scope and original consent; broader UI search does not broaden tools.

## Native annotations and Open in New Tab

Annotations still use `AnnotationManager` and the original current reader.
Foreign work/backend or an exact edition the native annotation owner cannot
prove returns typed `capabilityUnavailable`; it is not an empty-note claim.
Genuine supported current-work empty results remain successful. Existing stored
annotation identifiers and bodies are preserved.

Add Note requires the actual native selection and content/range witness. This
prevents the original draft builder's selected-range fallback from stamping a
searched location onto another buffer range. Open/delete require membership of
the actual original note ID in the current source's native annotation results.
Source, work, content and selection are revalidated after suspension, before
calling the unchanged native callbacks. Range fallback is used only for the
actual original native selection.

The only additional workspace callsite forwards `onNoteUnavailable` to the
existing `setNoteErrorMessage` and original alert. Immutable preimage of
`Source/Features/Reader/iOS/iOSReaderWorkspaceView.swift`:
Git blob `30acf466560bc27f7934a20a2c0c194f046dedef`, SHA-256
`ec947f59a88b028209138817c938587f3f98fa3e8484778df7bd22e3003800c5`.
Its sole production hunk adds that constructor argument.

The existing native `openTorahInspectorLocationInNewTab(_:)` accepts only an
active-backend locator and no named-edition intent (original linked-source
navigation file blob `26fed7db27d9e7a2adc884e266111b9835542b31`). Supported current
native/local opens retain that route after live source validation. Foreign
backends and exact Sefaria editions produce an explicit error through the
existing navigation alert. They never silently no-op, switch global backend, or
open a default edition as though it were exact. A native named-edition and
cross-backend routing handoff remains with the original routing owner.

## Verification boundary

No build, Native test, live API request, or publication was executed by this
source lane. Root owns coherent Kit/engine/source assembly and Native admission.
The new existing-target method
`OtzariaSharedCorpusTests.strictNoFillPreservesOriginalProjectionAndIdentity`
is **NOT_RUN**. It uses the original constructed reader fixture and exercises
strict bytes, missing-row refusal, language admission and exact identity fences.
It is not a real installed corpus, native Zayit, crash, or signed-device proof.
Existing completed reader, Kit, Host and producer cohorts are not rerun or
credited again by this change.
