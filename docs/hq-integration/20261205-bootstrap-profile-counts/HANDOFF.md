# Original bootstrap acceptance: profile-qualified document counts

## Outcome and ownership

The original opt-in DEBUG bootstrap runner required exactly 18,879 Otzaria index documents in both the install and restore acceptance predicates. This is the miniTest10-v6 count. The genuine production v40 search manifest contains 7,925,185 documents, so a coherent production search installation could not pass either predicate when search installation was requested.

This branch changes only `Source/Otzaria/Bootstrap/OtzariaNativeBootstrapAcceptanceRunner.swift` in product source. Its parent is `c57eaa0b03e09336bb905251cb41851640ade40a`, and its branch is `otz/integration-bootstrap-profile-counts-82e3b3e5`. The work was performed on Scaleway Mac2 in `/Users/m1/builds/otz-integration-bootstrap-profile-counts-82e3b3e5`. Mac1's independently prepared source copy and both shared Git object donors remain intact.

The original runner is a downstream Otzaria path. The source-preparation record checks the maintained upstream `bismillah-100/Maktabah` at `4203de5fd77beb119e5826e039be1a61325f7be0`; this path is absent there. Current task ownership authorizes this narrow continuation. No owner registry, key, approval verifier, SDK, installer, engine, ABI, runtime runner, lockfile, or frozen release consumer was edited.

## Exact change

The search observation now obtains the original installed manifest from `OtzariaSearchIndexManager.validateCurrentIndexSource(databasePath:)` inside the existing synchronous storage scope, in the established order:

1. `migration-<profile>`
2. `database-mutation-<profile>`
3. `otzaria-search-mutation-<profile>`

That original admission API validates the selected database, managed installation, source/build identity, engine resources and compatibility through the existing policy. The bootstrap runner requires the admitted profile/version, database digest, book count, source document count and lexical document count to match the report's database observations. It then opens the original bridge, checks the engine's actual document count against that manifest, performs the unchanged search, and closes the bridge before leaving the storage scope.

miniTest10 version 6 still requires exactly 18,879 documents. The install and restore predicates require a positive actual count equal to the freshly observed expected count. Two optional Codable report fields record the expected count and original artifact identity. Legacy reports without those fields still decode and receive a fresh source observation on restore.

All existing SHA, SQLite, managed-source, cleanup, dictionary, Zayit repeat/filter/reopen, prior-PASS and restore-success conditions remain. The production database-only route with search disabled is covered separately and retains its original behavior.

Whole-file source SHA-256:

| Source | SHA-256 |
| --- | --- |
| Original runner | `636beef525e91ee53d0cfdbd6ca11bf768bcbb5ed2eee2284c473f86d110a929` |
| Candidate runner | `c7a6cd7ff1aec712b3a98bdadcecb5bd1e7ab5aa6b157318c59150110c14d058` |
| Final focused driver | `7ef24e493085372b043df7a438e92bd5d83c9a4da4d367338dd286d10c54d0c0` |

The stored inverse restores the original runner byte for byte.

## Execution evidence

All runs used `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`, Apple Swift 6.4, Swift language mode 6, complete strict concurrency and warnings as errors. The original mac-storage plan, exclusive workspace lock and a real 512 MiB lease covered each compiler phase. Reader's separate small compiler lane completed before these runs.

| Attempt | Actual result | Sentinel job | UTC interval |
| --- | --- | --- | --- |
| First fixture compile | COMPILE_FAILED; no case executed | `job_1809c995e9cc` | 22:30:32–22:30:37 |
| Original source baseline | compile 0; run 1; 10/35 checks | `job_f9cb563540a9` | 22:32:03–22:32:09 |
| Candidate | compile 0; run 0; 35/35 checks | `job_b245f960edb8` | 22:32:58–22:33:05 |

These are 2026-12-05 UTC timestamps. The first attempt omitted `import Foundation` in the newly generated Swift case file. That compiler failure is retained; the only fixture correction was the missing import. It is not counted as a product RED.

