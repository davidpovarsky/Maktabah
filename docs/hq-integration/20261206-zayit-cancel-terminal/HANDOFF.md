# Zayit cancelled refresh: retire its owned transient state

Date: 6 December 2026. Worker: OTZ-INTEGRATION-RELEASE-PRO / Core-Search.
Conversation: conv-82e3b3e5c46a40c0b1fb8f431a3bba27.
Asana: https://app.asana.com/0/1219602719070493/1220539465608963

## Outcome and exact scope

Root's review found a real gap in parent e24d00f: the cancellation fixture accepted a final .discovering state. The prior 18/18 established stale-publication fencing; it did not establish that the latest cancelled refresh ends its own transient display.

A fresh baseline against e24 using the corrected contract produced 23 PASS /4 FAIL. The candidate passed the same 27 cases, with 0 failures, skips or unexecuted cases. No engine, v40, package or application test was replayed.

This is a separate successor branch. Parent e24d00f and the first release consumer/candidate 5cbd remain unchanged. No shared merge, upload or source-admission claim is made here.

- Repository: davidpovarsky/Maktabah.
- Branch: otz/integration-zayit-cancel-82e3b3e5.
- Parent: e24d00f298d2f0e9968ee868307a6e5d0b3fc3ad.
- Mac2 checkout: /Users/m1/builds/otz-integration-zayit-cancel-82e3b3e5/source.
- Sole product: Source/ZayitSearch/ZayitSearchDistribution.swift.
- Before: 49,351 bytes; SHA256 7031aa7e756a28e545b98237447ab5d8fa9308e7574a5e2ab5ea5ba2f4a86a3b.
- After: 49,755 bytes; SHA256 4048c159d11c89ea987ba1ac1c55dba1754b029987e65758fba16250a0ac0447.

## Actual caller and corrected contract

Both Root and Core read SearchDataView in the real application source, SHA256 0f2542b10c1f4226f7d9b6a523650c7b6bd1294c39d73e56a1ed241606857e4f. It observes the shared ZayitSearchDataController, calls refresh(discover:true) from a plain .task, and labels .discovering as "בודק זמינות…". It has no automatic successor scheduled by cancellation. The install button's disabled state is independently tied to isInstallingAll.

Therefore a cancelled latest request that still owns that displayed transient must not simply leave it after termination. The old cancelled_discovery_error expectation was explicitly corrected from .discovering to the previously accepted .notInstalled. This correction is recorded in CONTRACT-CORRECTION.json and applied identically to both new runs. The frozen parent raw evidence and original expectation remain preserved in its commit.

The same current-source ownership conditions continue to apply. A retired request may not restore its old observation over another request, another source/profile, a changed successful-mutation revision or current installation progress. This successor does not add UI scheduling or broaden the semantics of source retirement.

## Minimal product delta

The existing local predicate is split into ownership and cancellation:

1. ownsCurrentRefresh checks the unchanged request generation, package revision, atomic selection observation, active profile identity and original provider URL.
2. isCurrentRefresh remains !Task.isCancelled plus that exact ownership predicate. Every original pre/post-await guard still uses it.
3. The method records whether it actually displayed discovery. A synchronous defer restores the accepted installed status only if it displayed that transient, the task is cancelled, it still owns the same context, and the currently published state is still .discovering.

This restoration cannot invent readiness: presentsDiscovery is true only when the earlier installed status was not ready. A ready installed package never entered this transient path. The defer also does not issue a new status, discovery, download, install or detached task.

All original offline error revalidation code is byte-identical. Its cancelled publication still fails the original isCurrentRefresh guard; only the bounded cleanup restores the previously accepted non-ready local state. Genuine current non-cancelled errors follow the same fallback and error mapping as before.

Whole-file inverse comparison restores the exact parent bytes. No service, installer, storage, validation, install/remove/cancel method, SDK, engine, ABI, UI, package pin or build setting changed. The original service's actual progress publications are downloading/installing/ready, as captured in the contract receipt; cleanup does not overwrite these states.

## Source provenance

Maintained upstream main was rechecked: bismillah-100/Maktabah 4203de5fd77beb119e5826e039be1a61325f7be0. It is unchanged from the prior untruncated tree proof with no Source/ZayitSearch namespace. Classification is DOWNSTREAM_OWNED. The exact prior provenance file SHA and current query result are retained.

AGENTS.md and PROJECT_AGENT_GUIDANCE.md were byte-identical to the already reviewed parent. Root explicitly assigned this narrow successor after reviewing the actual caller. No policy, owner registry, key or verifier was changed.

## Tests actually executed

