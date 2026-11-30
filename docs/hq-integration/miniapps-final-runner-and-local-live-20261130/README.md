# Dedicated MiniApps runner and later local Hanlin Live reuse

This handoff extends the reviewed `ac382acb` / `9d7756dd` routing and single-build preparation. It changes no app, Vendor, project, UI-test or MiniApps product tree. It does not register a runner, dispatch a workflow, build an app, read a credential, contact a provider or grant native acceptance.

## Exact MiniApps route

The existing `.github/workflows/otzaria-current-miniapps-native.yml` now offers `runner_route=final-completion`. Its only job, `original-three-cases`, requests exactly:

```json
["self-hosted", "macOS", "ARM64", "otzaria-release-completion-20261130"]
```

`standard` remains the default and keeps the original `xcode-27` selector and original private-retainer command. The original discovery push still selects that standard route. To use the dedicated worker, dispatch the existing workflow on the final normal branch with both explicit inputs:

```text
gh workflow run .github/workflows/otzaria-current-miniapps-native.yml
  --repo davidpovarsky/Maktabah
  --ref <the published final normal branch>
  -f expected_sha=<that branch's exact final commit>
  -f runner_route=final-completion
```

This is a prepared invocation, not an executed dispatch. Do not publish the original discovery branch as a substitute: its unchanged push trigger selects `standard`. The workflow must be genuinely registered and dispatchable in GitHub; a missing endpoint is not a run identity.

Reuse the exact `REGISTRATION_CONTRACT.json` from `docs/hq-integration/final-runner-routing-20261130`: one fresh ephemeral owner-Mac runner, the three normal default labels plus only `otzaria-release-completion-20261130`, and no `xcode-27`, old final label, Study/R1 label or other custom label. Root must inspect the actual registered label set and queued job selectors immediately before starting the listener. The private adapter's authenticated job labels are the job's requested selectors; they do not replace that registered-label and queue check. This job consumes one ephemeral registration. R27 and TestFlight require their own later registrations.

The source, expected-SHA, fresh-workspace, toolchain, SDK, original miniTest10 build, original three-case execution and source/SDK checks are unchanged. The previous `9d7756dd` full-route build flag remains. No additional build or Live provider step is added.

## Private evidence identity

`retain-current-miniapps-evidence.py` stays byte-identical at SHA256 `5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f`. The new `retain-current-miniapps-final-evidence.py` is used only for the explicit final route. It calls the original identity function, then adds:

- Actual manual dispatch and exact `expected_sha` / source / attempt / workflow / job binding.
- The complete wrapped Actions run-attempt response for this exact one-job workflow.
- Exactly the four dedicated labels, the actual current runner name and positive runner/job IDs, with the job still in progress.
- Committed-byte checks for the adapter, original transport and workflow.
- A second authenticated identity/source check after archiving and before publishing the final closure index.

It reuses the unchanged original `inventory`, `archive`, `Publisher` and `Parts`. The selected files remain the complete `build/artifacts` closure and direct `build/hq-stage2` JSON/log/text diagnostics. Existing original failures are retained unchanged. Neither SDK distributions/general caches nor `build/hanlin-live-private` nor `build/hanlin-live-evidence` are added. The same unpublished draft and exact asset/readback guards remain; upload completion grants no native, SDK, producer or full-release acceptance.

The final-route output uses the existing owned `build/private-miniapps-native-retention/<source/run/attempt prefix>` directory. An existing directory is refused. The private index has an explicit final-route schema and authenticated run/job observations, and it still identifies assets as private release assets rather than Actions artifacts.

## Supported later local Live execution

Independent source review confirms that the current original Live runner supports a later genuine local Darwin process. `execution_identity()` requires a fresh canonical `OTZARIA_LOCAL_RUN_ID` with `GITHUB_RUN_ID` absent. It does not require the original build's job/run identity. `bind_original_build()` directly accepts the same exact `HEAD == build.checkout_sha`; no continuation proof is permitted or needed in that case.

Use the **intact original prepared workspace** on the owner Mac after the matching MiniApps build/job has finished. Preserve:

- Its exact checkout and all committed final source/admission/configuration inputs; the original successful `build/hq-stage2/result.json` must still identify that same checkout.
- The generated project/workspace, actual package checkouts, Pods and prepared Hanlin sources, original source audits, and original DerivedData layout.
- The real Debug miniTest10 app, UI test runner/test bundle, test-run metadata and all code images.
- The admitted original SDK distributions, route/admission receipts, exact embedding/runtime/shared-owner proofs and the same explicit `ORIGINAL_EDITOR_HOSTED_ROUTES` selector.
- The recorded toolchain and installed simulator requirements checked by the original matrix.

The private exported App/XCTestRun product archive alone is insufficient. The local Live matrix uses the original workspace/scheme `test-without-building` route, not the separate full-Release transferred-XCTestRun route. There is no new workflow or new local restore identity in this handoff.

All final SDK/NOTICE/product source bindings, admission configurations, CI changes and authentic approvals must be committed before the real build. Do not move the checkout to a later arbitrary source commit afterward. The runner's separately documented two-file harness-only continuation is not used by this prepared route.

