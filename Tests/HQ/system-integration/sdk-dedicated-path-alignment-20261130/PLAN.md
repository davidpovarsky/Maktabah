# Dedicated original SDK: aligned prerequisites and next execution boundary

**Source and plan only. No tool installation, runner registration, listener, route variable, SDK dispatch or Mac allocation was performed for this checkpoint.** Prepared 30 November 2026.

## 1. Exact source reconciliation

| Boundary | Frozen source and retained scope | Dedicated developer directory |
| --- | --- | --- |
| Published canonical SDK | 6f5bf8e2fa70d3d0508bacda43d0c86cffa1e885; original run 46522473938 was cancelled, Release skipped, no full qualification | Its existing workflow still says /Applications/Xcode_27.app/Contents/Developer. Do not activate a dedicated listener against this unaligned source. |
| Reviewed SDK mapping | Code 3e5ac2cfbe84a5bb1eee4f07eba131a8daae978d, evidence 339c05660c4721bc1349ec1389c586e9593e09e9; two conditional workflow environment expressions, explicit two-file physical read mapping, unchanged original default route | /Applications/Xcode.app/Contents/Developer only when the exact dedicated route is selected |
| Original downstream app descriptor | Codee0745937815bf323ae42497c212afac5cdf555fb, evidence 4f72f06b1123616f90f1e8592db3d7e85885e995 | Formerly required Xcode_27.app, causing the concrete producer/consumer mismatch |
| Aligned downstream app | c9362147900a037390c2526e082bf86423a650b4; one production literal and two rejection rows in the existing test case | /Applications/Xcode.app/Contents/Developer, exact equality with all 16 shared pure definitions in SDK 339c |
| Original bootstrap and payload controller | SDK 146fad9061cce1f44d57eb63403bf37ed1147b7d; preserved historical plan and separately pinned payload controller | The old plan's clone/required-path instructions are superseded by this plan; they did not automatically inherit the later mapping. |

The canonical app remains cfda7f576b19c4507597c1bd48f36747b3627e81. The alignment and SDK mapping are isolated review branches. Root must integrate the reviewed source before genuine dedicated execution; there is no producer descriptor yet.

For the default GitHub-hosted route, the original Xcode_27.app path and all runner predicates remain unchanged. For the dedicated route, the approved SDK workflow selects Xcode.app in both actual Debug and Release job environments. The SDK validator and aligned app validator require that same exact physical path, Xcode 27.0 / 27A266a, SDK 27.0, genuine self-hosted macOS ARM64 identity, original source/run/attempt and all 3 distinct role registrations. Neither code nor this plan changes global xcode-select, creates an alias, changes the donor, or fabricates GitHub variables.

**Reuse the real Xcode installation; no duplicate Xcode bundle is proposed.** The obsolete Xcode-copy controller and earlier clone assumptions are retained as historical, unexecuted work, not prerequisites.

## 2. Original input and physical-read contract

Donor source 04e0ab2c916542597a40f3a84669cee7fc44d529 / run 46259857756 attempt 1 remains immutable. Its compressed native part is1,849,226,075B, SHA25666952766b0df5d4b6e7248f9a5db58ad2ff7e8918fe2c41b9904d9b17223fda0. The authoritative transport index remains10d9520cd332b0b5bed993327e8713227bdf5f715ea77ffc25fe71965a94b76c:8857 files /5,303,758,500 logical bytes. The separate observed index hash02785 is not substituted for this authority.

Only the two original SDKSettings logical paths under Xcode_27.app are physically read from the matching paths under the real Xcode.app. Raw donor paths, row count, source/index hashes and required bytes are retained. A separate actual-read receipt binds descriptor, Darwin context, exact physical paths, held file identities, bytes and the real toolchain check. No rewritten donor index or copied plist can satisfy it.

