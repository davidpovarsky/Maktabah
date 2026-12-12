Publication note: all "no branch/publication" statements below describe preparation. Ariel now approves evidence-only publication of 17 docs paths; this remains incomplete and is not executable intake.

# Tamar / Zayit cold-open and source-recovery handoff

Status: BLOCKED_SOURCE_HOST_UNREACHABLE. This is an INCOMPLETE recovery packet: 11 of 14 exact source payloads are available. It is not an executable intake or Apple/package acceptance. Prepared on 2026-12-12 for Ariel and Eitan; no new product edit, build, test rerun, packaging, workflow dispatch, branch or publication.

Agent agent-1455ef1652d541dc8323292dc22bb6d3; run chat-c4f6da10b60442b1845e8355000ce8c5; parent conversation conv-58f13cb2966d45e2b6ec953a516bda90. Mailbox https://app.asana.com/0/0/1221440583956816/f .

## Source boundaries

Current release base: 61ef2a4e1e7f235116618cf432e9756ec60ccea4, tree 394a5ee6c11463031d154035ea8562eb0036af3f. Its Distribution currentIndexSchemaVersion and packager require schema 2; database_identity.rs is absent. Its running Apple/release lane belongs to Eitan and Codex agent-16b4e8dadb424a52b38f3253b482718b and is unchanged.

Local donor: 3faf1eaa236deff7c24a3e76a51340c289089171 at /mnt/development/projects/otz-core-reader-study-04cf8e1a/search-zayit-publication, branch otz/zayit-source-publication-04cf8e1a. The worktree was clean when all 14 deltas and full hashes below were read. Compiled original source 8b2437c413e204b1bc4251bac9e2299c84102ef8 is whole-tree equivalent to 37de5a19ca0b036e7fcaf6daf1843f719d71875d, tree 74aaa017a9f653e3ba09467340e29cb3ea9498e4. Subsequent changes through 3faf are eight test/runner files, not these product inputs.

GitHub GET /git/commits for 3faf and 37de and /git/ref/heads/otz/zayit-source-publication-04cf8e1a returned 404. The same API successfully returned 61ef and its exact tree as a positive access control. GETs for the three missing Swift donor blobs also returned 404. Remote availability of those donors is not established; the original SOURCE-PUBLICATION-MESSAGE-ONLY receipt explicitly says unpublished/no push.

## Cold first-open finding and existing protection

The ONE original schema3 full-v42 query run passed 19/19, job_f1a887a70960, 2026-12-12 18:23:04-18:24:08 UTC. firstProcessOpenSeconds=58.323940486996435; sameProcessCacheReopenSeconds=0.03519642900209874. These measure whole engine open on one GCP CPU, including source admission, Tantivy, lexical and SQLite opening. There is no separate SHA-duration measurement and no Apple latency/SLA conclusion.

The existing database_identity.rs (original fix 91a866b5df33a7f5d4a308b37a95757802e018a7; equivalent local publication 7a36ab32088fcac12402c1931c33aec9250d7d9d) admits actual matching SHA-256 bytes only after stable pre/post file observations. Its Unix process-local cache holds at most eight completed verified keys: canonical path, size, mtime, device/inode/ctime and expected SHA. Alias retargeting and nonempty WAL/journal are checked again. No on-disk trusted hash shortcut exists. A new process must verify bytes again.

The unchanged Swift repository actor checks cancellation before and after the synchronous original C factory; after cancellation it closes a newly created handle and publishes no configured state. There is no C ABI interrupt/progress operation. Nine original identity tests, three live-change controls and independent cancellation 10/10 are retained existing evidence; no replay was performed here. The independent cancellation contract explicitly does not interrupt SHA and makes no Apple/UI latency claim. The 19-check original runner has a 120s per-frame bound and 15s process wait, not a cold-open product SLA.

No speculative optimization is proposed. The next useful performance gate is an owner-allocated measurement using the genuine current Apple framework and exact source/corpus. Preserving the validated process cache, canonical identity, journals, leases and cancellation boundaries is mandatory. Moving work to a prewarm step would move cost, not establish lower cold-open latency; persistent trust or a new cancellation ABI requires its own original acceptance.

Existing records: source task https://app.asana.com/0/0/1220539465608963/f , story 1221389166039102; independent QA story 1221390001369228 in task1221095598383535. QA source-review SHA 8a9de0a2acdf370dac2745d7f3d64480f19a6eb9aab366b75d21e7b6af23ba73. No separate first-open or 7GiB-owner task was found in Noam's 73-record map.

## Original native and producer evidence

