# Maktabah original host: shared Torah read and cite

This feature attaches the actual `HanlinTorahToolContributor` to the existing
`OtzariaHanlinHostAdapter`. It uses the same `TorahProviderRegistry` retained by
the original `MaktabahTorahInspectorSession`. It creates no registry, corpus,
search engine, dispatcher, permission store, conversation or mutation journal.

## Original native assembly

Before the original host publishes its first catalog:

1. Await `MaktabahTorahInspectorSession.prepareProviderRegistry(zayit:)` with the
   original scene's `ZayitSearchSessionController`. A non-nil registry alone is
   not proof that its registration task has finished.
2. Recheck the original native mount/source/scene and the original Session.
3. Construct `OtzariaHanlinTorahInstallation(registry:workRef:validateSource:resolveReference:)`
   using that exact prepared registry. The actual original reader owns both
   closures. They must reject changed source state and another book before the
   provider performs any read.
4. Call `try await host.installReadOnlyTorah(installation, for: originalSession)`
   on the original adapter returned by the original native issuer. Revalidate
   the original mount after the await.

The typed native mapper returns
`OtzariaHanlinTorahReference(locator:maximumSegments:stableBookID:)`. Its locator
is an original `ActionTextRef` with `workKey: "book:<actual numeric ID>"` and a
nonnegative original line. `maximumSegments` is the exact requested point/range
length, between 1 and 100. Its separate `stableBookID` comes from the original
`OtzariaCorpusIdentity` and actual book file path. These identities must not be
substituted for each other. Missing original identity fails closed.

Installation is one-shot and adds no permission. Each catalog and execution
requires the original binding's separate one-book reader consent. A metadata
or search-only Session does not advertise shared text tools. Source-only
validation cannot authorize reads.

## Single original execution path

The catalog contributes `torah_get_section` and `torah_cite`, replacing the
legacy `otzaria_reader_get_section` text alias. It retains the original scoped
`otzaria_search_query`, TOC, navigation metadata and edition tools. Shared
`torah_search_text` is deliberately absent until the actual provider supports
the same original work restriction before query execution. Filtering after a
global search cannot supply this guarantee. Quote insertion remains absent
without a genuine original atomic native writer receipt.

The two shared operations enter
`ActionExecutor.executeSourceTextContribution` as the real original
`reader.getSection` action. Original schema, work policy, source-port
availability, deadline, quota and output budgets run before the contributed
read callback. The callback binds the exact original request, context and
invocation in a scoped TaskLocal. Nested or replayed requests cannot acquire
that callback. The shared contributor then invokes the prepared original
provider. Actual returned references are mapped back to original locators and
checked against the requested book and line range. No synthetic discovery
action is used to charge a budget.

The actual shared read/citation JSON is returned under the original Hanlin
invocation identity and read-only effect metadata. Existing SDK dispatcher
checks, cancellation and receipt handling remain in force. The source validator
and original binding are checked again before the adapter publishes text.

Successful shared output also carries `otzariaOriginalSource`: a small typed
metadata projection of the actual Core callback request/snapshot, actual
returned source, and actual returned point locator resolved by the original
native mapper. The Core validates those same locators and the bounded callback
output before publication. This projection is neither an authority token nor a
native navigation acknowledgment.

The existing `OtzariaHanlinSourceReceipt` extractor recognizes shared read/cite
events, checks the exact SDK event/result correlation, actual backend generation,
matching returned source/reference and current one-book reader consent, and
passes the original locator to the unchanged Composition/native destination
resolver. No second canonical-reference parser or navigation URL encoder is
introduced. The existing SDK interaction admission and original native Return
handoff still own the actual user action. Restored conversation metadata does
not recreate these live controls or an old content grant.

## Two different close barriers

`drainRetiredSession(_ originalSession:) async throws` is the terminal external
handoff barrier. The native owner first revokes the exact original registration.
The adapter closes admission for that exact Session, cancels its original
workers, joins admission/execute completion and the same original Core workers,
and requires actual presentation receipts for any native navigation that was
entered. Repeated calls join the same retained outcome. Failure blocks a
successor. The adapter and bounded replay history remain intact for genuinely
new Sessions, as required by the existing immutable P3 host/dispatcher pair.

`waitForOriginalSessionWorkers(_ originalSession:) async throws` is a separate
observational join for local chat. Its caller must first stop the original SDK's
admission and join the SDK's execute tasks. It does not revoke authority,
acknowledge navigation, or authorize ownership transfer. The original queued
Return continuation may therefore still use its exact Session after actual
Sheet dismissal and SDK drain. External handoff must use the terminal method.
Neither method may be awaited by the callback whose own original worker it
would join.

## Dependency and verification boundary

Use the single original root `HanlinSDK` graph containing both the published
P2 `HanlinTorahTools` product and P3's current original facades/bridge. Do not add
a second nested Hanlin package. The app's source membership must include
`OtzariaHanlinTorahInstallation.swift` alongside the existing adapter. The
original host test harness also needs that product and `TorahInspectorCore`.
PRO03 owns the final coherent root package composition and release.

Three focused host tests are authored in the original host test file. They
reuse its original source fixture through the real registry, Core and
Dispatcher; cover shared read/cite identity and original source-control
extraction, no inferred consent or foreign book access, and actual late-reader
drain with retained replay history. They
have not been executed by this worker. The parent owns the one Native gate.
Fixture tests do not establish real corpus installation, native presentation,
model access, performance, or cross-process producer acceptance.