| Exact physical file suffix under /Applications/Xcode.app/Contents/Developer | Bytes | Required SHA256 |
| --- | ---: | --- |
| Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk/SDKSettings.plist |3129|ed5084e9e0f5c001b5e0674d31c87a54f87f3530a46bcba79c7bafb36584c989|
| Platforms/iPhoneSimulator.platform/Developer/SDKs/iPhoneSimulator.sdk/SDKSettings.plist |2516|d217fa1ae2a58d197871b59b93ac5970dc6422e8782a7b486d67768285cbbffa|

The other 1497 external inputs remain at their original actual paths:1496 complete Go witness files and the official Python framework executable. Original native restore remains the only owner of the native workspace and must run during the genuine job.

## 3. First real-host preflight: read-only, after the current owner hands back the host

This is the next small independently reviewable operation. It is not authorized or executed by this file. Reconcile the current Mac owner and both maintenance locks, preserve all active source/SDK/app/cache/product/proof roots and Golden, and use the already supported SentinelX Mac account as m1. Read fresh available bytes on /System/Volumes/Data. No historical free-space sample is a reservation.

Inspect the exact existing paths with lstat/open-file/process checks, including /Users/runner, /Users/runner/work, /Users/runner/hostedtoolcache, all 3 proposed SDK role roots, the reserved app runner, the authentic runner archive and the entire Python.framework root. An unexpected installation, symlink, owner, partial bootstrap, active lease or shared Python Current link requires an explicit reconciliation; do not replace it.

Run these normal read-only toolchain commands through the owned bounded preflight:
```sh
/usr/bin/codesign --verify --deep --strict -R '=anchor apple and identifier = "com.apple.dt.Xcode"' /Applications/Xcode.app
/usr/bin/env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer /usr/bin/xcodebuild -version
/usr/bin/env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer /usr/bin/xcrun --sdk iphoneos --show-sdk-version
/usr/bin/env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer /usr/bin/xcrun --sdk iphonesimulator --show-sdk-version
/usr/bin/env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer /usr/bin/xcrun --sdk iphoneos --show-sdk-path
/usr/bin/env DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer /usr/bin/xcrun --sdk iphonesimulator --show-sdk-path
/usr/sbin/pkgutil --pkg-info org.python.Python.PythonFramework-3.12
/usr/sbin/installer -help
```

Record actual command/return status, original signature result, Xcode 27.0/27A266a and SDK 27.0 results, both pinned settings files and source physical identity. A missing Python receipt is an observation, not a successful installation. Existing exact framework bytes may be reused only after the full original destination/owner check.

The retained authenticated runner inventory at 21:02:12 used 2 genuine GETs, saw repository 1289863025, one unrelated runner 21, and no proposed role-name/label collisions. It is historical. Before registration repeat the same bounded existing Windows gh GETs, retain the complete page and actual repository permission response, and refuse any newly colliding names or runnable labels:
```sh
gh api --method GET repos/davidpovarsky/anytype-swift
gh api --method GET 'repos/davidpovarsky/anytype-swift/actions/runners?per_page=100&page=1'
```

If total_count exceeds the returned page, use the remaining bounded pages before claiming completeness. This check creates no token or runner. The GitHub connector's unsupported inventory endpoint is not evidence about account permission.

## 4. Small tool/payload phases, separately admitted

All phases retain the 2 GiB OS floor and record current space before and after; they do not borrow the later cold-compiler budget. Keep command/input/output identities and owned process settlement. Existing partials are retained on failure, never silently replaced or relabelled successful.

### P1: original runner payloads, existing executable controller

Reuse exact SDK 146fad file Tools/OriginalEditor/HostedSDK/runner-payload-preparation-20261130/prepare_payloads.py, SHA13cea65a5bdaa16b73439e2bd92cc6247ede7e89c33c75021721538682966789, with its unchanged PLAN.json SHA317a011721a8ebd645c53eae40e137587aba2056702152d1d84c69f4ce0b00f9. Materialize those exact public source bytes in the newly owned bootstrap code directory only after its absence/ownership check.

