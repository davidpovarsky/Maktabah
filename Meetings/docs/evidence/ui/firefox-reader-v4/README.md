# Firefox reader validation — Orly V4

Executed 2026-12-14 against the original SourceReader component at `52ba527408703ca41e353e062fde0198b19e2eea`, SHA-256 `bc24cbf21f51069372670da9a7b402fbbcf9ac894ba7cc04da60f561e078a2ca`.

## Observed result

- Firefox 162.0, Playwright 1.66.0.
- Original readiness driver: **8/8 PASS**.
- Original search/lifecycle driver: **7/7 PASS**.
- Both runs used actual React, the original component, original PDF.js worker, image/PDF fixtures and unchanged assertions. No page errors.
- Both child process groups were absent on completion. Product source hashes were unchanged.

The only changes in temporary copies of the two original drivers were `{chromium}=require('playwright')` → `{firefox}=require('playwright')` and `chromium.launch(` → `firefox.launch(`. No tolerance, fixture, assertion, timeout or component changes were made. The browser change adds previously missing Firefox component coverage; it is not an additional product fix.

Each subdirectory contains the actual result, screenshots, stdout and a ROOT-RECEIPT with original/executed driver hashes, source hash and cleanup outcome. `runner-source.py` preserves the exact executing script; paths and output directories are from this run and must be replaced with fresh owned paths for reproduction. It expects the original drivers from commit 52ba5274 and the exact dependency harness documented in the corresponding reader readiness/lifecycle evidence on that branch.

## Scope

This is actual browser component execution. It does not create a room, contact a broker, enable media, execute LiveKit, prove physical-device behavior, or validate a full app/release build. The separate room/RTC gate remains open.
