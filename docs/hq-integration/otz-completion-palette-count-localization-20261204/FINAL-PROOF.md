# Final command count localization

The final change localizes the existing command palette count in all four languages already present in the application's main catalog. It changes the original `countLabel` return expression and adds exactly one key, `%lld commands`. Its existing unique-command-ID calculation is unchanged.

## Final resource content

| Language | Forms in the new key |
| --- | --- |
| English | one `%lld command`; other `%lld commands` |
| Hebrew | one `פקודה אחת`; two `שתי פקודות`; other `%lld פקודות` |
| Arabic | zero `لا أوامر`; one `أمر واحد`; two `أمران`; few `%lld أوامر`; many `%lld أمرًا`; other `%lld أمر` |
| Indonesian | other `%lld perintah` |

Removing that single inserted key block yields the original catalog byte for byte. All 818 previous keys, values, metadata and locales are preserved. The final catalog contains 819 keys. The source getter, selection, action dispatch, recents, focus and navigation remain unchanged after the initial getter correction.

## Actual verification and the review finding

The initial real English/Hebrew resource test was 12 pass / 8 fail on the original getter and 20 pass / 0 fail on the first candidate. It established the original Hebrew defect through actual `Bundle.main` selection, existing translated-key witnesses, and eight count/duplicate/header fixtures per language. Its raw receipts are retained unchanged under `darwin-receipts`.

Before publication, root's review found that `xcstringstool` had synthesized a raw English count format in the Arabic and Indonesian resources. Inspection and focused executions of the already-built binaries confirmed that the initial candidate rendered `١ commands` and `1 commands` for one item. That candidate was held. Its 20 passing checks were never claimed as proof for Arabic or Indonesian.

The additional source correction is confined to ar/id values inside the same new key. The focused supported-locale runner then compiled **one** binary from the same five complete original model files and the verbatim getter. It copied that exact binary into two isolated app bundles, with the complete pre-correction and final catalogs compiled separately.

| Qualification | Pre-correction catalog | Final catalog |
| --- | ---: | ---: |
| Shared model/getter compilation | one exit-0 compile | same binary bytes |
| Catalog compilation | exit 0 | exit 0 |
| Arabic checks | 2 pass / 6 fail | 8 pass / 0 fail |
| Indonesian checks | 2 pass / 6 fail | 8 pass / 0 fail |
| Total supported-locale checks | 4 pass / 12 fail | 16 pass / 0 fail |

The six count cases are 0, 1, 2, 3, 12 and 100. They exercise all Arabic integer plural categories and Indonesian's single category. Each process also verifies its actual preferred localization and an unchanged, preexisting translated `Delete` key. The runtime records actual `ar_IL` / `id_ID` regions. Expected words are independent fixtures; a separate `NumberFormatter` supplies decimal numerals for the explicitly requested region. The Arabic actual outputs include `٣ أوامر`, `١٢ أمرًا` and `١٠٠ أمر`. No ASCII-numeral assumption is used.

The earlier English/Hebrew 20 checks are **reused, not rerun**. The follow-up runner requires the same verbatim getter, the same five original model files, the unchanged original test runner, the same compiler binary, and byte-identical English/Hebrew compiled `.strings` and `.stringsdict` files. All four resource-file hashes matched for both catalog versions. The initial candidate's original English/Hebrew values are unchanged.

## Immutable proof tuple

- Original integration base: `f4ca6f6c44297ae1f196866eb952a071fb4897eb`.
- Pre-review local checkpoint: `b3240c5d698439f3f698dbb6ae79bbb1624b0e2e`. It was never published as a remote commit or ref. `INITIAL-CATALOG.patch` reconstructs its catalog from the public base; its actual catalog bytes and hash are retained in the first candidate receipts.
- Final getter source SHA-256: `ea50b43a349cc44e5f69331677a42ccc5cbd2361dc0061b8b0fe36e80b79a665`.
- Final complete catalog SHA-256: `c2d60447237306440274314406c9299af5ff7ce7754f182804169d2ea3e42853`.
- Supported-locale actual RESULT SHA-256: `4aa7aaa5c8df971c839d485e54a1d97bd3f1a63dc3f33a25200bee13be57e2b6`.
- `FINAL-QUALIFICATION.json` joins the two qualified components and the preserved fallback observation. Native commands, inputs, generated probes, resource manifests, locale outputs and exit records are included in the adjacent receipt directories.

The fallback observation intentionally used the existing English oracle while selecting ar/id resources; its whole-harness preferred-language mismatch remains explicit. It is retained as a bounded observation, not as a passing suite. The later matched ar/id pair uses proper locale witnesses and independent expectations.

The normal compiler-version stderr, including its trailing space, is preserved unchanged. The initial version-stderr aggregation mistake and its correction remain in `MIRROR-CHECK-ATTEMPT01.json`; no native rerun was performed for that evidence-only correction. Product/catalog/test whitespace checks pass; raw version data accounts for the documented evidence-only whitespace notices.

## Scope

This proves the original value getter and real compiled resource lookup. No mounted SwiftUI screen, keyboard action suite, engine, corpus, full application build, physical device, native producer or release gate was executed or claimed. Native jobs and module caches used only this worker's namespace. Original owner campaigns and peer jobs were preserved.

The first claim is Asana `1221159988672052`; the same-key ar/id expansion is `1221160576503111`. Both claims are on task `1220036884173010`. All receipt times are UTC.

## Primary references

[Apple's string-catalog guidance](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog) describes per-language plural variants and integer interpolation. [Unicode CLDR's plural rules](https://www.unicode.org/cldr/charts/49/supplemental/language_plural_rules.html) list the six Arabic cardinal categories and the single Indonesian `other` category. The actual Apple runtime results above qualify the source and catalog used here.