Existing input /Users/m1/actions-runner-anytype/actions-runner-osx-arm64-2.338.2.tar.gz:128,748,638B, SHA25a065af409ffa317ab4d5a3b614dd15fc9c40f2172bc1b35a1b1258e919a388. The controller rechecks the exact archive identity and complete official9390-file/6-link/2152-directory manifest86406811f27446cb4db56f56acaa5afdd86ad2f6b08e188c07416bf32c0d6706. It does not trust a new unverified download or another runner's configuration.

Proposed code staging root is /Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-dedicated-bootstrap-20261130/code. First invoke without --execute for actual read-only input admission; only after the separately approved allocation handoff add --execute:
```sh
python3 -B /Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-dedicated-bootstrap-20261130/code/prepare_payloads.py --plan /Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-dedicated-bootstrap-20261130/code/payload-PLAN.json
```

The unchanged controller creates only /Users/m1/builds/otzaria-original-sdk-runner-20261130/{debug,iphoneos,iphonesimulator}; operation evidence is outside these roots. It refuses complete or partial existing roots, copies no credentials/configuration, uses both original locks, allows600s total/120s per tar/25s settlement and verifies full extracted bytes/modes/internal links. No registration or listener starts.

### P2: official Python framework, original installer

Reuse the already retained Windows file build/runner-route-review-20261130/official-toolchain-inspection/python-3.12.10-macos11.pkg from the SDK checkout. It is 45,720,356B, SHA8373e58da4ea146b3eb1c1f9834f19a319440b6b679b06050b1f9ee3237aa8e4. Transfer it once to the owned bootstrap inputs directory only when this phase is admitted; exact source and received hashes must match. Do not fetch it again merely to avoid locating the existing bytes.

The platform package signature must actually pass before installation. The retained Sigstore digest comparison was not cryptographic signature verification. The adjacent python-install-choices.plist uses only the six actual original Distribution choice identifiers: framework selected, GUI/apps/docs/UNIX links/profile updater/pip deselected. Confirm the live installer's supported syntax and rendered effective choices before executing:
```sh
/usr/sbin/pkgutil --check-signature /Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-dedicated-bootstrap-20261130/inputs/python-3.12.10-macos11.pkg
/usr/sbin/installer -showChoicesAfterApplyingChangesXML /Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-dedicated-bootstrap-20261130/code/python-install-choices.plist -pkg /Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-dedicated-bootstrap-20261130/inputs/python-3.12.10-macos11.pkg -target /
```

After the separate installation review, the normal command is sudo -n /usr/sbin/installer with the same -pkg and -target / plus -applyChoiceChangesXML and that exact choices file. Retain the actual installer log/status/receipts and preserve its original framework postinstall. Do not manually extract a witness executable or suppress original bytecode/group-permission work. If a foreign Python.framework root or conflicting receipt exists, this plan gives no replacement permission.

Verify actual /Library/Frameworks/Python.framework/Versions/3.12/bin/python3.12:152096B, SHAd4f152f2a753c94e0e7935c8ebbe6b2609979e1df7898422b577d0076383d08b, version3.12.10, normal framework closure and receipts. No shell profile/global PATH/default Python changes. The genuine workflow still executes its original pinned setup-python action separately.

### P3: normal Go/Python action caches, during the genuine workflow

Do not prepare synthetic cache markers or partial Go witnesses. The original setup-go40f1582b2485089dde7abd97c1529aa768e1baff installs1.26.5/arm64 with cache:false; setup-python a26af69be951a213d495a4c3e4e4022e16d87065 installs3.12.10/arm64. Their actual normal cache paths and inputs must be observed in the job. The retained complete official Go archive is 64,738,542B SHAefb87ff28af9a188d0536ef5d42e63dd52ba8263cd7344a993cc48dd11dedb6a; full payload228,637,077 logical bytes. All1496 donor witnesses match that official archive, but no installed Go cache is claimed.

### Capacity table

