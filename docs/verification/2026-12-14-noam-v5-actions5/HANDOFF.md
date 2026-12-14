# Original Actions5 qualification and launch-context recovery

The original five Sefaria installer scenarios now pass **5/5, with 48 checks and 18 HTTP requests**, through the existing authenticated SSH context. All three original compiles pass. The preceding real 0/5 SIGTRAP failure is retained separately. No product source, oracle, security setting or permission changed.

## Source and scope

The current reference is `93fd7c78a32d7b1e3be61ce6e62ce6b325c2208a`. All 18 original source inputs have the same mode, Git blob, bytes and SHA-256 as revision `4d0d4305913813133af8b64cdf1ed5768a57fc5d`; the 26 pinned ZIPFoundation inputs retain revision `22787ffb59de99e5dc1fbfe80b19c97a904ad48d`. The private original checkout and the shared ZIP donor are preserved.

The three original compiles and all five selectors are unchanged: `snapshot-package`, `snapshot-work`, `successor-work`, `latecancel-package`, and `latecancel-work`. No debugger, product edit, oracle change, selector omission or guard relaxation was used in attempt01.

The new owner/run/conversation and private directory were rebound. The current storage helper differs from the original pinned helper in exactly one host-name string; reversing that string reproduces the original complete SHA-256. `STORAGE-HELPER-PROOF.json` and the exact delta document this. The two storage pins and dependent seed hashes were updated only after independent review.

## Successful original continuation

Provider `job_0ed2e2f466c4` returned success at 18:35:36.764359 UTC. The original Mac controller reported `ORIGINAL_FIVE_COMPONENT_PASS` at 18:35:36.667039 UTC; the full interval from the entry grant was 56.23 seconds inside the original 600-second limit. Peak aggregate RSS was 370,917,376 bytes and maximum new allocation was 73,035,776 bytes.

The five selectors passed 8, 8, 14, 9 and 9 checks respectively. Snapshot cancellation preserved all committed bytes and physical file identities, released only its owned slot, and did not publish completion. The successor case rejected a competing owner and completed its own publication. Late cancellation preserved the already committed archive and state. The source-bindings file is byte-identical to attempt01: SHA-256 `570acfe18140d6b6fb2a9927e5614dd53968e572725297cbcb0c9a8172b78cd5`.

Independent observations at 18:36:37.618665 and 18:36:37.718927 UTC found the controller and every observed PID/birth identity and group absent. Both original locks were free and the original lease was finished. Future owned RAM/new disk are zero. Closure SHA-256 is `6d05e7649a5ceb8c15bb6c5d0793db76ecc036a9052befa52d4b9c44eef4c223`.

The full successful raw packet contains 328 files and 1,419,749 bytes, retained privately with SHA-256 `86f239e801ea8b62cd58dbf939603a6c0766efbd9bd995c1821298a4799f41ca`. `QUALIFICATION.json` links the exact outer result (`ee434157…`), original inner result (`93ee0cfe…`), source bindings, published case receipts and independent closure. The published original `RESULT.json`, compiler logs and case logs are exact copies, not rewritten outcomes.

## Actual first result

Provider `job_87a387445395` ran from 18:16:25.827525 to 18:17:25.646161 UTC on 14 December 2026 (59.82 seconds). The full original staging-to-receipt interval was 66.88 seconds. All three compiles passed, with empty compiler logs. Every original selector exited with SIGTRAP (-5), made zero HTTP requests and produced no Swift acceptance receipt.

The Python driver records five HTTP-contract checks because it saw no HTTP error files. Those empty-traffic checks are not installer assertions or product acceptance. The accepted count remains zero.

The original 1 GiB aggregate RSS, 512 MiB incremental disk and 600-second whole-run limits were preserved. Measured peak RSS was 387,645,440 bytes; maximum counted new allocation was 72,519,680 bytes.