After confirming the actual retained checkout and build receipt agree, the supported invocation is:

```text
working directory: the same intact original checkout on the owner Mac
argv:
  python3 Scripts/CI/runtime27-hanlin-live.py --api-key-stdin --final-product-source
environment:
  EXPECTED_CHECKOUT_SHA = the actual checkout SHA, equal to the original build.checkout_sha
  OTZARIA_LOCAL_RUN_ID = a newly generated canonical UUID for this local execution
  ORIGINAL_EDITOR_HOSTED_ROUTES = Scripts/CI/original-editor-hosted-sdk-routes-20261129.json
  ORIGINAL_EDITOR_HOSTED_ADMISSION = Scripts/CI/original-editor-hosted-debug-20261129.inputs.json
  DEVELOPER_DIR / toolchain = the actual matching toolchain recorded by the original build
unset:
  GITHUB_RUN_ID
  GITHUB_RUN_ATTEMPT
  OTZARIA_HANLIN_LIVE_API_KEY
  OTZARIA_HANLIN_RETAINED_SOURCE
  OTZARIA_HANLIN_RETAINED_SOURCE_SHA256
  FAITHFUL_RUNTIME27_RELEASE_MANIFEST
  FAITHFUL_RELEASE_XCTESTRUN
stdin:
  the genuinely authorized provider key, transferred only by the existing private
  in-memory Windows-to-pinned-Mac process stream when the real run is ready
```

The already-observed Windows `HKCU\\Environment` key-name metadata is a future locator, not evidence that its value is valid. No credential value was read for this preparation. Keep it out of command arguments, logs, environment variables and files. The existing stdin reader accepts at most 4096 ASCII bytes and removes matching inherited environment values before child execution. Preserve the genuine fixture GitHub credential mechanism where the original fixture installer requires it; do not fabricate an Actions execution identity.

Fresh `build/hanlin-live-private` and `build/hanlin-live-evidence` are required. Existing attempts must be preserved, not overwritten. The original runner creates a local execution ownership record, isolates the preexisting `build/artifacts`, and restores those exact prior bytes afterward. It runs the unchanged model, selector, case and assertions; it verifies the original source, all code images and actual SDK route before and after, and requires one genuine provider conversation, no skip/failure, actual native witness and consumed/removed private input.

## Live retention contract

The dedicated MiniApps job's private retainer does not automatically retain a later local Live result. That later result has its own local UUID/host and original producer/build identities; preserve them without rewriting either as the other's run.

After the original Live process terminates, retain only the admitted `build/hanlin-live-evidence` directory through the existing owner-private transfer/storage path. Admission requires:

1. A regular, non-aliased `admission.json` with status `SCANNED_ALLOWLIST_ONLY` produced by the original runner.
2. Exactly that manifest plus its listed regular files, matching every original byte count and SHA256; no extra file, symlink or recursive directory.
3. Preserve `result.json` and its actual status even on failure. Successful acceptance additionally needs `LIVE_ORIGINAL_HOST_NATIVE_PASS`, one verified completed provider conversation, zero redactions and the original private-input/cleanup/native/source/SDK assertions.
4. Verify the exact transferred file hashes independently at the private destination and record the actual local UUID, source SHA, build-receipt digest, manifest digest and destination. Do not label this transfer as an Actions artifact or SDK/native qualification.

If the original scan fails, it removes the partially admitted OUT directory. Do not recreate admission, substitute a hand-built manifest or upload raw fallback evidence. Keep the private failed attempt with its owner for diagnosis. Raw `build/hanlin-live-private`, its provider file, raw xcresult/attachments/video and private containers remain excluded from this transport. The source review establishes this supported route; no current provider or native PASS is claimed.

## Focused verification

The exact follow-up passed **10/10** source controls on Oracle at `2026-11-30T02:45:59Z`, exit 0, no skips/errors. These exercised actual temporary Git/file operations and literal Bash dispatch, with an explicitly labeled GitHub API double. They cover original identity preservation, wrong source/event/route/job/runner/label refusal, committed source and alias checks, the wrapped one-job API response, unchanged failed-output archiving, no private-Live/cache inclusion, post-archive identity/source mutation refusal, no replacement and exact default-workflow equivalence. They do not execute the original native cases or contact GitHub/Apple/provider services.

`controls/RESULT.json` is the unchanged actual receipt, SHA256 `af57bb861d3b98ae4dae856459ca2ae475b8b27a74b1117c9ed3cdbbc38c8261`; `controls/STDERR.txt` is `e4feb0ef6a570bfb6a359d02a13eff048e6a790cff8296724211eda31acce0c0`. The independent Live source review is copied unchanged, SHA256 `c3e121ee6f6f3658ed9de6118c8f2375afe2049a37c1325d396999a3f9386b87`.

The full R27 build/native/production handoff still has its own original obligations; no MiniApps/Live result substitutes for it. Qualified SDKs, final source/admission configurations, authentic final approval, current runner registration/capacity and actual native acceptance remain required.
