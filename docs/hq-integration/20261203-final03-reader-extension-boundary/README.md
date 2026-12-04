# Original reader boundary for system extensions

The accepted original1797 Spotlight/R3 source excludes foreground PullDirection, PullNavigationIndicatorView, ReaderTextIndexMapper and iOSIbarotTextView with MAKTABAH_EXTENSION, while compiling the original iOSCustomIbarotTextView used by LibraryStudyTextBlock. Current1642 moved that original compact UITextView to the front of the same file and lost the conditional boundary. Extension targets consequently exposed the foreground ReaderViewModel and application-wide ReusableFunc.getTopViewController dependency.

This patch restores the same original conditional scope in the current layout: one #if immediately before the Pull Navigation Indicator section, and one #endif at EOF. It changes no body, type, renderer, scroll, focus, selection, annotation, presenter or scene behavior. Removing the two added lines reproduces the complete previous source byte-for-byte; the original compact UITextView prefix is unchanged. All seven guarded top-level declaration names match the original donor.

FINAL02 retains ownership of active deferred-scroll/focus lifetime edits in this file. This tiny additive patch is coordinated in existing Asana mailbox1221124574832560 and must merge normally with those edits; do not replace the current file with the old donor.

BOUNDARY.json binds all source hashes and the exact source-only acceptance boundary. Full Apple target compilation and runtime remain required; no native PASS is claimed. The companion target manifest should use the current original Array+Chunked.swift helper instead of the obsolete old ReusableFunc.swift array-helper path. Root owns that membership change.
