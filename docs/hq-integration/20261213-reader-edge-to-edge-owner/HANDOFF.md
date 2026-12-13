# Owner-requested Reader edge-to-edge correction — 2026-12-13

Base: 61ef2a4e1e7f235116618cf432e9756ec60ccea4. Visual reference: Zmanim-iOS a9448872be1f193b0c55391a1094d2cc077e443d, HomeView.swift and WeatherAwareHomeContent.swift (native hidden toolbar backgrounds and safe-area background). This is a separate source candidate, not a release or a native PASS.

- The selected tablet Viewer publishes hidden only while a book is active. Empty Library and selected non-Reader tabs explicitly publish visible. The document-tab strip and its original scroll policy are unchanged.
- The compact pushed Reader hides its global tab bar independent of local toolbar gestures. The Reader no longer calls the old always-visible iPad helper (other screens retain their existing policy).
- Reader content and detail backdrop extend vertically under floating native controls; native navigation/bottom toolbar backgrounds are transparent. No global navigation replacement, fixed offsets, status bar removal, or TextKit inset changes.
- The existing Reader More menu provides app destinations on iPad without a new persistent control or closing books.
- Existing two test selectors are retained, but their obsolete positive system-tab assertions are replaced by the newly authorized hidden-bar requirement, scroll and TOC/Inspector transitions, visible global destination after leaving Reader, and actual reader viewport overlap/screenshot. The original test runner and release manifests are untouched; integration owner must regenerate/review protected-source receipts through normal workflow. Tests not executed at publication.

Acceptance remains OPEN: actual iPadOS 27 portrait and landscape (11/13 inch), compact/multiwindow, RTL/LTR, dark/light, Otzaria and Sefaria, sidebar and Inspector open/closed, first/last text, search focus/annotation/scroll restore, document tabs and return to global tabs. Do not infer Native acceptance from source parse. No active checkout, SDK, signing or release branch changed.
