# New Sentinel transport adapter for the original be910 Debug launch

This is a NEW reviewed external transport adapter. It does not claim that the Windows launcher invocation is unchanged. The five original source files stay byte-identical. Only the original finite ssh function body is replaced in memory; all other original statements, preflights, authenticated reads, source/role predicates, plan creation, launch interpretation and final result handling are preserved.

Current scope: source preparation and focused portable transport controls only. No publication, route write, registration, actual-run staging, listener, SDK qualification, compiler, native build, permission/configuration/trust change or HOME change is performed by preparation or validation.

## Immutable original sources

| Source below sdk-scaleway-fallback-20261201 | SHA-256 |
| --- | --- |
| publication-source-v1/publish_dedicated.py | bf241c59925f22a5500c56d04264b11dcbb7470f61aa0e0d32bd0ff4c14b70c7 |
| listener-launch-v1/PLAN.md | c2164f2c361b3416b90b9581babd6aaf4ae4286bd053d0827a299abf0bfe8eba |
| listener-launch-v1/launch_debug_windows.py | e1fbcc1d2d573136ad52393ef6e25a87cf7bfcf3011d7758ea7f138a1fdd20d1 |
| listener-launch-v1/listener_bootstrap.py | d4d314ee8f50b220954b73a2781ec468f01ea02f3ca85ebfe94686eff53f8781 |
| listener-owner-v2/listener_owner.py | 31d2a01c91d55974e27c354a11d8509a1985036743552e004df810ceeb7ff05b |

Original source remains be91054a401c4d70d1d31a81730c8dfbd281ab0d, descriptor 7ecbbd04caa53266d2b7416278a6158b7600b3f267daba0a615dd1c1022bba08 and original source guard a3ebbd35674daebf7b870c325b66fe4cd0dff2da2d39aba7fecac2371f61fdb6. Those original guards and native qualification tests are reused unchanged; this adapter does not rerun or replace them.

The original publisher retains exclusive authority for the one route transition and one push. It is neither imported nor executed by this adapter.

## Verified physical constraints

A read-only direct Mac observation confirmed UID 501, HOME /Users/m1 and arm64. The exact owner and STAGE.json remain at the original reviewed paths with hashes 31d2a01c… and 4024bd7fb409258eb786de33d3d5accf6c519a573d7d53605086bf29f64c21ef.

The required invoked Python is:

/opt/homebrew/Cellar/python@3.12/3.12.16/Frameworks/Python.framework/Versions/3.12/bin/python3.12

It has SHA-256 ab825fde913c394f6fb8dc57da39108ad98e1827a5404119993de3d3bc6d8fb7. Sentinel's generic python3 currently resolves to Xcode's Python. Therefore bootstrap/observe must use the exact command emitted by this adapter through sentinel_exec, not interpreter="python3".

The original bootstrap still compares the physical kernel Python executable with the retained stage, verifies original P1 helpers, requires the actual user/environment, takes original locks, requires 32 GiB incremental space plus the 2 GiB OS floor and absence of the original native workspace. The owner retains its actual PID/start-microseconds/executable/UID/PGID/SID checks, ordinary foreground run.sh, 900s acquisition, 18,900s owner and 14,400s original job envelopes. Nothing grants SDK acceptance or allocation handback.

This physical source observation is not a claim that the Mac is idle or allocated. Root must coordinate the actual native queue and resource handback immediately before launch.

## New source files and source-only invocation

Windows root:

C:\Users\DAVID\Code\Maktabah-system-integration-evidence-20261130\sdk-scaleway-fallback-20261201\sdk-sentinel-transport-v1

Source files: sentinel_transport.py, verify_transport_source.py, PLAN.md and SOURCE-MANIFEST.json.

Run source validation only with:

    python sentinel_transport.py --validate-source
    python verify_transport_source.py

The first reads and verifies all five originals, parses Python and proves every non-transport top-level statement is identical. It compiles ASTs without executing original source. The second contains explicitly synthetic in-memory contract controls and temporary local file-publication controls. It does not create an actual plan/run/registration/native receipt or access the Mac/network.

## Exact future root-owned execution

Do not substitute placeholders for actual future hashes or IDs. No publication receipt currently existed when the source was prepared.

1. Root completes the unchanged guarded original publication only when coordinated resources allow it. Retain the genuine publication-actual-01/RESULT.json SHA. The source still requires ONE_ORIGINAL_DEDICATED_PUSH_RUN_OBSERVED, exact be910/guard, one push, one route write, no dispatch and a positive actual run ID.

2. Root invokes the NEW adapter once on Windows:

       python sentinel_transport.py --execute --publication-sha256 ACTUAL_PUBLICATION_SHA256

   The reviewed original launcher performs its four fresh authenticated GETs. It requires the same run/attempt/push/workflow/branch, one genuinely queued Debug job and the exact original offline nonbusy registrations 22/23/24 with exact labels. The current original launch output directory remains listener-debug-launch-actual-01. An existing output/transport attempt is never removed or overwritten.

   Use a finite owned tool invocation, retain its actual Sentinel Windows job identity and failure output. The host advertises a 600s tool ceiling. The inner original API calls remain 4 x 60s, transport waits remain 210s and 60s and the adapter also retains the original 700s orchestration ceiling. If the outer tool times out or loses custody, that is UNKNOWN, never permission to replay. The detached Mac owner is not bounded by that Windows transport invocation.