All paths here are under /mnt/development/projects/otz-core-reader-study-04cf8e1a/.
- Producer native-build/zayit-schema3-v42/RESULT.json: 5c0d96551ed5b962b7edcfeee2795180eb16f9a8cec6e6a9f1ce07c4e23208eb; PASS on 2026-12-10, 8300 books, 4176761356 index bytes, 71 retained files. Peak build bytes5225258813.
- Producer INPUTS.json: b2adf4c2367e604704d0b7af21e650628a014e4d2436f980ca164000de301c14. Twenty-five input identities were checked against current source before the query. The complete original rows are not recopied into this incomplete packet; GCP became unreachable.
- native-build/zayit-schema3-v42/native-query-01/RESULT.json: 72e3c9df55d76738ffe205c2e0a921808830e08a158e6b538218c39d0ff39a26, 19 PASS/0 FAIL.
- native-build/zayit-schema3-v42/native-query-01/INPUTS.json: 355c9a3562b651345aa3d10831c166fce3d7de7d3f6d587d49a8f57fa597aeb1.
- native-build/zayit-schema3-v42/native-query-01/FRAMES.json: 20f25c7c03056206220386f261a1f064720c2c7e6640d0e982805bc9e0292604.
- Original Tests/HQ/search/run_current_zayit_schema3_queries.py: 44faa1ec6eaded7664ce8060ca174e9b14723cd441746acca3f00bb259dc75f3, 8063B, unchanged.
- Query supervisor RESULT: 5150ce7f0841c207f690b7b2479c090769d37bad18224aacb9c634ef9e66cd02. Peak owned RSS139726848B; final process closure verified; source/index unchanged.
- v42 database: datasets/v42-20261206004418/seforim-schema7.db, 4623663104B, SHA a4a5806e8812049072409442e0a6d9cad97e53036659bdd5ddbbaf02fe3059e9.

The copied Asana handoff is a discussion record, not a replacement for raw RESULT/FRAMES/INPUTS. Raw native evidence remains preserved on GCP and was not fabricated or claimed copied. These passes do not apply to schema2 release61ef.

## Apple source and packaging handoff

Existing original Mac1 source packet /Users/m1/builds/otz-zayit-schema3-04cf8e1a/SOURCE.tar.gz is 49170B, SHA616268ce72263c96c652b75a78c98802c783bd62e71ab098c117403d735f2dd0. The extracted source/SOURCE-CLOSURE.json is18061B, SHA2eda5426bb7dd6be27484faf446d0581831312a2ec2e3faba6f9ae452a7eaa17, matching GCP native-build/zayit-apple-source-37de5a19/PRODUCER-CLOSURE.json. Ten Rust delta payloads match this original source exactly. The packager payload is concatenated from two retained full source reads with one identical overlap line and verified against its original8561B/SHA below. Three Swift files remain missing.

Closure status PREPARED_NOT_EXECUTED and SOURCE-STAGING status SOURCE_STAGED_NO_BUILD are historical preparation records, not a current Apple PASS. Original producer: bash Vendor/ZayitSearchPort/Scripts/build-ios-xcframework.sh, script SHA fd36b637c38582a1aa322553bc252cfa6f72f5c3f486410ac12e15d7cbacc1d0. It requires its original targets/headers/paths and exact lock/toolchain/SDK binding. The retained old local-engine reuse guard does not admit current Cargo/schema/identity changes; do not widen it or relabel an old artifact. Genuine build + original current-source native controls + app/device gates remain Eitan-owned future work.

Original packager: Scripts/package-zayit-search-artifact.py at donor SHA b17d9bda50893a30a001d33c67994f3aed9b186d573ab3df32c74b80b2d5ec3b. It requires schema3, deterministic canonical manifest identity, exact compressed part hashes and source-range verification for reused parts. Use zstd19/worker1 as in original route. The closed index has68 payload files; .managed.json and two empty runtime lock files are retained outside the original hardlink projection, not deleted. Source metadata SHA4bd66c5b83172dfa2cc787b8c420d6e4589854460e8f59dfc3a01db16ece40d0.

Historical native-build/zayit-v42/package-current-v42.py and continuation are hard-bound to the old schema2 source/receipts. They are not launchers for the corrected schema3 output. Preserve their failed3300s attempt and valid source-range continuation. Original packaging reserve is7GiB (7516192768B) throughout, plus room for new output; it is not a7GiB total budget. Last successful GCP inspection18:31:35Z free1974665216B, below the reserve. No packager was observed then; absence is not an ownership release. No current dedicated packaging owner was verified. Ariel must coordinate storage and a single future writer with Eitan.

GCP Sentinel later timed out (hreq_615614c2b1364d37, hreq_4070486736ef4d26); Lior's existing pinned Mac1 SSH alias also timed out and the host disconnected. No further retry, restart, credential change or fallback corpus copy was attempted.

