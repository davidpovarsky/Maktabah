# Explicit hosted device SDK binding

## Source and authorized scope

Base: `783c25436cfcd40c2b4958f901c9cf5fc8e297cd`, branch `codex/otzaria-hosted-sdk-consumer-20261129`.
The root assigned this downstream CI adapter and its focused controls as part of the authorized original-app release task. No application product tree or original native gate changes.

| File | Ownership | Change and purpose |
|---|---|---|
| `Scripts/CI/original_editor_device_signature.py` | DOWNSTREAM_OWNED; introduced by `fa850f8de`, original current SHA-256 `20b271e820ee0d0c7652b776756cc814201929636d3bcbd644703b7f5ed9b831` | Add a separate hosted receipt binder and one explicit call from the existing context. |
| `Scripts/CI/test_original_editor_hosted_device_signature.py` | DOWNSTREAM_OWNED, new controls | Exercise actual original hosted validators and real Git object boundaries using explicitly synthetic producer metadata. |
| This evidence folder | DOWNSTREAM_OWNED | Preserve original refusal, current control outcomes, unchanged-code inverse and initial setup failure. |

## Problem and behavior

The original device context called its local producer binder unconditionally. A hosted Release/iphoneos SDK admission has genuine integer GitHub run and attempt identities, private release asset provenance and a hosted execution receipt; it does not have a local UUID or local execution digest. The original function refused that route at `local_execution_sha256`.

The new function selects hosted verification whenever either the committed configuration or admitted receipt carries an explicit hosted marker. Partial or mixed identities therefore cannot fall back to the local binder. The local function itself remains unchanged.

For the hosted route the function invokes the existing `original_editor_hosted_admission.py` configuration and provenance validators. It requires the Release device variant; exact committed source, control, native input, run, attempt, architecture, signing team, archive, distribution inventory and toolchain fields; and the complete recomputed original hosted proof. Local or Actions-artifact identities are refused. Integer identity fields cannot be replaced with strings or booleans. Comparing the serialized proof also preserves the exact false native/UI qualification flags.

The proof recheck reads the original committed producer observation, all already-transported hashed sidecars, same-source Debug prerequisite, current public/native/source contracts and separate source/mirror metadata. It performs no network operation. Existing private live-mirror admission remains an earlier required stage; this adapter does not substitute a fresh network observation or grant that admission itself.

A separate wrapper outside this helper would still leave the existing device context unconditionally local. Reusing the existing hosted validator behind one explicit downstream context call is the smallest integration point.

## Evidence

`RESULT.json` and `CONTROL_LOG.txt` record 13/13 passing controls, zero failures/errors/skips, on Oracle at 2026-11-30 00:51 UTC. The positive input is deliberately synthetic metadata and synthetic ZIP content, with real temporary Git repositories. These are not signed binaries or evidence of a qualified SDK, app, device or TestFlight delivery.

The same synthetic hosted receipt was first passed to the genuine original helper and was refused at the original missing-local-execution check. Removing the new function and restoring the one original call reconstructs the entire original helper byte for byte (SHA-256 `20b271e8...`). All original local binding, Mach-O identity, signature, resources, distribution, team/certificate, app embedding and archive logic is unchanged.

The first wrapper invocation stopped before controls because its `runpy` harness omitted `Scripts/CI` from the Python module search path. `FIRST_ATTEMPT.json` retains that zero-control failure. The second wrapper adds the actual CI directory to its own search path, as direct script execution already does. No candidate source was changed for this correction.

Controls cover genuine route dispatch, original local behavior/refusal, partial and mixed identity, strict run types, source/qualification/team ownership, rejection of simulator input, retained job/mirror proof substitution, false-acceptance preservation, changed sidecars, uncommitted observations/configuration, and the original distribution inventory guard. Existing native/signature suites were not rerun because their code is unchanged.

## Acceptance still required

No native command, Apple compiler, signature, rebuild, network call, mirror upload, final admission generation or release action ran in this lane. The separate SDK producer currently has no completed qualified three-variant handoff. Its Logging ownership blocker is preserved unchanged. A genuine qualified input, actual private mirror, final app source binding and the original app/native/signing gates remain required.

## Recovery

Revert this scoped commit to restore the original local-only context. Historical local admissions, contracts and receipts are unchanged. No user data, signing material or private transport state was modified.