3. The launch hook writes one atomic REQUEST.json under:

       sdk-sentinel-transport-v1\actual-transport\ACTUAL_RUN_ID\debug\launch\REQUEST.json

   It also prints that path and exact SHA. Read it with the adapter's request_record function before taking an action. That function checks its fixed owned path, source/host/link, exact command reconstruction, original source-file hashes and fixed staging destinations. Root is the only coordinator of the following authenticated calls.

4. Create only the fresh, owned data staging directory:

       /Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-sentinel-transport-v1/ACTUAL_RUN_ID/debug/

   Keep it separate from the original owner's run/debug evidence directory; the original bootstrap must create that original directory itself. Use ordinary private creation, never chmod/chown existing resources or rewrite user/permission/trust configuration.

   Stage exactly these five existing public original files, using each source/target/size/SHA from REQUEST.json:

       PLAN.json
       QUEUED_RUN.json
       QUEUED_JOBS.json
       DESCRIPTOR.json
       RUNNERS.json

   The original total stdin packet bound remains 262,144 bytes. Duplicate JSON keys, extra/missing/traversal names, changed hashes and oversized packets are rejected.

   Reuse the already authorized fixed-target inbound upload path: sentinel_file_upload_link on Mac host host_4b47bdb65d00e49d and link link_6b05f2866b80819186b74f8c85154eac with overwrite=false for each exact absolute target, followed by the existing Windows HTTPS PUT bridge. Keep the one-use upload URLs out of public source/evidence; use normal TLS verification and no redirects/trust bypass. Retain actual upload job IDs and compare each completed host/target/size/SHA to REQUEST.json before launch.

   Advertised sentinel_upload_init/chunk/complete with land_in_place=true is another fixed-target transport if needed: verify the returned target equals the requested path (fallback landing is not equivalent), send the exact bounded bytes, and require complete SHA verification. Do not assume single-link transfer_file can span these separately linked Windows/Mac accounts. No alternative GitHub run, source, registration, descriptor, SDK archive or trust path is created.

5. Submit exactly REQUEST.json["command"] through authenticated sentinel_exec on the fixed Mac host/link, background=true, timeout=210. It uses the exact Homebrew Python. A data-only stdin shim verifies the five staged hashes and assembles their exact original packet; it executes unchanged pinned bootstrap bytes. It does not patch the bootstrap, owner, HOME, permissions, environment, locks, source/identity predicates or trust.

   Immediately retain the actual initial MCP structured response on Windows with:

       adapter.record_launch(request_path, actual_launch_tool_structured_response)

   The response must identify an actual running exec job for the fixed Mac. No job ID is generated by the adapter. Read that real job through notifications_get when its result is needed. Only after its actual terminal result is available, call:

       adapter.record_terminal(request_path, actual_notifications_get_structured_response)

   record_terminal retains the exact launch and job responses. It requires matching job/host/tool, terminal succeeded/failed status, a consistent integer exit code, actual ordered timezone-aware start/end timestamps and complete bounded output. Only then does the waiting original launcher receive that actual exit code/output.

   A tool error, missing job identity, nonterminal/timeout/cancelled result, truncation, mismatched job or exhausted transport deadline is UNKNOWN. Record its actual error with record_unknown. No launch replay and no observation is allowed after that uncertain bootstrap. An already expired/unknown outcome cannot be revived by a later response. Preserve pending files and all partial intent.

6. After confirmed finite bootstrap completion, the original Windows code interprets its actual LAUNCH result and requests one separate post-launch-observation/REQUEST.json. No upload is part of that operation. Validate it, then run its exact unchanged owner --observe command through sentinel_exec, background=true, timeout=60. Retain its actual job/terminal responses using the same helpers.

   The original reader still requires the same real supervisor kernel identity or an authentic source/run/role/plan terminal. Observation syntax or a successful transport alone grants nothing. No second bootstrap is possible.

7. Retain the original launcher RESULT.json, new transport request/actual-job/consumed records, raw uploads and original Mac owner evidence. Root then uses the original all-three-role continuation and qualification/settlement workflow. The adapter handles the original Debug bootstrap only; it does not fabricate later role bindings, start later roles or touch OTZ-PRO-03's reserved Debug-only consumer source.

## Failure and race custody

Request and response publication is atomic and never overwrites an existing attempt. Failed publication retains pending bytes. The request callback is one-use per operation. Its second read is permitted only after the first real Sentinel job is demonstrably terminal; even a tool timeout with plausible stdout is insufficient.

The original shell process is replaced only at the finite transport seam. All native process ownership, pending-signal behavior, original locks, observed kernel identity, source/plan hash bindings and authentic terminal requirements remain in the unchanged original bootstrap/owner. The adapter's receipts explicitly identify NEW_REVIEWED_SENTINEL_ADAPTER rather than describing an SSH invocation.

Source validation proves the adapter contract only. No native, SDK, CI or release acceptance is implied.
