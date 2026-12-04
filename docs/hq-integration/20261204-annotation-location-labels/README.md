# Annotation location labels

The original macOS annotation outline displayed Arabic Part/Page labels regardless of the interface language. The same original formatter feeds both the visible cell and its row-height measurement.

This leaf changes only two label literals in `AnnotationRowHeightCalculator.pageAndTagsText` to `String(localized: "Part")` and `String(localized: "Page")`. It uses the existing main string catalog: Hebrew חלק/עמוד, Arabic الجزء/الصفحة, Indonesian Juz/Halaman, and English source keys Part/Page. Arabic label values are exactly the former literals. The original `partArb` and `pageArb` strings, missing-value placeholders, punctuation, tags, titles, grouping and height calculation are unchanged.

## Source and ownership

Base: `6d5f7cd5bbe7bb406438a17af88c60caec6a9152`. Branch: `otz/completion-annotation-location-labels-20261204`. Sole product path: `Source/Features/Annotations/macOS/OutlineView/AnnotationRowHeightCalculator.swift`.

The file is upstream-owned. Current upstream `bismillah-100/Maktabah` main is pinned at `4203de5fd77beb119e5826e039be1a61325f7be0`; its affected line is identical to this leaf's original line. The observed compare merge base is `a0ed0df908a6cb38bc459d4baaeb400f447b2fc4`. Only the small localization hookup is added; other upstream differences and the existing downstream title fallback remain untouched.

## Verification and limits

`SOURCE-QUALIFICATION.json` binds six complete original source/catalog bodies to the immutable base Git blobs, records the real display/measurement callers and existing Reader citation localization policy, and verifies the exact whole-file inverse. `PRODUCT.patch` is the actual zero-context product diff. `DIFF-CHECK.json` records the staged whitespace check. The current catalog parses, selected translations are present, and the product inverse restores every original byte.

This is source, catalog and caller verification. No new test suite, compiler, native/AppKit UI, App, SDK or database execution occurred. No runtime locale-rendering or full-product acceptance is claimed. Original editor/native owners and all existing acceptance gates remain protected.

Rollback is the reverse of the two substitutions shown in `PRODUCT.patch`; it restores the exact original formatter blob `68c5ff05dc7e5f983ea0bb2f843a1b73bbec5bfa`.
