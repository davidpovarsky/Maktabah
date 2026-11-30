# Explicit owner-Mac MiniApps input route

This source-only change repairs the mismatch between the existing `final-completion` runner route and its input location. The original hosted input remains byte-for-byte unchanged at SHA256 `f2cdb1b63b5a84eccfebee11e13ee544b30bfe5bdf903a8f449de461011fb328`.

## Exact scope

Base: `97ed7adc89be7ae809ed05b9f2661291ee69d616`. Worktree: `/home/ubuntu/otzaria-wave1-miniapps-owner-route-20261130`. All affected files are downstream MiniApps CI adapters or their focused controls; no application, SDK, product, test-case catalog, project, dependency or signing source changes.

| Path | Change |
| --- | --- |
| `Scripts/CI/miniapps_private_input_routes.py` | New explicit final-route admission using the unchanged final-retainer run/job checks plus the real m1 account/home. |
| `Scripts/CI/otzaria-miniapps-native-9565-9bcdecfc-final-completion.inputs.json` | Original hosted bytes with only the manifest parent changed to `/Users/m1/otzaria-miniapps-local-origin-9565`. |
| `.github/workflows/otzaria-current-miniapps-native.yml` | Select the exact config using the existing `runner_route`; no trigger, runner, build or native command changes. |
| `Scripts/CI/run-current-miniapps-native.py` | Require coherent selector and authenticated final-route context before source hydration; retain that context and require the same binding when using the completed app build. |
| `Scripts/CI/restore-miniapps-private-producer.py` | Admit the route before private asset metadata/download, then use its exact directory through the unchanged transport predicates. |
| `Scripts/CI/test_miniapps_private_input_routes.py` | Focused real-Git route, source, selector, physical-user/home and authenticated-context counterexamples with explicit metadata doubles. |
| `Scripts/CI/test-retain-current-miniapps-final-evidence.py` | Extend the existing exact workflow inverse by the one explicit producer-config expression; its original baseline comparison remains. |

## Preserved contracts

The default remains `standard`, using the original `/Users/runner/otzaria-miniapps-local-origin-9565` input and all existing home, manifest and download checks. It performs no final-route API observation.

The final route requires its actual GitHub manual dispatch, exact requested checkout, repository, workflow/ref, run/attempt, one active job, runner ID/name and all four existing final-completion labels. It reuses the exact final retainer `22429480ea6dd5e4ed094bc9572b2777819d5fce72a821e6521f3539254898c7` and private transport `5ecd77d7175ef2d0c7610ce7decd5eafe3d831e909b73651a6c46766e51b243f`. The new adapter, both configs, selector, caller and restorer are regular canonical files whose bytes must equal Git HEAD, and their hashes join the execution-input binding.

The account check uses real UID/EUID, the system account database and actual filesystem metadata: Darwin/arm64, UID/EUID501, user m1, canonical non-symlink home owned by501, writable/searchable. Environment HOME is never assigned. There is no additional hostname pin. The separately retained SSH observation proves the existing owner login only; it is not a future Actions observation.

Original producer9565, consumer9bc, manifest SHA `c1fea9422bc295b1a23edf3fb34a3e71e390cd6534d1f4a94afe18cb19c958c7`, private draft462373913, manifest asset808502755 and all five original input-role pins remain unchanged. Downloaded manifest/origin/build/native evidence is never rewritten. Original producer native status remains `INFRA_ERROR`. The original local-producer validator still resolves all retained payloads relative to the manifest's actual parent.

## Actual focused result

At 2026-11-30 03:53:57–03:53:59 UTC, Oracle Python3.12 executed **39 tests, 39 passed, zero failures/errors/skips**. This includes 13 new route controls, the original nine wrapper controls, nine private-transport controls, seven committed-selector controls and the one original workflow inverse/dispatch control. The existing tests were reused; no native cases were substituted or inferred.

- Exact result: `attempt1/RESULT.json`, SHA256 `e089c926b0ca94db748613289f816b2f700c241ceded4f7f0160d55f7694ae0e`.
- Raw log: `attempt1/CONTROLS.log`, SHA256 `619494aba394d5cfad96ee38563cf73f73c641b1509869ab8897d200e6bbb179`.
- Executed driver: `attempt1/CONTROLS_RUNNER.py`, SHA256 `bb87aa98657ffb5e998c716df9de10721b4a61cb7f7cbcacba0ec97677a86771`.

Host/GitHub metadata in the controls is explicitly synthetic. Real isolated Git and filesystem checks and unchanged original Python predicates were executed. There were no native builds, simulator operations, network requests, asset downloads, SDK actions, runner registrations or TestFlight actions.

## Remaining execution and integration

Root owns adoption/publication and W3 owns independent review. A genuine final-completion workflow must still pass its live route/identity checks, restore original private inputs, build the exact app, execute all three original MiniApps cases and retain actual output. SDK qualification remains a separate prerequisite; these controls confer no SDK, MiniApps native or release acceptance. Reverting this scoped commit restores the prior route; it does not delete any retained input or evidence.
