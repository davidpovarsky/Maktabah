# TestFlight identity and internal-group verifier — 2026-12-01

## Result

The existing `Scripts/CI/wait-for-testflight-build.py` now verifies the exact returned app, bundle, build number, marketing version and iOS platform, and requires `expired=false` before success. It searches bounded pagination and rejects malformed, duplicate or ambiguous identity responses.

The optional `--internal-group-id` extends the check to one caller-selected internal group. It verifies that the group belongs to the app, that its internal flag is true, that the group explicitly contains the build or has access to all builds, and that the build is actually `IN_BETA_TESTING`. No group is chosen implicitly.

The same candidate passed a real authenticated GET-only check against existing build **1.0.0 (11201)** at **2026-12-01T18:32:02Z**, with the exact internal group **04958ecd-edac-4820-b277-8cc626e1ff64**. This confirms the observed existing build's processing and group availability. It does not establish a new upload, signed candidate archive, install or physical-device acceptance.

## Source and ownership

- Repository: `davidpovarsky/Maktabah`.
- Base: `cfda7f576b19c4507597c1bd48f36747b3627e81`.
- Isolated branch: `otz/pro03-release-20261201`.
- Google worktree: `/mnt/development/projects/worktrees/Maktabah-otz-pro03-release-20261201`.
- Writer: OTZ-PRO-03-Release. Root owns shared merges, build-number reservation and release coordination.
- Product scope: the original TestFlight waiter, additive response-fixture tests and these receipts. SDKs, native acceptance selectors, signing assets and release workflows are unchanged.

## Verification performed

1. The first 23 response-fixture methods ran against the untouched original waiter. They failed with 20 failed assertions and 17 errors across subtests; the exact output is retained in `baseline-red.txt.gz` (byte-exact gzip, with custody hash). This reproduced acceptance of wrong identity, expired or unknown expiration, ignored pagination, missing receipt handling and absent explicit group support.
2. The corrected waiter passed those controls plus two HTTP/network controls, 25 methods total.
3. A real Apple query exposed an additional API shape: the build beta-detail endpoint returned `relationships.build.data=null` even with `include=build`. The candidate failed closed. The failure receipt and original Apple response are retained here, and the exact first candidate source remains on the Mac with SHA-256 `c1a366554896fac2e09c0263b79ee99d2b0b158740758a74dcdf17d318922128`.
4. The final source binds the returned beta-detail ID to the exact build's forward `buildBetaDetail` relationship. Any present reverse relationship must also match. It does not infer a beta-detail ID from a build ID or number. Two added controls accept the observed null reverse link with correct forward identity and reject missing or wrong forward identity.
5. All **27 response-fixture methods passed**, including the previous 25. `fixtures-green.txt` is the actual final Google execution output.
6. The final source then passed the authenticated Apple check with exit 0. `live-verifier-11201-candidate.json` records the exact helper SHA-256 and result. Source SHA-256: `0faacba26c5353df8238153e713aa8937b96535b638bdbb0daf890bcfa1f4e84`.

The fixtures use an explicit API double; they do not sign, upload, run the app or contact Apple. The separate live check uses the original Mac signing configuration and existing Python environment, without copying credentials. The first failed live observation is preserved rather than counted as a pass.

## Receipt contract

Without `--internal-group-id`, successful receipts state `verificationScope=PROCESSING_ONLY`; they make no group-availability claim. With the flag, successful receipts state `verificationScope=INTERNAL_GROUP` and identify the exact group, access mechanism and internal build state. Every receipt explicitly sets `physicalDeviceAcceptance=false`.

A stale prior success is replaced before setup or network access. Terminal receipts are written atomically. Failures and timeouts cannot leave `processingState=VALID`; if applicable, `lastObservedProcessingState` retains the previous Apple state.

| Outcome | Exit |
|---|---:|
| Exact, unexpired build processed; requested group check also passed when supplied | 0 |
| Apple FAILED/INVALID, identity or shape refusal, expired/unknown expiration, permanent HTTP failure, or authentication setup failure | 1 |
| Build absent, processing incomplete, requested group not yet available, or transient network failures at the timeout | 2 |

Only `IN_BETA_TESTING` plus actual group access satisfies the optional availability check. `READY_FOR_BETA_TESTING` is retained as a pending state. Pagination is capped at 100 pages, restricted to the ASC API origin, and cycle-checked. Authenticated HTTP redirects are refused.

## Invocation

Run from the selected repository checkout with the existing ASC environment. Select the desired version and build explicitly. Example for the observed existing build:

```bash
source ~/.config/apple-signing/env.sh
/Users/m1/caches/miniapps-signing-tools-20261125/bin/python3 \
  Scripts/CI/wait-for-testflight-build.py \
  --key-path "$ASC_KEY_PATH" --key-id "$ASC_KEY_ID" --issuer-id "$ASC_ISSUER_ID" \
  --bundle-id com.davidpovarsky.chavrusatext \
  --version 1.0.0 --build-number 11201 \
  --internal-group-id 04958ecd-edac-4820-b277-8cc626e1ff64 \
  --output /path/to/owned-evidence/testflight-processing.json
```

No Apple mutation is performed by this helper. Omit the group argument only when processing-only verification is the intended scope.

Focused controls:

```bash
python3 Scripts/CI/test-wait-for-testflight-build.py
python3 Scripts/CI/wait-for-testflight-build.py --help
```

## Independent current release observation

A separate read using the repository's original `AppStoreConnectClient` at `7576f667a27a16525bd2bc793df121beeed76d0b` queried the latest 25 of 51 builds by descending upload date at 18:25:33Z. The newest remained 11201, with `VALID`, `expired=false`, internal `IN_BETA_TESTING` and external `READY_FOR_BETA_SUBMISSION`. The full response and older-page link remain at:

`/Users/m1/builds/otzaria-pro03-release-readonly-20261201/asc-current-20261201.json`.

The existing keychain was opened through its established helper under normal user `m1`. `security find-identity` against that keychain returned exactly one valid Apple Distribution identity for team `NA6HPWARQ2`, fingerprint `644940FCF25D1730DBD1BF7596AEBA7229E2B8FD`. This identity check is separate from validation of any future signed app or profile.

No build number was reserved, no archive was built and no upload was made. Current original SDK/native acceptance and shared release ownership remain the integration manager's separate work.

## API references

- [Apple: List builds](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-builds)
- [Apple: Read beta group information](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-betagroups-_id_)
- [Apple: Get all build IDs in a beta group](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-betagroups-_id_-relationships-builds)
- [Apple: Read build beta detail information for a build](https://developer.apple.com/documentation/appstoreconnectapi/get-v1-builds-_id_-buildbetadetail)
- [Apple: InternalBetaState](https://developer.apple.com/documentation/appstoreconnectapi/internalbetastate)