## Exact 14-path delta inventory

Base is61ef; donor is3faf. Base blob and SHA-256 pairs are retained in MANIFEST.json. Two entries are additions. The available payload directory contains only11 originals; missing: Source/ZayitSearch/ZayitSearchDistribution.swift, Source/ZayitSearch/ZayitSearchSessionController.swift, Vendor/ZayitSearchPort/Swift/ZayitSearchDataValidator.swift. No executable patch or14/14 intake is provided.

| Change | Path | Donor blob | Donor SHA-256 |
|---|---|---|---|
| M | Scripts/package-zayit-search-artifact.py | 36a0796a3bed9c72df6dc86a4b1f6c34a1a996a2 | b17d9bda50893a30a001d33c67994f3aed9b186d573ab3df32c74b80b2d5ec3b |
| M | Source/ZayitSearch/ZayitSearchDistribution.swift | 4a3078cc2061bf25aa110e6e5f59babeca8487d4 | 7f166bde31962fb9bba70e98be555dd53722db5a01c0a76af61ffe903ff371cf |
| M | Source/ZayitSearch/ZayitSearchSessionController.swift | bad138411b12711fb0f195f539337358c2856e39 | fbadf97db872d979df9cdaf1e77519c900e4e93e916baf5a7b7945a0adc07ad3 |
| M | Vendor/ZayitSearchPort/Rust/Cargo.lock | d512e4cdfa064b85ca08e79f8b37cc011d379882 | efb295fc7b6cea8189c7ef35c6a51bb51d3284cc5378eb1f709334a85085a234 |
| M | Vendor/ZayitSearchPort/Rust/Cargo.toml | 757731c7804821fb86f62de7b19c012c8165eb19 | f36ea6c4dffba0f8aed23afd4cba62890e858f1df2a2a3a13807be17baf8eb8b |
| M | Vendor/ZayitSearchPort/Rust/src/bin/zayit_index_builder.rs | 1a69414c5f058cbc8090ef839561fc43f086541d | 35fce38f110c72d099d49b04ae873b4a61c5c3110fd236a8e039caa8fb618213 |
| A | Vendor/ZayitSearchPort/Rust/src/database_identity.rs | f3ce5feb2dee4840c3d8ea761847d578306e1974 | ca82d4c822e23d5b78008a6ee4c4247d75b962cdac84005c747fdd36c7f6dc67 |
| A | Vendor/ZayitSearchPort/Rust/src/database_identity/tests.rs | de96354971791cfe577308b97cd39e91676bcf4c | 559745b819faeec074d83a8782682d3f131524f06f131b4bf4b12726997b095c |
| M | Vendor/ZayitSearchPort/Rust/src/engine.rs | 22735908baff0836ed2f4589d0c88986b784bd35 | c8a029eb3f7fb7e20415e3c91e18db3e455885d898815a59a703251afc86132e |
| M | Vendor/ZayitSearchPort/Rust/src/hebrew_text_utils.rs | a3880400a550b8beea2dbdb643914175d364486c | 81159f73dad199b4f6d88f3458f24b597c0fa32dbc9e84a6bb47857a9ee9e2fb |
| M | Vendor/ZayitSearchPort/Rust/src/index_schema.rs | 9caddbe6edcbe31274d0a87560e2260e5c0ce275 | 390cf66a71fda8f63433bf21cfab9dbb3f7ad484d3f987ea0a39dfdb9c9d1e8f |
| M | Vendor/ZayitSearchPort/Rust/src/lib.rs | 58050e13c0a2286ed567ab03fcf019a854cc41cb | a8997e04d15320fc053aefb0199587927a149b210223b1d9f1c88d0d83195411 |
| M | Vendor/ZayitSearchPort/Rust/src/snippet_builder.rs | 95f99797e305eafa3b8e311b7168da5c6e952207 | e35de99babc49edb6f042c8e71df3c6992182e0b49b249a4df5f5f2d9fa1afd8 |
| M | Vendor/ZayitSearchPort/Swift/ZayitSearchDataValidator.swift | 0e999afa7a676f4f292b73a0a38c6d18c4737591 | 2c0f9d7387d010ba150938cd7c129522c36fce64e7fa68e885edd8b78a075b1f |

## Next owner action

Recover those three exact Swift blobs and the raw25-input/19-result provenance from the original source host, then complete a fresh immutable docs-only intake against61ef for Ariel's review. A proposed preservation branch is otz/ariel-zayit-recovery-evidence-20261212; publication requires Ariel's review. Actual source integration, Apple build, signing and release remain with Eitan/Codex. No new Vendor branch, PR or workflow dispatch was made.
