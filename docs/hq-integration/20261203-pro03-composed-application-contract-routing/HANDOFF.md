# Explicit original application contract routing

This source proposal is based on Maktabah commit
`c6ae5c84ad3fc962ef404e2174d5c2977547d61f`. It changes the composed Vendor
guard's dispatch to the existing original application verifier. It does not
bind or qualify the pending package graph, select a new SDK revision, or
materialize an SDK.

## Composed input field

The existing composed review's `application` object may declare
`application_contract`. Its accepted values are:

| Value | Original reader | Original installed check |
| --- | --- | --- |
| Omitted or `source-v1` | `selected_application_contract(root, "source-v1")` | `prepare_application(root, revision, check=True, application_contract="source-v1")` |
| `package-graph-v1` | `selected_application_contract(root, "package-graph-v1")` | `prepare_application(root, revision, check=True, application_contract="package-graph-v1")` |

An unknown value is rejected when the composed review is loaded and again
before the observation function loads its verifier. The review's contract path
must equal the original helper's canonical path for that selection. The
returned observation must have the selected contract's schema.

`application.mode` remains `application-v1`. The optional contract selector is
not a replacement build mode and is not inferred from the revision, filename,
or presence of generated files. The current production review omits the new
field and retains its original `source-v1` route. No production JSON, review
hash constant, migration identity, Vendor tree, profile or native catalog is
changed by this proposal.

## Preserved authority

The original c6 helper already owns both contract readers and the complete
installed-source check. The composed guard forwards one explicit selector to
both APIs. Initial admission and the later fresh reinspection use the same
observation function. All existing helper/contract byte checks, revision/tree,
selected products, generated/source-support bindings, profile equality, marker
bytes and complete observed-marker equality remain required. Native acceptance
and original App admission remain false. The original install/check code is
unchanged.

The committed package-graph contract remains
`PENDING_ORIGINAL_GRAPH_QUALIFICATION`; its original reader refuses that state.
This change neither manufactures a bound contract nor bypasses that refusal.
Future adoption still requires Root's separately reviewed canonical source,
complete graph/profile/native/support evidence, composed review rebinding and
any necessary HQ/build-input selector integration. Existing hard-coded
migration/ancestry checks remain in force.

## Focused verification scope

`Scripts/CI/test-reviewed-composed-application-routing.py` adds six routing
controls. The pending-contract case uses the unchanged original reader against
a real isolated Git commit and asserts refusal before an SDK directory exists.
Positive routing cases explicitly double contract/profile/installed-inspection
results while retaining the original selector; they verify the forwarding
boundary, not a physical SDK or graph qualification. Other cases cover unknown
selection, cross-selection contract paths, selected schema and marker drift.

The allocated GCP phase `job_397e5dc44d4e` ran once as UID999 on
2026-12-03, from 07:13:01.279366Z to 07:13:02.369009Z. It retained these actual
numeric outcomes:

| Input | Methods | Actual result | Child terminal |
| --- | ---: | --- | --- |
| Unchanged c6 guard | 1 | One error reproducing the legacy-reader fallback | PID3176837, raw wait status256, exit1 |
| Candidate guard | 6 | Six PASS, zero errors/failures/skips | PID3176844, raw wait status0, exit0 |

The baseline traceback reaches `original["read_contract"](root)` and reports
`FileNotFoundError` for `hanlin-application-source.inputs.json`. The fixture
intentionally contains only an unbound graph contract: this identifies the
wrong original reader, rather than treating an arbitrary failure as a
regression. The candidate reaches the actual original graph-reader refusal
and also passes the marker-drift and selected-schema negatives.

The positive contract/profile/inspection doubles remain routing-only evidence.
Both actual child groups were empty after reaping; no cancellation signal was
sent. All frozen inputs remained byte-identical. The controller completed in
0.839401 seconds, with a sampled peak owned allocation of 458,752 bytes under
the 8MiB bound and minimum sampled free capacity of 9,790,414,848 bytes above
the 4GiB floor. No inherited Git directory/object override was present.

Canonical raw evidence:
`/mnt/development/projects/evidence/otz-pro03-composed-application-graph-routing-controls-20261203/controls01/`.

- `RESULT.json`: 11,237 bytes, SHA256
  `eb89861fcf4b36de11ac73bcf63f5b3e903287f7472c3c4cbd67f49c50f52839`.
- `CUSTODY.json`: 4,121 bytes, SHA256
  `e17c6b019e2a93d0a75e4f5700a9596f5a9a7a9d14ec96bd4fcff979d45828e4`.
- Baseline raw stderr: SHA256
  `78ea830f2013456fe26e259832d0d51debf5f0177ca819ab028cb3c6c8182a37`.
- Candidate raw stderr: SHA256
  `b9ec8d97641a9858cec206a4a9a535757342a3bd551e0132c83996d2888f59d8`.

The original finite process reaper was reused unchanged. No old suite, SDK
installer, generator, Swift/compiler or native gate ran. The original
candidate01 proposal and verification plan remain preserved; only this owned
handoff text changes after the observed controls.
