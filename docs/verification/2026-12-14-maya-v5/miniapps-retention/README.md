# MiniApps plain-file retention — 2026-12-14

## Product change

The plain-result consumer previously created a complete Data value for every attachment on the main actor. Repeated attachment IDs also reread and rewrote the same file. HanlinMiniAppsBridge explicitly permits plain attachments without invented size or age limits (producer 7ee863657323f314f25a6e58bca0aa9ee669e51b, MiniAppBridgeStore blob 6e53a5dcaec0b46e36ee314cba4e2c152bae6b4d).

OtzariaMiniAppsCoordinator now copies a plain attachment through one no-follow descriptor with a fixed 64 KiB buffer. It accepts regular files, validates the size/modification/change-time snapshot, writes through an exclusively created private temporary file, syncs that file, and atomically renames it to the existing destination. Failed copies remove only their own temporary file and preserve any earlier destination. A duplicate attachment ID is retained once using its first displayed name, matching the original first-item selection.

The original retained URL structure, receipt/journal ordering, native editor payload path and 8 MiB native-editor contract remain unchanged. The copy remains synchronous in the existing caller. This change addresses attachment-sized memory allocation; it does not establish asynchronous UI responsiveness or directory-level crash durability.

## Actual verification

- Product base: ce43429796227c55f89872beaf90964b3406afca (PR142); downstream Coordinator only.
- Compiled complete production Coordinator SHA-256 2b2183ebe22348fe9e0789a3639ecc56aa5ca8c985eae7298a1c5f3ef43b8761.
- Checks SHA-256 61d3a795bcb378db96e470d5d5a821849bda005d075246b5a4329e9ff8740b68.
- Apple M4 / macOS 27.2.1, Apple Swift 6.4, Swift 6 language/complete strict concurrency, one compiler job.
- Attempt 02 provider job_48c72a76aba4: compile exit 0 / 30.27 s, runtime exit 0 / 0.282 s,9 / 9 assertions pass. Whole controller 31.16 s; measured peak combined compiler/controller RSS 1,383,923,712bytes within the explicitly declared 2 GiB budget. Retained allocated footprint 162,095,104bytes within 512 MiB.
- Exact 64 MiB + 37 byte binary, empty file, complete replacement, rejected symlink/directory/FIFO/missing/non-file input, and failed publication preserving the earlier destination all pass.
- Runtime peak RSS 74,973,184bytes includes fixture creation and full verification; it is not a copy-only memory benchmark.
- Controller closure twice empty; independent PID/birth/group closure twice empty after provider terminal. Future RAM/growth 0, retained artifacts preserved.
- Attempt 01 was intentionally stopped by the 1 GiB compiler forecast before runtime. Its raw failed receipt and forced-owned-process cleanup are retained. Independent closure later verified all its processes absent. No product pass is attributed to that attempt.

## Independent source review and scope

Noam reviewed the actual downstream diff after the successful runtime: regular-file admission precedes temporary creation; short writes/EINTR and size arithmetic are handled; mtime/ctime/size are checked; fsync precedes rename; exclusive temporary ownership protects preexisting files; first-ID dedup preserves the previous name rule. No blocking finding was reported.

These 9 checks compile the complete file on macOS and execute its Foundation retention helper. The iOS-only caller is covered by source review, not by a native iOS host build. The original MiniApps 44, UIKit/editor/lifecycle and full-application acceptance are separate gates. No signing, release branch or TestFlight change is included.

## Evidence

Raw receipts, stdout/stderr, source pins, the exact controllers, provider job receipts and independent closure observations are preserved in attempt01/ and attempt02/. No user documents or credentials are included; all fixtures are synthetic.

Reporter Maya: agent-65bbc5d07ae5449bb53d47a1fcb97f7a, shared conversation conv-7f1757a35c5a4a8eb58c62eff20d30ae.
