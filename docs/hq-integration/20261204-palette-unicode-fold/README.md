# Command Palette Unicode fold expansion

## Product change

The original vendored matcher folds one original Character to a String, then treats that entire String as a single matching atom. Foundation can fold one Character to several characters: `ß` becomes `ss` and `ﬃ` becomes `ffi`. The original matcher therefore misses otherwise supported case/diacritic/width-insensitive matches, including the reverse query direction. The existing command/result producer receives those misses and omits the affected rows.

This leaf changes only `Source/ChavrusaText/Dependencies/CommandPalette/Sources/CommandPalette/Search/FuzzyMatcher.swift`. Query and candidate folds become tokens. Candidate tokens retain their original Character offsets, so the original highlighted text is neither replaced nor indexed using folded offsets. Multiple tokens from one original Character yield one highlight; adjacent original offsets still merge. Each original word-start/camel-case bonus applies once. An empty fold remains the original empty atom, preserving standalone combining-mark behavior.

The dynamic-programming body, public weights, original `fold`, prefix/exact calculation, range-merging helper and subsequence/word-boundary helpers are unchanged. The actual product delta is +25/−4. No second matcher, engine, manifest, package, license or notice is introduced.

## Original source and ownership

Base: `1637bf846161338fdc45763baccae101ffc10d1d`.

The package is **VENDORED_UPSTREAM** from [halilozel1903/CommandPalette](https://github.com/halilozel1903/CommandPalette/tree/9ed36f80b81783433d3e5cc5e75987f71d71bd53). Its observed maintained upstream matcher is byte-identical to the baseline (Git blob `dc1f772c7a17529e0092d487bbf47e639631aed6`). The downstream package was introduced in Maktabah commit `2a46d52c90ff983cf9112fdc9e799ad4aba1b67e`; the maintained application upstream [bismillah-100/Maktabah at 4203de5](https://github.com/bismillah-100/Maktabah/tree/4203de5fd77beb119e5826e039be1a61325f7be0) has no CommandPalette path. The existing MIT license and notice remain unchanged.

Root allocated this exact file after current Asana, Heartbeat, indexed/physical worktree and actual process evidence were joined. Unknown/incomplete metadata was retained as unknown and reconciled against explicit original-owner scopes; it was not treated as vacancy. The raw ownership inventory remains in the project evidence directory; its identity is in PROVENANCE.json.

The original LibraryCommandPaletteAdapter passes the existing book title into commands, and the existing palette uses CommandPaletteResults to produce rows. The tests exercise those matcher/result/renderer contracts. They do not assert that a particular production book currently contains one of the fixture titles.

## Verified result

The qualified same-host pair is **baseline03: 48 PASS / 40 FAIL → candidate02: 88 PASS / 0 FAIL**.

Both runs compiled five complete original source files, with no implementation extraction, substitute type or injected matcher:

- FuzzyMatcher.swift
- Command.swift
- CommandShortcut.swift
- CommandPaletteResults.swift
- PaletteComponents.swift

The runner and generated probe are byte-identical in the qualified pair. Only the allocated matcher differs among the seven actual inputs. The actual compiler binary, SDK metadata, runtime locale `en_FR`, 88 ordered test names and expected values also match.

| Controls | Count | Purpose |
| --- | ---: | --- |
| Actual Foundation folds | 5 | Observe `ß`, `ẞ`, `ﬃ`, `É` and retained Arabic marks on the actual host |
| Expansion cases | 54 | Eighteen cases check literal original ranges, exact original UTF-8 text and actual original AttributedString bold ranges |
| Unchanged literal controls | 16 | Preserve existing score, range and text for ordinary, RTL, emoji, width, decomposition, empty-query and standalone-mark cases |
| Negative controls | 9 | Reject absent/reordered/reused tokens, unequal marks and other nonmatches |
| Original result producer | 4 | Check row membership, stable IDs, title highlight and keyword half-score/no-title-highlight behavior |

All 40 qualified baseline failures are expansion range/highlight or original result-producer failures. All 16 unchanged literal score/range/text controls pass identically before and after. All candidate controls pass.

The runner propagates compiler/runtime failure; timeouts yield 124 and changed inputs yield 3. Raw compile and runtime diagnostics are empty. Swift's 30-byte version stderr is retained as version metadata, not described as a compiler diagnostic. Both qualified launchers observed no remaining process in this component's own namespace.

## Retained attempts and limits

Earlier evidence is deliberately retained:

1. **baseline01:** 45 PASS / 41 FAIL. One extra failure exposed a wrong fixture assumption about Arabic marks: this Foundation implementation retains them. The fixture was corrected to an identical-mark positive plus an unequal-mark negative and an actual fold witness; normalization behavior was not changed.
2. **baseline02:** Python failed before the compiler with a Unicode source parsing error. Later byte-identical valid-UTF-8 readback does not establish the bytes/argv at that failed read. The cause remains unproven. The final runner uses an ordinary multiline raw Swift literal and an explicit UTF-8 declaration, preserving the generated Swift bytes.
3. **candidate01:** actual host Errno35 prevented spawning `swiftc --version`, and then prevented the outer post-run process snapshot. RESULT.json is absent; this attempt receives no compile/runtime credit. No service restart, peer stop, permission change or rerun of an existing test occurred. The host later recovered naturally.
4. **candidate02:** after a fresh live fit, the unchanged candidate and final runner completed on the same Mac1. Only the outer launcher's handling of a failed post-run snapshot was made explicit; the component runner/probe were unchanged.
5. The first evidence aggregator expected an obsolete group-label prefix and rejected its classification. It was corrected to the actual existing `original_results.` names, with no source change or native run.

The initial mac-storage plan also rejected the staging location outside `~/builds`. The already-verified, owned 48 KB staging directory was moved into the required isolated builds path before any compiler invocation; the second plan succeeded. Raw plan evidence is retained.

This proof covers the original matching algorithm, original row/section producer and original AttributedString highlight value. It does not claim a SwiftUI lifecycle/window test, App/SPM build, corpus/engine/storage test, original native campaign, performance benchmark or release acceptance.

## Reproduce the component

Use an Apple host with the original SwiftUI/Foundation SDK and an isolated output directory that does not yet exist:

```sh
python3 Tests/HQ/search/CommandPaletteUnicodeFoldTests.py \
  --source-root /absolute/path/to/this/checkout \
  --output /absolute/path/to/a/new/owned/output \
  --swiftc /Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc
```

The runner snapshots and hashes the five actual source files, uses a private module cache and a single compiler job, runs the original component without creating a UI window, and writes its raw result, cases and command outputs. The retained qualified pair already establishes this leaf; no additional run is needed to review it.

## Primary references

Apple documents [Foundation folding](https://developer.apple.com/documentation/foundation/nsstring/folding(options:locale:)) as comparison normalization with locale-sensitive behavior. The [Unicode 17 full case-fold data](https://www.unicode.org/Public/17.0.0/ucd/CaseFolding.txt) records the multi-character mappings for U+00DF and U+FB03. The actual runtime fold witnesses in CASES.json establish the behavior of the tested Foundation implementation.

PAIR-QUALIFICATION.json binds the exact source/harness/compiler identities to the raw `darwin-receipts/baseline03` and `candidate02` files. PROVENANCE.json records the source lineage and ownership boundary.

## Diff hygiene

Product and new runner pass the scoped whitespace check. The whole-tree check reports only the retained patch context markers and the actual trailing space in Swift driver version stderr. Those raw bytes remain unchanged; DIFF-CHECK.json records the exact diagnostic boundary.
