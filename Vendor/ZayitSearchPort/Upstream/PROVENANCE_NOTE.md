# Upstream Provenance Clarification

Although this directory is named `ZayitSearchPort` (reflecting the Zayit search
UX and attribution context noted in `../LICENSES/THIRD_PARTY_NOTICES.md`), the
pinned Kotlin search-engine source files enumerated in `UPSTREAM_MANIFEST.json`
and `UPSTREAM_COMMIT` are sourced specifically from:

- **Repository:** `https://github.com/kdroidFilter/SeforimLibrary`
- **Commit:** `c53ea7b1a034c206f6c96c86188941c64b69ad2a` (2026-07-06)

Automated provenance and upstream-sync tools should resolve the pinned commit
against `kdroidFilter/SeforimLibrary` (not `kdroidFilter/Zayit`), matching
`Vendor/ZayitSearchPort/Scripts/sync-zayit-upstream.py`.