| Evidence | SHA-256 |
| --- | --- |
| Outer result | `63bf44a621b4cff2d656850d2694a50be83c9306be4f35ab8467471d0810ad96` |
| Original inner result | `bcae248eb6043cf57ba46b6b91a9fba04b48f72bbc3aae81242f6cc82a056b47` |
| Independent closure | `d9d150c4143c314c4f1039f4a48ef7f3dbb83187fa36dde8846d7cbe3a675446` |
| Complete private raw packet | `0835b26c2aa2a18672ca9faa1fa361f0466d516670e206523d7a39f8d7a5be2e` |
| Public qualification | `6a83903eb35929e5f757018c5b7c6daafc3c126315ddfedc1fbb625b9ed84618` |

Independent observations at 18:18:50.428717 and 18:18:50.528878 UTC found the controller and all observed PID/birth identities and groups absent. Both original locks were free, and the original lease was finished with zero future estimate and no child PID. Future owned RAM and new-disk allocation are zero. Retained source, binaries, cache and evidence were preserved; no freed-byte claim is made.

## Crash evidence and measured launch context

All five original macOS crash reports match the actual inner runner parent PID and case process IDs. Each has the same faulting queue, `com.apple.NSURLSession-work`, and stack:

`_xpc_api_misuse → xpc_connection_set_target_uid → SOServiceConnection → SOConfigurationClient → AppSSO → NSURLSession`.

The process-specific unified log records AppSSO target UID 503. The effective process UID was 501. A read-only comparison of the two existing execution paths found:

| Existing route | Effective UID | Console UID | launchctl manager UID | Manager |
| --- | ---: | ---: | ---: | --- |
| SentinelX | 501 | 503 | 0 | System |
| Original authenticated SSH | 501 | 503 | 501 | Background |

This locates the crash before the first HTTP request and identifies an execution-context difference. The unchanged original tests then passed through the authenticated SSH context. This supports the launch-context explanation; it does not establish a product-source defect or a general repair to Apple's AppSSO behavior. No account, permission, AppSSO, service, security setting or bootstrap domain was changed. The successful earlier LLDB diagnostic remains a separate, narrower result.

The full 275-file raw bundle, including the five original crash reports and broad process snapshot, is retained privately at:

`/mnt/development/projects/evidence/otz-noam-v5-actions5-7f1757a3/attempt01/RAW-PACKET.json.gz`

`ATTEMPT01-QUALIFICATION.json` contains the relevant stacks, case results and exact raw hashes without persistent device identifiers.

## Reviewed continuation

The successor keeps the original 19 Custodian methods byte-for-byte, the same 18 + 26 inputs, three compiles, five selectors, time limits, resource margins, lease ownership, cleanup and no-foreign-compiler gate. Only the private attempt directory and launch path change.

`launch_original_via_ssh.py` uses the existing authenticated `m1` route with strict host-key checking. Its small loader verifies the complete stage source before execution. The stage requires the observed Background manager UID 501 and then executes the original Custodian normally. It does not use a debugger or create a new login/session. Its 600-second deadline starts before transport; a transport timeout is never accepted as remote process closure.

The successor received independent source review CLEAR and was executed only after Maya's Hanlin05 physical-return receipt (`d2bd397000abc9740b72bd05e45472c1b1292d165f4444ca01697992d12d5377`) was read directly. The fresh entry gate at 18:34:45.745852 UTC found pressure level 1, no foreign compiler, 9.105 GB available RAM against a 6.577 GB complete forecast, and 22.081 GB free disk against a 17.188 GB complete forecast. The additional unchanged legacy and unknown reserve floors were retained; no old Mac1 restriction was treated as a current machine condition.

Full raw packets, original executed carriers and provider/route diagnostics remain in the private recovery directory. The public packet deliberately excludes full crash reports with persistent device identifiers and broad foreign process snapshots; their original hashes and the relevant findings are retained in the qualification.

## Product relationship

SQLite cancellation `802058017d4c47e2388fc8716cd826988579cb6f` and Search index ownership `ed296d3627b5a88fbe134c4ae3c63f296dad9f48` were already integrated and published through the existing product development path. This packet changes neither product fix nor the release candidate.

Full application, UI, real corpus, App Group migration, physical-device and TestFlight acceptance remain outside this component scope.