| Phase | Measured basis and explicit planning allowance | Admission and unknowns |
| --- | --- | --- |
| Read-only preflight/code staging | At most16MiB new code/evidence planning cap; no Xcode copy | Fresh2GiB floor plus cap; actual Mac signature/settings check still NOT_RUN |
| P1 three payload roots | Original charged allowance469,721,088B each; all 3=1,409,163,264B; proof67,108,864B | Unchanged controller initial minimum3,623,755,776B including 2 GiB floor; actual extraction peak not yet measured |
| P2 framework install | Package 45,720,356B + framework 109,949,334 logicalB; original package metadata reports108567KiB installed framework; original postinstall creates bytecode | Proposed1GiB incremental envelope, including staged package/temp/framework/postinstall/receipts, plus 2 GiB floor. This is an explicit planning cap, not a measured peak or a guarantee about installer service settlement. Refresh destination/installer ownership and finalize the bounded command capture before execution. |
| P3 Go action miss | Archive 64,738,542B + possible simultaneous extraction/cache copies2x228,637,077B =522,012,696 logicalB, plus real block/directory/action overhead | Reserve1GiB for this normal action when cache is absent; measure actual allocation; no manual cache-completion marker |
| P3 Python action miss | Separate from the official framework installation; exact action-cache peak has not been measured here | Reserve1GiB initially; original pinned action remains the owner; actual source/tool/cache predicates can refuse before native restore |
| One cold SDK role | Historical Debug net growth28,786,421,760B and Release Simulator28,223,070,208B | Approximately29GiB after setup is the initial planning envelope including roughly2GiB above the larger sampled net growth. It is not an exact peak or new acceptance threshold; a successful device-role peak is unknown. Add unmaterialized action caches and concurrent growth before starting. |

The donor's5.30GB expanded native payload is already part of the observed whole-role growth, not a second addition. The latest parent-reported Mac free6.411GB at 23:08 is only a historical observation; it could allow a separately admitted small phase but cannot establish the cold-job capacity. Read current free space and existing action-cache state at the actual handoff. No new original SDK timeout, fixture requirement or acceptance predicate is introduced by this planning reserve.

## 5. Genuine registration, descriptor and single activation boundary

This remains a future mutation review. Neither the old bootstrap nor this source alignment authorizes a running listener.

Configure each fresh official role root using the normal config.sh options: --url https://github.com/davidpovarsky/anytype-swift --work /Users/runner/work --ephemeral --disableupdate --unattended, its exact unique --name and the two custom labels below. Do not use --replace, remove normal default labels or start a service. Fetch the ordinary repository registration token through the existing authenticated gh route only for the authorized registration; keep it in memory, supply it privately to config.sh, and never print/archive the token or a token-bearing command.

| Original role | Proposed registration name and role label | Common custom label |
| --- | --- | --- |
| original-editor-framework |otzaria-original-sdk-debug-20261130|otzaria-original-sdk-20261130|
| original-editor-release-iphoneos |otzaria-original-sdk-iphoneos-20261130|otzaria-original-sdk-20261130|
| original-editor-release-iphonesimulator |otzaria-original-sdk-iphonesimulator-20261130|otzaria-original-sdk-20261130|

Actual API registrations must report three distinct positive IDs, exact names and exactly self-hosted/macOS/ARM64 plus the two designated custom labels, and the normal ephemeral configuration. Check that the pinned official runner version remains permitted at registration; no silent auto-upgrade to different public bytes.

Set only the ordinary listener AGENT_TOOLSDIRECTORY=/Users/runner/hostedtoolcache and the reviewed process-local tool PATH. Refuse conflicting inherited RUNNER_TOOL_CACHE/RUNNER_TOOLSDIRECTORY. Do not assign GITHUB_WORKSPACE, RUNNER_ENVIRONMENT, RUNNER_ID, GITHUB_ACTIONS or other platform identity. Do not change HOME. The genuine job must derive /Users/runner/work/anytype-swift/anytype-swift, checkout candidate, and normal tool-cache context.

