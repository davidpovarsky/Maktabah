# Dedicated Study release runner route

This CI-only change adds `runner_route=study-release` to the maintained source at
`cada176113d9f832b23ba3913e1fb61fe50d320a`. It preserves the existing `standard`
and `final-completion` routes, every original Release114 predicate, Study22 and
the original embedded observer, the SDK admission gate, signing, and ownership.
It adds no app, engine, UI-test, native-test, vendor, or Xcode project change.

## Exact route

| Item | Required value |
| --- | --- |
| Dispatch input | `runner_route=study-release` |
| Validation mode | `runtime27_mode=release` |
| Validation source input | `hq_stage2_expected_sha=<exact integrated 40-character commit>` |
| Worker name | `otzaria-study-release-20261130-m1` |
| Sole custom worker label | `otzaria-study-release-20261130` |
| Automatic worker labels | `self-hosted`, `macOS`, `ARM64` |
| Validation jobs | `runtime27`, `study-layout-native`, `runtime27-release-native`, `runtime27-release-production` |
| TestFlight job | `build-sign-and-upload` |

The dedicated route does not advertise `xcode-27` or
`otzaria-final-20261124`. Unrelated diagnostic, MiniApps, and existing release
routes are unchanged. The validation concurrency key gains a separate suffix
only for this route in release mode; the existing cancellation policy remains.

## Authenticated identity

The original R27 and TestFlight retainers still verify their original exact
workflow, source commit, job, run, attempt, mode/profile, and current execution
inputs. On the new route they additionally require the exact four requested
labels, the dedicated actual worker name, a positive actual runner/group ID,
and a nonempty self-hosted group name. No group identity is invented before
registration.

The Study producer reads the original `GITHUB_EVENT_PATH` dispatch inputs and
authenticated GitHub run/job metadata. It records the unique successful
original Release build job and its own active Study job. Both must have the
same observed group identity and exact dedicated name/labels. Separate owned
ephemeral registrations may have different positive runner IDs; a single
task-scoped listener works without re-registration.

GitHub REST run metadata does not expose dispatch inputs. The consumer therefore
derives the expected dedicated route from the authenticated same-attempt
original build/Study requested labels and the immutable workflow's release-mode
routing. It does not infer inputs from a receipt. It requires both jobs to have
completed successfully and compares their independently observed identity to
the retained producer observation. All existing artifact, source, handoff,
native-result, and pre-signing checks still apply.

## Execution boundary and controls

The observed 2026-11-30 02:53 UTC queue contained eight unassigned Search Gates
jobs requesting the old generic five-label set. The exact read-only snapshot
is retained beside this document. It is historical, not a registration-time
clearance. The sole release owner must check current jobs and actual server
runner identity before registering/listening, then use the integrated commit
and original authorized workflow inputs. This change performs no registration,
dispatch, native execution, signing, or upload.

Focused portable controls exercise original standard/final identities, all
three new R27 identities, both TestFlight profiles, positive Study producer and
consumer binding, mixed/foreign/duplicate identity refusals, the real event-file
reader with explicit API doubles, and exact YAML scope. Their rows, IDs, and
groups are labelled synthetic control data. Their raw logs and source hashes
are retained in `controls/`; none establish actual Apple acceptance.

The focused Windows run passed 16 methods with zero failures, errors, or skips.
The first run's six positive retention cases encountered synthetic fixture
CRLF/Git-byte mismatch. Both runs are retained unchanged. The successful second
run uses child-only `core.autocrlf=false` and the existing workflow setting
`GIT_ATTR_NOSYSTEM=1` for disposable fixture repositories. Production and control
source bytes, original assertions, and evidence digests were not changed.

`source-inverse-audit.json` records exact inverse comparison against the base,
including unchanged original code outside the additive route seams. Source
comparisons use canonical Git LF bytes only; raw control outputs and original
provider/native evidence are never normalized.