The existing source-extraction runner compiles the complete original controller and original manifest/state/error declarations byte-for-byte, adding only import Combine. Native Combine, MainActor and Task behavior are used. Selected-source, profile and service APIs remain explicit boundary fixtures.

The service fixture gained a held installation solely to exercise the original controller's published progress and successful mutation revision. It does not represent a real package installation. A positive Combine event acknowledges progress before cancellation; no timing sleep is used to infer that a callback ran.

The 18 prior cases remain, with one corrected cancellation expectation, plus nine focused cases. The additional cases cover successful discovery returned after cancellation; restoring repairRequired; preserving installed readiness; a still-discovering successor; actual controller installation progress; retired source/profile; completed removal; and cancellation while the original fallback revalidation is suspended.

| Phase | Source | Job | UTC interval | Actual result |
|---|---|---|---|---|
| baseline01 | parent7031aa7e | job_1889c8f9c8a8 |00:27:21.122786–00:27:27.365463|23PASS /4FAIL /0SKIP /0NOT_RUN|
| candidate01 | candidate4048c159 | job_4c98f16e9cfe |00:28:47.188113–00:28:51.535185|27PASS /0FAIL /0SKIP /0NOT_RUN|

The four baseline failures all ended in .discovering instead of the accepted prior nontransient status:

| Case | Required terminal state |
|---|---|
| cancelled_discovery_error | notInstalled |
| terminal_cancel_result_returns_missing | notInstalled |
| terminal_cancel_returns_repair | repairRequired("fixture requires repair") |
| terminal_cancel_during_revalidation | notInstalled |

All 27 processes in both runs ended with zero held continuations. Both compilations passed with no diagnostics. Runner times were 5.346645583s and 4.032176125s; these are observations, not a performance comparison.

Compiler: Apple Swift 6.4.0.34.1 / clang 2100.3.34.1, target arm64-apple-macosx27.0.0; Swift 6, strict-concurrency complete, warnings-as-errors. DEVELOPER_DIR was scoped to Xcode.app. No global compiler setting changed.

Exact same QA inputs in both runs:

| Input | SHA256 |
|---|---|
| ZayitRefreshFixtures.swift | d331d4b624d5421e213360710543f2054ad6674132eefb3bbed52d619be718f3 |
| ZayitRefreshControls.swift | 04ac4126a4d3fe42b3a2307f305d30564db10a141d3e5ea13927452feb5588f3 |
| run_zayit_refresh_controls.py | 013c338238bd48857c1f920447d348b1857dc19dab4a99d3838646065c51b39a |

Complete controller hashes are 18b425fa5289a4d4262c12e92fc69e00baef6052f7ff6643d1fea08d139aa5d2 before and f01f91c27acf9eb8e61aa3c0542710c2163416629f3a4c15c52fb4b97cacbf35 after. The original prefix remains 75d75c0bca97611fe784d282414e0bfdd86da1f3f7b5a3aabea5bc8430b92c94.

The runner invocation is:

    /opt/homebrew/bin/python3.12 Tests/HQ/search/run_zayit_refresh_controls.py
      --repo /Users/m1/builds/otz-integration-zayit-cancel-82e3b3e5/source
      --output /Users/m1/builds/otz-integration-zayit-cancel-82e3b3e5/<phase>
      --expected-product-sha <exact before/after SHA above>

Full actual argv, extraction, original sources, binary hashes, raw observations, commands, failed expectations and terminal receipts are retained in RAW.tar.gz with member hashes. Each case denied network and writes to canonical validation, SDK and root release paths.

## Resources, review and remaining limits

Each native phase used the original mac-storage plan, exclusive workspace flock, live-process lease 512MiB, actual observed peers, shared 4GiB margin and root's known 64MiB source allowance. Baseline saw 40,037,949,440B free and candidate 40,001,601,536B; no other live lease was returned at those exact admissions. Both leases closed in finally. The workspace retains both original pin markers.

reader_system independently reviewed actual product 4048c159 and returned SOURCE_CLEAR. This review adds no test, native service or UI credit. Root's original liveness finding and authorized scope are recorded separately.

This proves the cancelled owner cleans its own transient. It does not prove automatic refresh after every source change, pending-status handoff, real UIKit view lifecycle, filesystem installation or full application acceptance. Existing source-retirement assertions remain fencing-only. The new retired-source/profile cases deliberately initiate an explicit test successor; they do not invent an automatic UI successor.

The Zayit task remains open for composed application and device acceptance. No corpus or engine tests need to be repeated for this bounded controller change. Reverting the successor commit restores the exact parent behavior; no data migration or engine rollback is involved.
