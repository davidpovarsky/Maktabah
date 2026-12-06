# Original editor post-build provenance — closed 45c2 consumer

## Outcome

The three original Maktabah consumer files now admit only the explicitly reviewed post-build provenance tuple while retaining the original f34 application source, native02 compiler owner, C9 controller and historical 04e0 native ABI. This is a source/transport change. No qualified SDK packet, application acceptance, native build, simulator execution, signing or upload is produced by this change.

Actual postbuild01 is FAIL, with external consumer and EN/HE execution NOT_RUN. Its real metadata is retained in the test fixture with that scope; the original packer rejects it before collectors or archive creation. The producer's new f457 continuation is a separate later cohort and is not admitted by this commit.

## Frozen identities

| Identity | Value |
|---|---|
| Maktabah base | 5cbd1584c100b6bfdb0133347cf5cf1e5bc177a8 |
| Application source | f34d0ffecf613c1219ac5bab00ae2bde2ca03507 |
| Native02 compiler controller | 9e26543d5fc567e84508e2897d367bffc1e4ff05 |
| Native02 execution | local-b8279783-2661-4e9a-a366-035cfaf4ca9f |
| Native02 descriptor SHA256 | a3c6c4a744b680a2705b59bc0157632ac3ad01e0b1e5ce360ac01f6983bce4c2 |
| Post-build controller | 45c2f50e10775ba89a76c0c04a4e9505f78509ce |
| Controller tree | d1f8246f019be9641eaee0f1bcf1e99306d48fc4 |
| 56-file canonical map SHA256 | 0c7fc9eef76a85dd3a1b1471347d8ab00a66dc6a84e6ed539676067fa6435ac3 |
| Native02 anchor SHA256 | f8652e90b6102cf44c3c47c68121075b9c9c9dc587cc24be6b9d660ff3a43999 |
| Actual failed post-build UUID | local-412f612d-feca-49f3-9c06-018317a6efb9 |
| Historical native component | 04e0ab2c916542597a40f3a84669cee7fc44d529 / run46259857756 |

## Consumer behavior

`original_editor_local_admission.py` validates the exact 18-field observation, public controller SHA/tree/full map, original raw and canonical anchor, native02 descriptor and C9 observation, physical-source path names, original host, actual argv, timestamps and distinct continuation UUID. It preserves zero new framework-build credit. The already-failed native02 owner cannot erase the continuation fields from both sides to fall back to the earlier route.

Debug config and qualification carry the same observation directly. They also preserve the original compiler origin/control and the exact 7,949-file / 2,117,597,575-byte re-export receipt. Release carries the same observation only as a sixth field inside its Debug-owner envelope. Release retains its own distinct execution and all original COMPLETE, EN/HE and device-NOT_RUN conditions.

`prepare-local-original-editor-input.py` preserves the original COMPLETE gate. Once it is met, the packer compares the actual execution and retained post-build receipt, checks all controller source files, invokes only the original read-only controller observation and verify_end, and checks those files and the receipt again. It neither replays compilation nor imports an unrelated artifact.

The original 22 ABI verifier hashes, archived-component validation, fresh/donor routes, full packer prepare function and Release provenance function remain unchanged. The original physical Maktabah consumer and all SDK workspaces were read-only to this worker.

## Verification

- The same six rejection controls: baseline 0/6 -> candidate 6/6, with no fixture error in that comparison.
- Sixteen new focused methods plus fifty existing Debug/Release/ABI methods: 66/66 PASS, on the Mac with Python3.12. Total final controls: 72.
- Core's independent review: SOURCE REVIEW CLEAR on the actual three-file diff; no test rerun or native credit claimed by the reviewer.
- The actual failed producer cannot reach either a collector or ZipFile construction.
- Changed or aliased controller files are rejected before the original observer executes. Every filesystem fault fixture uses an isolated TemporaryDirectory.

Exact reproducible commands are in raw/candidate02/RESULT.json. The controls use an explicit physical TMPDIR under the worker's owned evidence directory and PYTHONDONTWRITEBYTECODE=1. There is no reason to rerun native SDK, engine, Reader322 or app gates for these metadata controls.

## Preserved intermediate failures

The first expanded control run correctly rejected an inexact fixture: JSON transport through JavaScript rounded nanosecond integers. The fixture was rebuilt directly on the Mac with Python from the exact original receipt (SHA4ab6220b...). Two existing tests also reached an earlier alias guard because macOS TemporaryDirectory used a /var path; the runner now supplies a physical TMPDIR. No production predicate or old assertion was weakened. candidate01, the initial fixture and the correction receipt remain retained.

A source-edit supervisor stopped after writing the three files because this Git version does not accept --no-cone on sparse-checkout add. The recorded resume first verified the exact partial source bytes, then materialized the existing original fixture. The original failure is retained; the source edit was not blindly replayed.

## Integration and custody

Branch: otz/integration-editor-postbuild-82e3b3e5.

Mac2 source: /Users/m1/builds/otz-integration-editor-postbuild-82e3b3e5/source.

Raw evidence, physical source review, original supervisors, baseline and candidate outputs remain in the parent directory, protected by .storage-pin and .fleet-preserve. All worker storage leases are terminal. Root may merge this helper change; source acceptance and the three actual variant contracts remain pending the final coherent producer cohort. The next f457 cohort requires a separately reviewed, explicit 19-field dispatch and predecessor binding.
