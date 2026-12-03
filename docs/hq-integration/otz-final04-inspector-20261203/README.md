# Original Inspector forward integration

This is the original Sefaria / TorahInspector consumer intake for OTZ-FINAL-04. The shared branch already contains the independent Sefaria implementation through PR10, merge `3f3b6d45c2d4a5f2c4f11564b7cfd51597f81488`.

## Source and graph

- Original strict Sefaria producer: `665def4ff943240b97a1b3b2197f5f812dbb5476`.
- Original seven-file shared Inspector producer: `ad5cf05630379db7356dfbbae0ce7aeca0699195`.
- Original Inspector worker: `b2495e9e91efe9c781f8818bdb610ebaac8f23e3` plus Kit pin `a7ec5db73ae0af1233f6e02b38218c74d5ff3bf9`.
- Forward intake on the merged source: `082591d5c5971dff7de8cb2c8ba088b16b8e7e05` and `2ba4ed114e24eb7709cd7013ac054e9f26c62a1f`.
- Required original Kit: `fc4b0aca347e6ad9f9172231b3f06d0fba184fea`, tree `b077537bdf3514e1c3a89165688e0b9006715d95`.

The seven consumer files and all three Kit pins form one forward compatibility gate. Kit96 changes Core definitions relative to fc4, so a Kit96 native artifact does not establish fc4 ABI compatibility. This intake neither rebrands the old SDK nor admits a mixed binary graph.

## Executed original test

Mac1 job `job_e39b35b94869` finished at 2026-12-03 20:52:29 UTC. Apple Swift 6.4 executed exactly `strictNoFillPreservesOriginalProjectionAndIdentity`: **1 passed, 0 failures, 0 skips**.

The compiler used 26 exact consumer inputs and 48 exact Kit inputs. Input bytes were identical before and after. The fixture exercises the original SQLite/Zstd corpus reader, exact text and canonical references, rejected source/edition/profile/generation substitutions and a missing source row.

The first attempt stopped during SwiftPM dependency resolution, before compilation or test execution: both staged packages had the directory name `source`. Renaming only the owned consumer staging folder to `Maktabah` removed the package identity collision. Its failed result, log and staging correction are retained under `raw/native/`; no source or test selector changed.

## Evidence scope

The original raw packet `otz-final04-inspector-native-a7ec5db7.tar.gz` is 46,173 bytes with SHA-256 `4ed4ee7ae4da2dea4eed8e998b01405a713fd69dcc65f3f18871a50744a95266`. It remains at `/mnt/development/projects/evidence/otz-final04-inspector-fc4-20261203/`, alongside the individually verified files copied here. `MANIFEST.json` binds every retained member.

The earlier Sefaria native equivalence record correctly identifies a 27-line current LibraryBackendProtocols addition. Its earlier 10-method evidence was retained as historical, not silently promoted. A separate current-graph qualification is being delivered by the Native acceptance worker.

## Gates not established by this component run

- A coherent current UnifiedDocumentsSDK / Provenance / original editor graph and matching Apple ABI.
- Native mounted Inspector behavior, accessibility and three detents in each application.
- Actual installed App Group permissions and shared corpus reads across Notebook, Pinkha and Otzaria.
- The matched original v40 database and Zayit index installed by the existing wave 1 owner.
- Hanlin inside the same original sheet, original rich draft transfer and application release acceptance.

The original SDK producer, shared product and release owners retain their roles. No alternative engine, editor, corpus or upload path was introduced.
