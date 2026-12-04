# Search toolbar: require an available Save Results action

## Product change

The original `SearchToolbar` now includes its existing **Save Results** action only when `onSaveResults` is non-nil, in addition to the existing nonempty-results and `canSaveResults` conditions. The optional action body is unchanged.

The actual reader bottom toolbar mounts `iOSBookSearchView`. That view supplies no `onSaveResults` callback to `SearchToolbar`, while `canSaveResults` defaults to true. The previous view builder therefore included a Save Results button with no action to execute after a book search returned results. This is established from the current source and its mounted caller; a rendered UIKit menu was not exercised for this change.

The global search tab uses the separate original `GlobalSearchToolbar`, whose nonoptional callbacks open the existing writer and saved-results sheets. Its source and callbacks are unaffected. The existing menu shell and other book-search controls retain their exact source.

## Scope and provenance

| Item | Immutable source / decision |
|---|---|
| Integration base | `6d5f7cd5bbe7bb406438a17af88c60caec6a9152` |
| Original upstream | `bismillah-100/Maktabah@4203de5fd77beb119e5826e039be1a61325f7be0` (actual maintained main read before editing) |
| Product | `Source/Features/Search/iOS/SearchComponents.swift`, upstream-owned original component with existing downstream additions |
| Original current blob | `505eb9ff52842307b8b800a0cd207e151e6416bf` |
| Updated blob | `3c0da17d1b09adac827b35859940fcfbdc575b77` |
| Necessary hook | One extra callback-availability condition, one added/one removed line |
| Alternative considered | Changing only the book-search mount would leave the optional-callback component contract inconsistent; an external wrapper would duplicate the original private menu composition. The one-condition hook preserves the original component and handlers. |

The upstream toolbar and its book-search caller already contain the same optional-callback gap. The current downstream capability flag is preserved. No engine, storage, writer, native adapter, source manifest, catalog, or dependency changed.

The caller census is bound to all **991 current Swift source files**: 975 exact previously retained source bodies, eight available immutable Git objects, and eight exact public file readbacks for objects unavailable in the local partial Git cache. The unavailable local objects were recorded without lazy fetching or changing the shared cache. The only `SearchToolbar` application instantiation is the book-search view. The old retained physical file variant also has the same entire toolbar declaration.

## Verification actually performed

- The 37,364-byte preimage was matched to the immutable Git blob and SHA-256 before editing.
- Reversing only ` && onSaveResults != nil` reconstructs the complete original file byte-for-byte.
- The product diff contains exactly one added and one removed line; `git diff --check` passed.
- The whole staged-tree whitespace check returns 2 because the authentic `PRODUCT.patch` includes one blank context line beginning with a space. That raw patch is retained; the production-file whitespace check passes.
- The existing Linux Swift 6.4.3 frontend parsed the complete updated file successfully, exit 0, with empty stdout/stderr. This is syntax verification, **not Apple SDK typechecking, a native build, or runtime UI acceptance**.
- Current branch/base, actual caller, original upstream declaration, proposed branch collision, physical/index/HEAD/process ownership, and all 119 inherited protected contexts were checked. Missing or newly readable metadata was never interpreted as ownership release. No existing native job was restarted.

`SOURCE-VERIFICATION.json` preserves the actual source hashes, invocation, parser version-output digest, strict exits, and inverse result. `PRODUCT.patch` is the exact product diff. No new mirrored boolean or native test suite was introduced for this one-condition change.

## Remaining acceptance and source identity

Apple SDK typecheck, rendered menu interaction, full application/physical-device acceptance, and the original broader search/native gates are **NOT_RUN for this leaf** and remain with their original owners. The source correction does not complete those gates.

`SearchComponents.swift` has a new whole-file identity. Historical native receipts retain their original source identities; unchanged methods inside the file do not make those receipts acceptance of the current integrated application.

Rollback is the inverse of the single condition recorded in `PRODUCT.patch`. Upstream synchronization needs review of that single localized hunk.
