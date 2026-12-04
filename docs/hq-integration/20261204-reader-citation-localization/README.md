# Original reader citation localization

The original reader's `getCopyPageInfo()` used Arabic abbreviations and Arabic-Indic digits for every application language. This leaf changes only its two append expressions to use the existing `Page` / `Part` catalog entries and the unchanged `LibraryPresentationPolicy.localizedNumber` helper. Arabic uses the full existing Arabic labels; other supported languages use their existing labels and locale digits.

The complete original file outside those expressions is unchanged. Page precedes part; `nil` fields and the `-1` part sentinel retain their semantics. Original book/TOC composition, punctuation, separators and trimmed copy/share text remain intact. No catalog, display-helper, provider, selection, caller, UI or persistence implementation changes are included.

## Qualified result

The same frozen runner and 64 ordered controls executed on the same Mac1 host:

| Phase | Resource compile | Swift compile | Checks | Runtime/wrapper |
| --- | ---: | ---: | --- | --- |
| Original baseline01 | 0 | 0 | 28 PASS / 36 FAIL | 1 / 1 |
| Corrected candidate01 | 0 | 0 | 64 PASS / 0 FAIL | 0 / 0 |

Each of English, Hebrew, Arabic and Indonesian has the same 16 controls: actual bundle language; actual locale and independent decimal witness; existing Page and Part resources; both fields, page only, part only, both nil, part sentinel and zero values; book/page composition; citation with original TOC ancestry; trimmed copy and share; and blank-only copy and share. Exact UTF-8 values are compared without normalization or permissive alternatives. The nine expected formatting failures per language disappear. The other seven controls per language remain byte-identical and passing.

The expected labels and digits are independent literal fixture values. Real `Bundle.main` lookup and `Locale.current` witnesses establish en_US, he_IL, ar_IL and id_ID. The complete unchanged main catalog is compiled with the actual Apple xcstringstool. All eight resulting .strings/.stringsdict files are archived and byte-identical across phases.

## Source and execution boundaries

Seventeen complete original Swift files compile. This includes the complete original citation extension, the original BookTOCViewModel/TOC types, BooksData, display policy, backend types, identity registry and SQLite/storage sources. The exact original removingHarakat member is the only partial utility source; unrelated font/UI helpers are excluded. The original `setTOCData` and `deepestPath` execute on two real original TOC nodes.

A declared test receiver supplies only the five stored reader properties consumed by the complete extension. Unused provider, loader and decompression endpoints fail immediately if invoked. No database is activated. The original identity singleton receives one reversible UserDefaults-suite substitution and a test-only observational queue-drain appendix. It is not replaced with a registry implementation. Every language process uses a fresh suite; all eight process observations have zero mutations, no shared storage, no scheduled work and no owned values before or after cleanup.

The executable runs directly inside an isolated resource bundle. AppleLanguages and AppleLocale are process arguments, not persistent preference writes. There is no foreground application, mounted UI, pasteboard, share sheet, full reader lifecycle, live provider, user database, package resolution, SDK campaign or old native-suite replay. No rendering, cross-platform UI acceptance or performance claim is made.

## Retained proof

- `PAIR-QUALIFICATION.json` joins the Git-bound full sources, generated closure, frozen driver, actual outputs and all 64 checks. Only the original citation source differs among 23 inputs; the other 22 are unchanged.
- `RAW-EVIDENCE.tar.gz` and its exact `RAW-EVIDENCE-INDEX.json` retain 166 raw files, including both phases' complete input snapshots, generated sources, resource bytes, manifests, commands, diagnostics, 64-case output and fresh capacity/terminal receipts. Executable binaries and module caches are excluded; their recorded hashes/invocations are retained.
- `baseline01-LAUNCHER.py` and `candidate01-LAUNCHER.py` are the exact bounded host launchers. They use separate owned output/cache directories, fresh actual pressure/headroom/process observations and nice 10 / j1, without changing other jobs.
- `SCOPE.json` records the exact authorization, original/current provenance and accepted ownership evidence. Errors and sparse/bare projections in other checkouts are explicitly retained, not interpreted as vacancy.
- `QUALIFICATION-SETUP01.json` retains an initial post-run verification-script newline reconstruction assertion. The correction was confined to that read-only verification script. It was not a native/product failure and did not change the frozen runner, sources or raw evidence; no native rerun occurred.

Base: `f219511e324caaf2fa99ef06e3a409c01f1ca5e7`. Branch: `otz/completion-reader-citation-localization-20261204`. Product SHA256: `6a296369db0a6d8d487f32df65cd2d7c9e69c591691a56c0cd1a682145373987`. Runner SHA256: `f18a0dcf9763530fa42398e92c46501572ce3b8637c2c6208ddc905040d13a47`.
