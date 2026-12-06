# R03 native completion — original accepted-source pagination

## Actual result

Product commit: 0e175a249f9eebf6a91ca6de41ac3e78c1c63284.
Native executed input: c1f9b4d8a1b9dd408515f594c007a461c9cda6a0.
Branch: otz/search-page-source-e4c21e0a.
Base: ef56aa2107fa8c240929a89f9aa036d3f4750b14.

Candidate: 24/24 cases, 202 assertions PASS.
Baseline: 16 PASS and 8 expected FAIL, 202 assertions evaluated.
The complete fixed oracle was committed before the first native invocation.
All 30 input files retained exact bytes before/after execution. No prior engine150,
legacy updater, menu, G4/G5 or Study suite was replayed. This was the first and
only native invocation for the slice.

Actual Mac1 job: job_2a60b0c1136c (authorized GCP pinned SSH transport only).
Native owner PID92845, lease483e9a243b814854f1a3eb99.
Started 2026-12-06T20:24:25.817240Z; lease closed20:24:43.906855Z,
exit0, estimate0, childnull. All exact fixture tasks and gates were drained.
RESULT SHA256: 9162b6c0ae4a206620fd849e163561337ae3ee2321aaff56b20503d96515ddce.

Actual compiler: Xcode27.2 Apple Swift6.4.2
(swiftlang-6.4.2.1.9 clang-2100.4.1.1).
Explicit component target arm64-apple-macos15.0, original MacOSX27.2 SDK.
DEVELOPER_DIR was set only on the child invocation; global Xcode selection unchanged.
Compiler/version/argv, all cases/assertions, source hashes and native binaries
are retained in the exact evidence archive and readback manifests.

## Sole product delta

Source/Otzaria/Search/OtzariaTextSearchViewModel.swift
- Before SHA256 e7f64f2be16a152e909a855cd3e4afe1d6e60446b58bb1f9361822fa3a1e0332
- After SHA256 ffa889ae7f570b58506d51633ed526fd4f26b069efda185b40a2c51b43d2f3b3
- Complete PRODUCT.diff SHA256 09c801ca9b190ad0ad3b000e9146785d218bb71c2f36a746f8c1fdacb477cfd3
  (lossless UTF-8 text in PRODUCT.diff.json; raw form in the native evidence pack).

A continuation previously obtained a fresh repository observation for each page.
Thus a supported invalidation, installed metadata change, lexical refresh or
A→B→A between pages could append results at a cursor obtained from another
source. The original repository already exposes publicationRevision and a raw
resource fingerprint. No repository change was needed.

The VM now pins that original witness after first-page resultStore.apply has
succeeded and before publishing row/hasMore changes. Every later page compares
against the accepted first-page witness before querying and before publication.
Clear/new search retire the pin. Mismatch follows the existing clear +
invalidateSourceReadiness route, revoking the original ledger; it never becomes
an accepted empty page. Ordinary same-source errors preserve rows, original
consumed offset, error feedback and retry. Explicit new search starts at zero
and may establish a fresh first-page witness.

No engine/FFI, storage locks, repository, installer, source metadata, stable-hit
calculation, raw offset, ledger, request options, UI, SDK or PBX change.

## Fixed new cases

The eight original failures were exactly:
- fingerprint_replaced_between_pages
- revision_changed_same_bytes
- a_b_a_original_revision
- unavailable_witness_before_page
- third_page_keeps_initial_source
- failure_then_source_replaced
- failure_then_aba
- readiness_refresh_retires_continuation

The sixteen companion controls include same-source pages, dedup with original
raw consumption, original page-error retry, replacement while querying/mapping,
publication rejection, old completion/rejection versus a newer search, clear,
first-page storage/source rejection, original path/profile/backend guards and
preservation of the submitted Hebrew query/options. See CASES.json and the raw
matched runtime reports for every assertion.

## Real compiled closure and explicit limits

Six whole original product files compiled with genuine Apple Combine/Foundation:
the VM; OtzariaSearchMode; OtzariaSearchModels (original request/page/result store);
OriginalSearchPageLedger; original SearchResultItem; complete LibraryBackendModels.
The fixture appends same-file task/cursor read accessors. It rewrites no original
method body or visibility. Whole original repository source is preserved as a
witness but not executed.

Repository query/witness scheduling, index/installer/database/profile selection,
and clipboard conversions are controlled ports. No real engine, database,
installer, app, iOS UI, AppGroup, device or TestFlight acceptance is claimed.
Previously accepted native full-v40 engine150 evidence stays separate and reused.
R03's broad real-app metadata/load-more/open-result criteria remain open.

## Resource and process qualification

The ORIGINAL fresh storage/lock/lease/RAM admission passed:
14,025,072,640 bytes free; 536,870,912-byte component growth forecast;
4,294,967,296-byte OS margin; no other registered live storage leases;
5,017,255,936 reclaimable RAM bytes against a 1GiB component forecast.
After completion, free bytes were13,701,275,648.

The retained original ps snapshot shows ten foreign Swift frontends. My added
secondary pgrep expression contained unescaped clang++, returned exit2, and an
incorrect stdout-only check treated its empty output as no compiler. The exact
diagnostic is retained in PROCESS-GUARD-DIAGNOSTIC.json: "repetition-operator
operand invalid". The original supervisor and ADMISSION01.json are unchanged.

This is an operational predicate defect, not evidence of compiler exclusivity.
No exclusive-resource or performance claim is made from this run. Original
resource gates and all source-bound functional assertions remained unchanged.
No foreign process was stopped or modified. Future process admission must use
valid literal matching (clang[+][+]) and explicitly distinguish pgrep exit0
(matches), exit1 (none) and all error exits. No retrospective admission or native
replay was performed to hide the defect.

## Ownership, integration and remaining gates

Actual upstream HEAD/main4203de5fd77beb119e5826e039be1a61325f7be0 has no
Source/Otzaria namespace in its complete711-node tree. Fork history traces the
file addition to a96cdf9839a07aae9b36eae272b53e3216940891. The sole product file is
DOWNSTREAM_OWNED. Exact upstream comparison, 49-Mac1/52-Mac2 ownership scan,
historical unavailable-target failures, Git preparation failure/recovery and
source/proof bindings are preserved.

Root owns integration of this exact source and the full native app gates.
The current frozen release consumer, sibling TOC/Study/session work and all
shared SDK production source are untouched. Revert only the sole product commit
to roll back this source pin; no data/schema migration or persistent format
change is involved.
