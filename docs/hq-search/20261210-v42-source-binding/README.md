# Actual production v42 and native search binding

Live original GitHub metadata on 10 December 2026 identifies SeforimLibrary v42-20261206004418 as the current production database release. The complete Maktabah releases response contains 16 releases. Its newest published native Otzaria and Zayit search packages are both bound to v40-20261123094345. Existing v40 query/installation evidence therefore does not establish compatibility with the current database.

## Verified input

A single isolated read-only v42 database was acquired for the Data, Reader/Study, and Search lanes. Each compressed part and the concatenated compressed stream matched the original release manifest. The extracted database is 4,623,663,104 bytes with SHA-256 a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9. The original compressed SHA-256 is bb7d91b337237a7d52dc67ee14d83ddcf4ac16259df9a5bd21aa4591d0733115. No app installation or user database was changed.

The Data owner reports schema 7 / database version 42, 8,300 actual SQLite books, 8,002,738 lines and 7,063,260 links, with quick_check=ok. Upstream index provenance reports 8,338 catalogue books and 38 separate Talmud volumes. The equality 8,300 + 38 = 8,338 explains a likely catalogue-scope difference; it is an inference, not a replacement for actual native builder counts.

## Native package gap

The original current Maktabah engine pins remain Otzaria d5d59d1269bdf87fb0a6901cf31941726a0c699b (schema 4) and the Zayit port of SeforimLibrary c53ea7b1a034c206f6c96c86188941c64b69ad2a (schema 2). Upstream v42 also publishes a released engine 7.0.1/schema 10 index and a candidate engine 7.5.3/schema 12 index. Those formats are not the existing native distribution contract; their presence is not evidence that a Maktabah-compatible v42 package exists. The original native builders must produce and verify packages against the exact current database.

`SOURCE_BINDING.json` includes the exact live release/asset IDs, source manifest pins, metadata hashes, and acquisition evidence. Raw API responses are retained as lossless gzip, alongside exact small release manifests. All current native package build, query, installation, UI and physical-device acceptance remains open until executed and source-bound.
