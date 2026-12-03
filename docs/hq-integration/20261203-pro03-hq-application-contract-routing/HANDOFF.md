# HQ application-contract routing — focused control closure

Base: `0bcfe1cbc7de3742bd73046d918f3f3c576d99d6`. One allocated GCP control phase completed: the unchanged baseline reproduced the wrong legacy route and all six candidate methods passed with zero skips. Code and test bytes are unchanged from reviewed candidate01. Root owns integration; no source commit, installer, generator, SDK verification, Apple operation or native acceptance is claimed here.

## Demonstrated source gap

The original preparer CLI already accepts `--application-contract source-v1|package-graph-v1`. The composed guard at the base forwards the explicit, hash-bound `application.application_contract` to both the original reader and installed check. HQ's `prepare_original_hanlin`, however, still calls `read_contract(ROOT)`, omits the CLI selector and requires the old `SCHEMA` constant. A future bound graph contract therefore cannot traverse that HQ path.

The original source preflight already returns its fully verified Vendor review in `report["reviewed_vendor_source"]`. Its committed review is the existing authority for this choice. No additional build-input field is needed. The source preparer and build-input validators continue to admit only the existing `hanlin_source_mode` transition; their strict field sets remain unchanged.

## Candidate change

Only `prepare_original_hanlin` changes in production. For an application route with a retained Vendor source review, it checks the source/mode join and uses the existing `final_integration_source.composed_vendor_module`, `load_application_review` and `application_contract_selection` APIs to recover the explicit selector from the same pinned review. It rechecks the exact committed helper hash and canonical selected contract path/hash.

The reader is the original `selected_application_contract(ROOT, selection)`. A graph selection is passed to the original CLI as `--application-contract package-graph-v1`; omitted or explicit `source-v1` retains the original CLI default and arguments. The proof schema must equal the selected contract's schema. The complete returned proof must also equal the full application observation admitted by the source preflight.

The existing managed-directory requirement, verify-only invocation, profile and installation receipt hashes, marker/proof equality, physical inventory checks, false native/App admission fields, distinct pre-reuse/post-build output paths and full before/after proof equality remain in place. The packages-v1 branch is unchanged. No production JSON, pin, pending graph contract, helper implementation, source-gate validator or producer is changed.

## Actual focused verification

The single normal-UID999 phase was `job_0422274be422`, from 2026-12-03T08:05:21.709724Z to 08:05:25.333824Z, outer numeric exit 0. Its original finite supervisor recorded 3.405916351999622 seconds. No retry or older-suite replay occurred.

The unchanged baseline ran only `test_reviewed_pending_graph_uses_original_refusal_before_cli` and exited 1 with the required `AssertionError: ValueError not raised`. The thin runner retained the actual test instance's calls and resulting report. The observed original CLI was `prepare-hanlin-sdk.py --sha 99cee455f07354153d12e5213e0be68b5bfc37ca --output <owned fixture>/hanlin-sdk-inputs.json --mode application-v1 --verify-only`, with no `--application-contract`. The resulting constructed installed proof used schema `maktabah-hanlin-original-application-source-v1` and exact legacy contract SHA256 `70b9e94c108645bf8a647b8cf23099b46dc4bb544327c56ca93d84cd2c06d422`. This establishes the ignored graph selection, not merely an unrelated error.

The candidate then ran exactly these six new methods; all passed, with zero errors, failures or skips:

1. `test_reviewed_graph_forwards_reader_cli_and_distinct_reuse_checks`
2. `test_reviewed_default_and_source_keep_original_cli_default`
3. `test_reviewed_pending_graph_uses_original_refusal_before_cli`
4. `test_reviewed_unknown_selection_refuses_before_reader_or_cli`
5. `test_reviewed_contract_path_and_hash_are_not_overridden`
6. `test_reviewed_graph_receipt_schema_marker_and_preflight_match`

The twelve original test methods and six original fixture methods remain byte-identical and were not replayed. Only `prepare_original_hanlin` changes among the HQ production functions; the other thirty-five functions remain unchanged.

Fixture Git commits, the FIS committed-byte reader, the composed review loader/selector, the legacy source reader, the unbound graph reader and the original CLI parser/exclusive writer are real. The positive graph reader and installed inspection are explicitly doubled; the Vendor preflight observation is constructed. Those positives establish routing, exclusive output identities and proof handling, not a qualified graph, installed SDK or physical source closure. The pending refusal and path/hash/marker/preflight mismatch cases retain their declared original-reader boundaries. Fixture review digest/reference rebinding affects only the loaded fixture module, never production inputs.

Baseline PID 3202524 was reaped with raw wait status 256 / exit 1; candidate PID 3202576 was reaped with raw wait status 0 / exit 0. Both groups were empty after reaping, and no signal or cancellation was recorded. Maximum sampled owned allocation was 2,576,384 bytes and minimum sampled free capacity 9,391,738,880 bytes. The allocated 30-second phase, unchanged 20-second finite drain, 8 MiB owned cap, 4 GiB free floor and 20-second fixture Git timeout were retained. All six inherited Git routing/object overrides were absent, and all frozen inputs remained identical.

### Exact retained evidence

Canonical controls root: `/mnt/development/projects/evidence/otz-pro03-hq-application-contract-routing-controls-20261203/controls01`.

| Receipt | Bytes | SHA256 |
| --- | ---: | --- |
| `CUSTODY.json` (31 payloads / 1,136,055 bytes) | 5,401 | `523d91e94562ce715e602849789a56e825fb107bf471bb4483257a8b5bc39920` |
| `RESULT.json` | 18,815 | `ff6fae95493e9dcc61787293d846c048fc97595acd15f9e2934835029aa2340c` |
| `baseline-instance.json` (full actual calls/report) | 429,415 | `69e477fcc61ac5fe660e172c2b3b535a34cc80927e1f3da01af4bc10d159983c` |
| `baseline.stderr.log` | 1,007 | `510b33f26bbaae8a4db17ae84a0e59df4ffb5438e17fd0f94dc89c53c43f693f` |
| `candidate.stderr.log` | 1,182 | `bef76d21b85039acdfd4628a7bcf2bafe3f45ada5eee622db31ca26ec5135776` |
| `TOOL-TERMINAL.json` | 3,793 | `9f4cab551a75b3e08db8d434c4d0722c3a454556ee1c1fc8b419cc726a22a891` |

The candidate HQ is 86,603 bytes / SHA256 `4e85ab10b41178ca9f1981f852abfd07c1501d352b9c1089146e3dd2610e2c39`; the candidate test is 27,566 bytes / `be8f6dd0ea16d7341c3fe5a755da8c0b41cab1c409411d29b7eb5719e92c8014`. Only this owned HANDOFF was updated after the actual terminal.

## Current admission limits

At the observed base, the build-input JSON and final source manifest still bind historical `9bcdecfc829d446a773a78b249e894e204b1bcaa` / product `8b60682ca9ad568484c77c59470c82bd3fec372a`; they do not yet select application-v1. The graph contract remains `PENDING_ORIGINAL_GRAPH_QUALIFICATION`, with no qualified installed graph receipt. This correction deliberately leaves those independent producer/source-binding gates open.

The legacy runtime27 imported-source preflight and release dependency checker directly call `prepare-hanlin-sdk.verify(pin)` and expect the old `sha` proof. Those historical entry points are not migrated by this HQ-only correction and cannot be credited for a future graph-mode runtime. Any future adoption of them requires its own source-bound routing and proof-equality review.