Only after actual registrations exist:
1. Canonically encode and commit real SDK Tools/OriginalEditor/HostedSDK/dedicated-runner-route.json using the real repository 1289863025 and all 3 registrations. Require the aligned exact developer_dir. Group fields remain observations of the later real job, never invented from runner registration.
2. Independently commit identical descriptor value bytes in the app at Scripts/CI/original-sdk-dedicated-runner.inputs.json. Preserve the source-pin SHA explicitly. The app preparer requires --reviewed-runner-descriptor-sha256 and verifies both committed copies and authenticated producer observations; the SDK's own assertion cannot approve itself.
3. Integrate reviewed SDK 3e5/339 and app e074/4f72/c936 through the parent-owned canonical source workflow. Keep immutable donor index and original ownership/adapter/source predicates. Run the unchanged complete final SDK source guard against the actual new descriptor-inclusive HEAD. Rebind the app through its original source/owner tools at its actual accepted source. No stale source receipt gains native credit.
4. With no other producer active and real capacity/leases settled, separately authorize the ordinary route variable change to scaleway-mac-sdk-20261130 and one normal original-branch push. Preserve push event, attempt 1, all 3 job names, Debug dependency, Release matrix, 240-minute limits and original workloads.
5. Confirm the real matching queued job before starting only its genuine role listener. Reconcile the exact original environment through the actual job and original validators. Do not run a replacement command outside CI and label it a job.

## 6. Serial native-owner handoff and admissible completion

The distinct registrations share the one immutable native workspace; only one may hold it at a time. Do not change the Release matrix to simulate serial jobs. Before the next listener, the actual completed role and original private retention must be terminal, all owned processes/simulators settled, and complete source/run/attempt/packet/asset proof authenticated. Retain failure evidence outside the future workspace. Only the designated cleanup owner may retire the exact closed role workspace after genuine custody/open-file/lease checks, then demonstrate the pristine original native path before the next actual role restores its own donor. No stale native .git/output may be reused as that role's execution.

Only all 3 original jobs successful in one genuine source/run/attempt may feed the existing private mirror and original hosted-admission preparer. The cancelled6f5 run remains inadmissible even though earlier compile/signature steps succeeded. R1 still requires original R27 134+2 plus all 4 hosted-native and4 real menu UI selectors, original source/owner/signing gates and actual TestFlight upload.

Cold archival storage is separate from the live original SDK private GitHub handoff. Apple is the sole archive/retirement writer. All six old compressed SDK ZIPs were genuinely archived/restored/retired under their own exact recipes; their expanded SDKs and sidecars are preserved. They are not a replacement for the authentic04e0 donor or a new all 3-role packet. Fresh archive quota, fallback or space availability is not assumed; reuse exact existing closed-artifact receipts before proposing any transfer. Oracle remains user-disabled.

## 7. Evidence scope and failure behavior

This checkpoint ran 22 original focused controls (13 admission +9 preparer), all passed with zero skips. They cover the changed dedicated path, reject the former path and an alias, preserve the no-route hosted predicate and failed-run refusals, and compare all 16 actual shared pure definitions. The original 109 at4f72/e074 are inherited historical evidence, not rerun. SDK mapping 53 POSIX controls and the unchanged full original guard 20 inverses / 66 pins/zero ABI or generated changes remain source-level evidence from their own frozen source.

Root and Apple performed bounded read-only source reviews. No actual Mac toolchain, runner, native restore, build, simulator, signing, upload or TestFlight acceptance is claimed.

On any setup failure retain the exact command, attempted input identities, original return/timeout, actual allocation, child settlement and partial state. Do not blindly retry installation, delete a shared tool root, rewrite donor data, weaken admission or infer success from a late result. Restore an unused route selection or retire an unused genuine registration only by a separately recorded exact-state transition. No such mutation is performed here.

Source references: the exact original and reviewed Git sources named in section1, PLAN_SOURCE_DETAILS.json, SOURCE_ALIGNMENT.json, controls-01/RESULT.json and the unchanged official tool/runner receipts retained beside this plan.