The meaningful baseline and candidate use identical driver, fixtures, manifest bytes and named cases. Their complete source-closure files identify exactly which original methods and predicates were compiled. For the baseline, the product comes from the immutable c57 commit, SHA 636beef; the working tree already contained the candidate. The baseline supervisor's working-tree observation is therefore c7a6cd7f, while its compiled-source identity is the 636beef value recorded by `SOURCE-CLOSURE.json`.

The driver compiles the complete original Report, complete `populateSearchState`, both full original `report.passed` assignments and the unchanged production manifest DTO. Only the enclosing private access modifier is removed from Report for the fixture. It also compiles the original Zayit request/result models.

The 35 named checks include the existing 49 assertions across 12 Zayit method scenarios as one grouped check. Those assertions remain literal. Both real production install/restore predicate failures are reproduced by the baseline. Additional boundary controls cover missing or rejected admission, mismatched profile/version/digest/counts, zero and negative observations, engine count mismatch, the exact mini-v6 contract, source-lock ordering, old-report decoding and original non-search and failure fences. The 25 baseline failures are not described as 25 native product defects.

Commands, executed on the Mac:

```sh
/opt/homebrew/bin/python3.12 Tests/HQ/search/BootstrapProfileCountAcceptanceTests.py \
  --repo /Users/m1/builds/otz-integration-bootstrap-profile-counts-82e3b3e5/source \
  --output /Users/m1/builds/otz-integration-bootstrap-profile-counts-82e3b3e5/baseline-foundation \
  --source-ref c57eaa0b03e09336bb905251cb41851640ade40a

/opt/homebrew/bin/python3.12 Tests/HQ/search/BootstrapProfileCountAcceptanceTests.py \
  --repo /Users/m1/builds/otz-integration-bootstrap-profile-counts-82e3b3e5/source \
  --output /Users/m1/builds/otz-integration-bootstrap-profile-counts-82e3b3e5/candidate
```

## Genuine input files and scope

| Input | Bytes | SHA-256 | Documents |
| --- | ---: | --- | ---: |
| Existing miniTest10-v6 fixture | 4,467 | `ae3bd170dc4650806a9fdda1beefe682eeefb5abde886363d6feac999603f8d4` | 18,879 |
| Canonical v40 manifest | 7,413 | `c10824ac3cc38514b64cb59e0c588c8b56d5d86ac3213bcd56bd75048cfb2b8b` | 7,925,185 |

The v40 file is a byte-for-byte copy of the existing read-only canonical manifest at `/Users/m1/validation/otz-final01-corpus-v40-20261203/otzaria-search-manifest.json`. Its source database has 8,259 books and SHA `8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01`. The original DTO decodes both files.

The engine, database, installed-source admission and storage-lock boundaries are explicit doubles in this focused test. Thus this is source-bound Swift component acceptance, not an installer run, live lock test, native-engine run, UI test or full application acceptance. The genuine native v40 engine/SQL evidence in 3c948a5e remains separate; none of those tests was repeated for this fix. Source checks for the original admission API, policy and locking contract are recorded as provenance, not as compiled coverage.

## Retained operational evidence

The raw packet preserves the initial Mac2 storage hold before clone, the later successful admission with live leases, Mac1's pre-spawn EAGAIN results, all source preparation, the full before/after Swift sources, commands, toolchain output, compiler/runtime logs and terminal lease records.

The successful physical source preparation ended with a TypeError in its final summary print after writing the fixtures. Its original failed Sentinel result and original closed-ledger snapshot are preserved. A separate source verification confirmed the actual files and corrected the live terminal exit record to 1; it did not rerun the clone or claim the failed wrapper passed.

An early coordination message carried forward the old foreign 8 GiB reservation. The actual original guard did not do so: the 22:22 admission records SDK 13 GiB and a different Notebook 2 GiB lease, with the completed Hanlin lease absent. The obsolete estimate was corrected in coordination. Subsequent compiler admissions use live leases and the original 4 GiB shared margin.

Every compiler lease is closed. No source corpus, index, user database, existing receipt or shared Git donor was deleted. This handoff is ready for root review and ordinary integration; application and release acceptance remain with the original release campaign.
