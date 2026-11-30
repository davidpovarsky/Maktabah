# Original background text cancellation

This module connects cancellation of an original `text.load` RPC to that request's original provider operation. It does not add a search engine, text cache, resolver, or renderer.

## Native ownership and queued work

The RPC actor registers a per-request lease containing the original backend, request ID and session generation. The caller's cancellation handler revokes that same lock-protected lease synchronously, before queuing actor cleanup; cancellation before registration also prevents later admission. The existing React native module exposes a synchronous, lock-only `isOriginalTextRequestActive` callback. JavaScript checks that original admission before beginning offline work, before remote fallback, after each await and before original cache processing.

Cancellation, timeout, send failure, response completion and generation invalidation revoke the corresponding native identity. Revocation happens before the original continuation resumes. A queued JS request therefore fails its next admission check even when its cancellation control arrived before the request event; no cancellation tombstone store is needed. Dispatch tasks are also canceled, and the existing native emitter checks task cancellation immediately before publishing an event on MainActor.

A private control message retains the original transport and carries the exact backend/request/generation identity. It cannot cancel a different request or silently rebind an old cancellation to a new runtime.

## Original controller binding

The pinned upstream `api.js` at gitlink `2fd173a5a3bd32d94a9ba1222e4e32a37f6bd23c` has SHA256 `b834cd3cbac609bcce11cad8d3a98185d36c1a03ff771f39cf5bba2a13356331`. Its original `textApi` calls `_text`, which synchronously creates/publishes a new `AbortController` in `_request` before yielding.

The facade first verifies that its imported API object is the original global engine owner. It snapshots the existing controller, calls the original method, and immediately retains only a newly published controller. A cache hit does not capture another caller's controller. Cancellation never calls the original coarse `_abortRequestType` function.

Active network abort is enabled for the existing silent/background reads. System extensions already force `failSilently`, so original abort handling cannot show an alert over another app. Ordinary non-silent foreground calls keep their original network/presentation behavior; their canceled RPC results remain fenced.

If cancellation races controller attachment, the exact original request is still awaited through settlement. Its rejection is observed, and its bounded admission slot is not released early.

## Limits

Original offline unzip has no cancellation API. Once started, it may finish populating the existing private expansion cache. The canceled operation retains one of the sixteen JS admission slots until that original operation settles, refuses its late value, and cannot begin a remote fallback. There is no claim that native task cancellation forcibly stops unzip.

Admission checks are cooperative boundaries. They prevent a subsequent provider stage from starting after observed revocation; they do not claim atomic exclusion of cancellation during a synchronous original JS stage. Original cache processing that already began may finish. Native continuation/generation fencing prevents a canceled caller from receiving a revived result.

If the original transport is already torn down, revocation still prevents queued/later provider work and late native completion. Delivery of an active controller-abort message depends on that original transport remaining available.

## Verification boundary

`run-controls.py` verifies every selected source file against its exact committed Git bytes and records input/output hashes. The Swift executable uses the complete original RPC actor, native identity authority and Codable models with an explicit recorded transport boundary. The Node controls execute the exact hash-pinned original `_request`, `_text` and `textApi` methods against two real localhost HTTP fetches, verifying that aborting one closes only its own connection. Native admission, cache miss and URL destination are explicit test boundaries; no book data or engine result is supplied.

These controls are not hosted extension, Siri/Shortcuts, content-semantic or TestFlight acceptance. Those require a freshly rebuilt, source-bound Metro bundle and real system-host execution.

The shared target manifest adds `SefariaOriginalTextReadControl.swift` to the real engine closure and inherits every original bridge target's membership. Existing component/TOC control producers include the new file when it exists in the selected source revision, preserving historical baseline snapshots.
