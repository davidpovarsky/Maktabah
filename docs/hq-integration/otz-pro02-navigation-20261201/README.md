# OTZ-PRO-02 — Preserve exact search-hit focus in the original Reader

## Ownership and immutable source

- Base: 339b0c88b4d5e6977f352cfd1c0ae682a632c6c2
- Worktree: /mnt/development/projects/otz-pro02-20261201/navigation
- Branch: codex/otz-pro02-navigation-20261201
- Worker: /root/reader_search
- Parent conversation: conv-8ee4e669cfa2426aafa1bfd16c76c588
- Integration, push, Asana and Apple execution remain owned by /root.
- Final coordinated acceptance and distribution remain owned by OTZ-PRO-03.

Only two existing product files change:

1. Source/ZayitSearch/UnifiedSearchSessionController.swift
2. Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift

No public locator, destination, navigation API or persistence schema changes.
The original provider, original request coordinator and existing typed Reader
content service are retained. Edition/language selection is a separate work
item; this change preserves the exact location focus.

## Actual defect and minimal correction

The original search caller resolves a segment hit such as Genesis 1:3 and
registers only its containing section, Genesis 1. The original registry can
preserve the full locator, but the caller discards that information.

Independently, the original initial Reader loader can resolve a full registered
hit and temporarily set its focus, then overwrites it with a destination whose
focus is nil at its final handoff.

The correction registers the exact hit with the existing LegacyIdentityRegistry.
The initial Reader loader retains this invocation's resolved focus in a local
variable and carries it into the existing loadBackendContent(destination,
continuing:) call. No prior Reader focus is reused for a new section-only request.

These are narrow unavoidable caller/lifecycle edits: six added lines and three
removed lines. All cancellation, current-source, book-owner, generation,
single-consumption and content-publication checks remain unchanged.

The original existing-tab fetchContentById method in Reader+Navigation.swift
already resolves the registered locator to resolved.destination and calls the
same typed content service. That method was inspected and remains unchanged.
The original linked-source presentation uses that typed service as well.

## Executed regression

Both runs used the existing Google Cloud x86_64 toolchain:

/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc

Compiler flags include Swift 6, complete strict concurrency, warnings as errors,
and one compiler job. Both variants compiled successfully with empty compiler
stderr. The exact original baseline was executed and preserved before either
product file was edited.

| Source | Compile exit | Executable exit | Passed | Failed |
| --- | ---: | ---: | ---: | ---: |
| Original base | 0 | 1 | 10 | 7 |
| Candidate | 0 | 0 | 17 | 0 |

The seven failing original checks now pass:

- Search registers the full Sefaria segment.
- Search registers the full embedded Sefaria segment.
- The initial loader preserves a full registered focus at its final handoff.
- Original Search to initial Reader retains the exact Sefaria hit.
- Original embedded Search to Reader retains the exact hit.
- A nested commentary preserves its complete segment depth.
- A same-section replacement retains the replacement's exact focus.

Ten controls pass in both sources: the original resolver, original query and
highlight options, the existing typed Reader route, section-only focus clearing,
single consumption of an initial request, pre-cancelled request rejection,
late superseded content rejection, backend generation rejection, foreign-work
rejection, and the original zero-based Otzaria line 0 route.

The test specifically isolates the second defect by registering the full hit
directly, independently of the search caller. It also invokes the original
typed Reader service as a passing control, so a source-only parsing assertion
cannot substitute for exercising the actual handoff.

## Compiled original code and explicit boundaries

The harness compiles exact original source slices for:

- UnifiedSearchSessionController.openResult and resolveBook.
- The complete original Reader methods from makeInitialContentRequest through
  loadBackendContentInternal.
- ReaderDestinationResolver and the original SefariaRef parser.
- The actual ReaderInitialContentRequest and ReaderContentLoadCoordinator.
- Original locator/destination/policy/work declarations, search models and mode.
- All original LegacyIdentityRegistry methods and its lock helper.

The registry's shared initializer is the sole modified staging declaration:
it injects a process-specific test UserDefaults suite and deferred persistence.
No production preference domain is used. The actual registry methods are not
rewritten; the suite is flushed and removed after the test.

Boundaries.swift explicitly supplies the UI manager capture, book catalog,
content provider, renderer and ancillary model dependencies. The content
boundary can hold a request and deliberately return after cancellation.
The original Reader code, not the boundary, rejects that late publication.

This is actual portable Swift/Foundation source behavior. It is not SQLite,
production-corpus, Sefaria network/offline content, UIKit/AppKit, full application,
native interaction, cold restoration, or performance acceptance.

The original 19/37 controls and historical 79/79 source results were not rerun.
Their accepted results remain bound to their original immutable source.

## Retained evidence and reproduction

- baseline-inputs-attempt1/INPUTS.json
- baseline-linux-attempt1/RESULT.json and EVIDENCE.json
- candidate-inputs-attempt1/INPUTS.json
- candidate-linux-attempt1/RESULT.json and EVIDENCE.json

Every input entry records its original full-source hash, exact staged hash and
extraction or declared boundary. Each run retains compiler arguments, platform,
toolchain, binary hash, raw compiler/runtime output and every assertion.

The baseline packet is immutable. To run the already-staged candidate in a
fresh output directory:

    python3 candidate-inputs-attempt1/run.py run \
      --inputs candidate-inputs-attempt1 \
      --output <fresh-output-directory> \
      --swiftc <verified-swiftc-path>

No successful suite needs to be repeated merely to repackage evidence.

The product and authored tests pass whitespace checks. Six archived excerpts
retain the original blank line before the next declaration: the registry,
locator prefix and scroll-target enum in each immutable input packet. Generic
diff checking reports those six new-blank-line-at-EOF warnings. Original bytes
and their executed fingerprints are preserved; no whitespace setting or hook
is changed.

## Remaining native acceptance

Under the root's coordinated Apple runner, verify a real non-initial Sefaria
segment and embedded segment from the original global Search in a new Reader
tab and an existing Reader tab. The loaded section must remain bounded and the
actual selected/visible Reader segment must equal the original hit. A nested
commentary ref must preserve its complete segment depth. Section-only opening
must clear the prior focus, and rapid same-section replacement must retain the
new target when the old fetch completes late.

The existing Sefaria source oracle for Psalms 35:17 can supply real source data;
this focused implementation makes no claim that those native scenarios have
already run.
