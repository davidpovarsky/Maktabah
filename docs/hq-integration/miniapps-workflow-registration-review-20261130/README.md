# MiniApps workflow registration prerequisite

## Result

The workflow registry and the default-branch contents endpoint both return **404** for `.github/workflows/otzaria-current-miniapps-native.yml`. The repository's default branch is **dev**, observed at `9859c754545aed8c34b311b63490778a51db5d7e`.

GitHub's [manual workflow documentation](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow) requires default-branch presence for manual triggering and documents `--ref` for another branch. The [event reference](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#workflow_dispatch) binds the run to the selected ref; the [REST endpoint](https://docs.github.com/en/rest/actions/workflows#create-a-workflow-dispatch-event) accepts a workflow filename, branch/tag ref and declared inputs.

## Smallest concrete registration option

Root can prepare an isolated infrastructure branch from the fresh **dev** commit and add exactly one file: a **5,136-byte manual-only registration copy**, SHA-256 `f09701906f729fa6a325ba87e09ac17c07835dbaacdb18d1773b02c45b9e8931`. It removes only the three-line discovery push block from the reviewed 5,213-byte `e551d23a…` workflow at release source `b5aa7a9fc8ac22979f3b57491b99db0a36b437cf`. Restoring that exact 77-byte block reproduces the original file. The workflow_dispatch inputs, full job body, permissions and every identity/retention guard are unchanged.

Suggested branch: `codex/register-current-miniapps-workflow-20261130`. The PR base is `dev`. Do not open this PR from the full completion branch, which would introduce unrelated product/history changes. No placeholder job or new dispatcher is needed.

The current automatic discovery trigger matches only `codex/otzaria-current-miniapps-native-20261129`. That push has no manual inputs and selects **standard / xcode-27**. It cannot stand in for the final manual route. The default-branch registration copy is manual-only, so its registration merge does not itself start MiniApps. The eventual execution ref retains original e551. GitHub's [official CLI manual](https://cli.github.com/manual/gh_workflow_run) explicitly defines --ref as selection of the workflow-file version in the chosen branch or tag; registration presence and execution-file version are distinct.

## Real side effects and rules

All sixteen default-branch workflow trigger blocks were inspected at the exact observed source. The one-file PR is eligible for the existing **Jules PR Review** on Ubuntu and its **Live Activity Bridge** lifecycle notifications. None of the existing Apple/build/search-native triggers matches that one-file PR or the dev merge. These are source-derived event consequences, not observations of new executions.

Authenticated reads at **03:07:57 UTC** found:

- Classic dev protection: **Branch not protected**, HTTP 404.
- Effective rules for dev: **[]**.
- Repository/inherited rulesets: **[]**.

No server-enforced required status check or review was observed. Root should refresh these facts before merge if the branch state changes.

Root AGENTS and PROJECT_AGENT_GUIDANCE are retained exactly in DEFAULT_BRANCH_INSTRUCTIONS.json. Root narrowed the proposal to a manual-only default-branch copy, adding no automatic trigger. The current user's complete-pipeline authorization and root's precise assignment cover this necessary one-file infrastructure preparation. They require minimal additive changes, protection of secrets and one long-lived run watcher. No nested .github/AGENTS.md or .github/workflows/AGENTS.md exists at that commit. No instruction changes are proposed.

## Checks before the actual final run

After the one-file PR is reviewed and merged, read back the exact **f097 manual-only** file from dev and require a registered **active** workflow ID at the exact path.

Then use the genuinely finalized, published release branch containing the original **e551 execution workflow**; its own HEAD must equal the requested full source SHA and contain the qualified SDK/admission inputs. A one-file registration PR does not install those dependencies on dev.

The eventual dispatch must explicitly set:

- `ref`: the frozen named release branch.
- `expected_sha`: that branch's genuine full HEAD.
- `runner_route`: `final-completion`.

Verify the isolated runner registration and queue separately. Bind the resulting actual run to the manual event, workflow path, exact source and attempt, and the sole `original-three-cases` job with labels `self-hosted`, `macOS`, `ARM64`, `otzaria-release-completion-20261130`. The unchanged workflow and private retainer already enforce exact checkout, event/input, job and runner identities.

This assessment created no branch or PR, changed no workflow/default branch, registered no runner, and dispatched no run. Registration is a prerequisite, not native acceptance.
