# Actual Apple XCTest SDK typecheck

**PASS**, job `job_4602039b70b2`, completed 2026-12-01T21:26:04.876925Z. The real Apple compiler typechecked all 37 original XCTest source files in 81.664899875 seconds with exit 0 and zero errors. This is test-source SDK typing, not application compilation or UI execution.

Candidate test source: `db9e537207330541af068004dd706104071499c9`, integrated in `3d915d1668b93de2819d666463370b20d5f5171a`. Thirty-five files exactly match the original 6859735 Apple input receipt; only the two owned Reader/Search test files differ. The former Mac input directory was absent, so the entire source closure was reconstructed from Git. No API or host stubs were substituted. Root independently compared every compiler argument: only the 37 source locations and the private module-cache location changed.

The original Swift 6, iOS 27 simulator SDK, XCTest framework/library paths, feature switches, Testing module alias and Expo flag were retained. Full stdout/stderr, command, source map, preflight and execution records are preserved in the attached exact archive. The first bounded preflight timed out before any compiler dispatch; the successful subsequent read established the actual toolchain, resources and absent own destinations.

## Diagnostics

The log contains **1,599 primary warning lines**, equivalent to **3,198 textual occurrences of warning:**. The historical receipt counted 3,198 occurrences. These are two counting conventions, not evidence that warnings were reduced. The complete 2,550,339-byte log is retained unchanged inside the archive; SHA-256 `cd0f279b7211d9ccbf9e376a5d0e13fc6711dc132a4ddeeef57e8b6881282dd9`. No warning suppression or new warnings-as-errors flag was introduced.

## Exact evidence

- RESULT.json: 32,050 bytes, SHA-256 `9dc5e7d310d8d416b8bdd3390dbcfb5e2fd8451a63da4ec08e702ab16df49685`.
- Source map: SHA-256 `386cb5f4c1ebac581ad7009e9fcccffc70a23254b01dbff6b98f1f46527b5d62`.
- Compiler command: SHA-256 `23cd013d4dc6556b9c114eaf9f1b0bbce71cf9740ca667cce3f0bce18470e48e`.
- Exact result archive: 143,720 bytes, SHA-256 `61df11fb151e182da53a24c6d418e845e3b98d095516ef2678fa90962d6bb84b`.

The archive includes the full raw log and all 12 indexed receipt files. Smaller receipts are also available beside it for review. ROOT-INTEGRATION-BINDING.json verifies each source file against the actual integrated Git checkout. Existing same-source component results remain separately scoped; there is no native test execution, Simulator start, full-app acceptance or release admission in this result.

The byte-exact Swift driver stderr ends with one space. The general whitespace check reported that original diagnostic only; it was retained unchanged and the authored Markdown/JSON whitespace check passed.
