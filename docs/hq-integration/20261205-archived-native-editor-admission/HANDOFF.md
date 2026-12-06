# Original archived native ABI consumer successor

## Scope and current result

This is a source/transport change, not application or SDK runtime acceptance.
The actual application producer is Anytype commit
f34d0ffecf613c1219ac5bab00ae2bde2ca03507. Its ABI remains the original
04e0ab2c916542597a40f3a84669cee7fc44d529 / run 46259857756 component.
No ABI build, SDK build, simulator, signing or artifact upload was performed by
this change.

The original consumer at 503e2ce63974c38f94b3159f1d34ceb32b106305 rejects the actual
adoption receipt (SHA256 51de8053cd3ae2e0376a4a9f33f7c271e12a9e5f6ae5f1edd4cca2dbdb8dd45f)
as an unsupported Import ABI schema; both existing fresh/donor collectors return
empty. BASELINE.json retains that observation.

The new explicit route is
otzaria.original-archived-native-application-input/1. The original fresh, donor
and saved-body routes remain in place. All 30 original packer require predicates
are preserved, and their collector bodies are byte-identical. The legacy
source-comparison receipt records the bounded dispatch changes.

## Exact producer and proof

The source record is the already public original file
docs/otzaria-integration/20261205-original-editor-application50b/ORIGINAL-NATIVE-COMPONENT.json
in Anytype f34d0ffe. Its unchanged SHA256 is
61bbbba15e2645a261066a21633e9ecd2bd6539d9eae4559798ee87734d3d8f3.
The same bytes are retained as the test input in
Tests/HQ/archived-native-component-04e0.json. That record preserves all 17 native
files, 10 equal source scopes, original qualification counts and original
GitHub native producer identity.

The packer runs the original application_native_sdk_input.verify on the
physical producer and immutable archive. It checks the exact current Git source,
the frozen 22-file original Python source closure before and after verification,
the actual source observation, adoption receipt and committed component file.
The original verifier checks the archive, native file bytes, source equality,
original receipts and historical wrapper references. It creates no native
binaries and assigns no GitHub identity to the current Mac execution.

There are two additional local_receipts roles:

* abi_archived_component: the exact original public component JSON.
* abi_archived_verification: the packer's actual current original-verifier
  observation, with schema otzaria.archived-native-application-verification/1,
  status CURRENT_ORIGINAL_ARCHIVED_NATIVE_VERIFIER_PASS, returncode 0,
  producer_source_sha, source_observation_sha256, abi_sha256, component_sha256,
  verifier_sources (path to SHA256), observed_heart, source_unchanged true,
  new_native_tests 0 and new_sdk_or_ui_credit false.

The ordinary Debug configuration remains schema 3, local-mac, Debug,
iphonesimulator, and requires all existing COMPLETE, exact-lock, shared-owner,
compiled public API, English/Hebrew runtime and export-inventory predicates
before the packer reaches this collector. An unfinished producer cannot create
an admission candidate or archive.

## Release boundary

ReleaseSimulator and ReleaseDevice retain production-input/1, their own
compiler UUID and all existing platform, source-before/after, signing-team,
same-toolchain, COMPLETE and exact ABI-owner predicates. Their new explicit
abi_provenance selects the same original archived component route.

validate_archived_application_abi(values, config, heart, before,
source_before_role='abi_source_before') binds the adoption to the original
Debug owner and source observation. It never substitutes the Release UUID for
that owner and requires a distinct Release compiler UUID. The original
English/Hebrew observations remain mandatory for ReleaseSimulator.
ReleaseDevice continues to require device_runtime=NOT_RUN and no fabricated
device runtime observations. Passing Debug cannot qualify either Release
variant.

The original Release packager owner will copy the two unchanged JSON receipts
from the actual qualified Debug packet. It must not manufacture another
observation. All three variant contracts remain under that owner's custody.
This commit changes no variant contract, UNBOUND marker, SDK pin or source file.

## Validation

On Mac1, 41 focused controls passed: 21 new archived-route tests and 20 unchanged
local/donor controls. controls-final.log contains the raw result. Controls cover
all three route shapes, missing/extra evidence, source/UUID/binary/receipt
substitution, changed generated/native inputs, original verifier hashes,
JSON flag types, unfinished Debug, Release language/platform separation and
device runtime boundaries. Collector negative controls stop before execution
of changed or foreign source. They are synthetic transport controls, not
framework, ABI, UI or application runtime acceptance.

The physical positive collector and all three actual framework variants still
require the original producer's genuine COMPLETE receipts. No positive source
manifest or framework receipt has been invented.

## Integration and invocation

After this commit is reviewed/intaken, the SDK owner runs the original packer
once, only after its actual Debug qualification completes. From the final
Maktabah consumer source, with a fresh destination:

    /opt/homebrew/bin/python3.12 -B Scripts/CI/prepare-local-original-editor-input.py \
      --producer-root /Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-producer \
      --producer-evidence /Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-producer/build/application50b-debug01-evidence \
      --abi-receipt /Users/m1/builds/otz-integration-sdk-82e3b3e5/original-editor-producer/build/application50b-debug01-evidence/original-native-adoption.json \
      --destination build/original-editor-application50b-debug-input

Do not reuse a partial destination. The original packer already rejects it.
No archive or Lib copy is required for the provenance collector; only the
ordinary finished framework packaging remains.

The final execution-input source freeze must include the actual hashes of:

* Scripts/CI/prepare-local-original-editor-input.py
* Scripts/CI/original_editor_local_admission.py
* Scripts/CI/original_editor_production_admission.py

These paths are being added by a separate bounded closure commit alongside the
two pending genuine Release contract paths. The original preparer and collector
functions remain unchanged. Root retains the final source freeze, compilation,
signing and release ownership.

## Workspace custody

Development and all controls ran on Mac1 in
/Users/m1/builds/otz-integration-editor-archived-input-82e3b3e5.
The original Mac2 source-only clone is preserved without code edits.
Its read-only Git operation timed out (job_d5d053cb81e4); no build or SDK copy
was started there. The active task reserved at most 512MiB for source/controls.
No consumer or producer workspace owned by another agent was modified.
