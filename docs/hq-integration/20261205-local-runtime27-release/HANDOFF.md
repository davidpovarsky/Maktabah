# Original complete Release on the execution Mac

## Outcome and scope

Implementation commit: b328cb865c9cbd4293b7cd6b63de51502099525f.
Parent: 7da5e4492a20040156751837fe00cbbee428c37d.
Development and controls ran only on Scaleway Mac1 in
/Users/m1/builds/otz-integration-binding-82e3b3e5.

This adds an explicit local provenance route to the existing complete Release
producer. It does not claim application, simulator, SDK, signing, upload or
TestFlight acceptance. No native application build or native UI invocation was
started by this change. The selected15 cohort is still pending its original
publisher and final owner freeze; no SDK/project/pin/source product file changed.

The original GitHub run verification, verify_artifact_evidence,
candidate_dependency_requirements, verify_prepared_inputs, _manual_context,
staged artifact validation and fetch functions remain byte-identical. Their
existing branches remain the default. Local provenance is an explicit choice,
never a failure fallback or synthetic GitHub identity. Owner policy, registry,
keys and Ed25519 code are unchanged. The local UI envelope does not itself grant
distribution authorization or introduce a new approval request.

## Concrete changes

| File | Behavior |
| --- | --- |
| runtime27.py | Optional --local-engine-artifacts forwards only to the original HQ command; --local-release creates an exclusive actual Mac execution context and seals only a successfully completed original release result. |
| runtime27_release_handoff.py | Hosted producer context can explicitly read the producer's path-and-digest-bound local context. The old manual/push branches remain unchanged; malformed local context cannot fall back to them. |
| runtime27-release.py | Monolithic production orchestration now adds the exact original R2–R5 budget already used by runtime27-release-stages.py. No native case deadline or assertion changed. |
| verify-runtime27-release-gate.py | --local-provenance plus --local-provenance-sha256 validates the original in-place complete producer envelope and invokes the unchanged full artifact and prepared source validators. |
| test-runtime27-local-release.py | Synthetic negative and positive policy controls, explicitly labelled as non-native evidence. |

Local provenance binds the exact checkout (no documentation-descendant reuse),
real Mac identity and UID, actual Xcode/compiler/SDK/runtime, original driver
bytes, source/project trees, current original SDK proof and committed package
lock, original hosted predecessor, complete raw evidence, and the actual six
Debug/Release app/runner/test executables. It also inventories both complete app
and runner bundles, their resources/extensions, actual test-run products, and
the separate original Safari prototype app. Executables must match all native
configuration reports and pass the existing platform codesign verifier.

The consumer rejects missing, changed, aliased, extra or substituted raw files
and product bytes. The envelope itself is externally pinned by SHA-256. Its
completion must be no more than the original 24 hours old, with a valid start
interval and newly written native results. It reuses the original prepared
source/toolchain auditor at sealing and final consumption. No archive import,
signature imitation, GITHUB_* creation, source acceptance bypass or SDK marker
creation is part of this route.

## Required genuine acceptance, unchanged

| Configuration | Data | Native UI cases | Separate oracle cases |
| --- | --- | ---: | ---: |
| ipad11-native | miniTest10 / Debug | 82 | 1 |
| ipad13-native | miniTest10 / Debug | 34 | 1 |
| ipad13-largest-text | miniTest10 / Debug, accessibility-extra-extra-extra-large | 1 | 0 |
| iphone-native | miniTest10 / Debug | 18 | 0 |
| ipad13-production-release | Original production corpus / Release | 1 | 0 |
| Total | Five exact original configurations | 136 | 2 |

The current R5 target manifest additionally requires 29 genuine system-surface
UI executions and three hosted original-provider exports, with Hebrew
language/locale and all three original engines. The unchanged runtime_policy
checks these separately. Its actual corpus requirement is v40 SHA-256
8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01,
4,355,063,808 bytes and 8,259 books. A component receipt, miniature corpus,
self-asserted status or a completed 136-case matrix cannot replace this evidence.

The mandatory original hosted menu/Embedded source producer runs before the
matrix. The 136-case manifest includes the original 15-stage Embedded diagnostic
and native three-engine/bootstrap/TOC/reader/study/search interactions. The
previous 322 Reader component cases and 11 qualification checks, original
strict-provider pass, native engine tests and SDK component receipts retain their
own exact scopes; this route does not rerun or reclassify them as full-app UI.

## Original execution sequence and budget

These are the existing orchestration ceilings, not measured predictions.

| Stage | Original entry point | Maximum seconds |
| --- | --- | ---: |
| Actual SDK/source/engines/app/UI build | hq-stage2-focused-apple.py --build-for-testing --original-editor-routes | 4,200 |
| Original hosted menu and Embedded source inputs | runtime27-hosted-source-inputs.py | 7,200 |
| Separate byte-identical prototype | build-faithful-prototype-reference.py | 900 |
| Complete native matrix and large text | run-faithful-ipad-matrix.py | 12,600 |
| Original production Release work | run-faithful-production-release.py original allowance | 7,200 |
| Additional R5 original case orchestration | runtime_policy.orchestration_budget | 47,640 |

For R5 the existing budget is 38,640 UI seconds + 7,200 hosted-provider seconds
+ 1,800 setup/cleanup seconds. The production envelope is therefore 54,840
seconds; the listed stage envelopes sum to 79,740 seconds before the small
initial probes/component compilations/HID setup/source checks. Per-case XCTest
allowances remain 240 or 300 seconds exactly as selected by the original policy.
Do not wrap the whole local sequence in the old 7,200-second production timeout.

The runtime producer creates and deletes its own disposable devices. The three
miniTest10 device configurations and the large-text check use the original
matrix lifecycle. The hosted producer and the later production/R5 sequence have
their own original production installation lifecycle. Preserve any unrelated
active Hanlin devices/jobs.

## Exact invocation after the coherent source freeze

The integration owner must first merge/admit the coherent original SDK cohort,
regenerate original reviewed source manifests, commit the final lock/project
inputs, install its authentic original native dependencies, and select the
final exact SHA. Both original native engines already have independently
qualified local archives; HQ revalidates all their source/hash/architecture
predicates through --local-engine-artifacts. This option does not bypass any
SDK or source preflight.

Mac2's actual toolchain, supplied by the SDK owner, is Xcode 27.2 build 27B52 at
/Applications/Xcode_27.2.app/Contents/Developer, with runtime
com.apple.CoreSimulator.SimRuntime.iOS-27-2 / 27.2 / 24B8117.

Run from /Users/m1/builds/otz-integration-release-82e3b3e5/source using the
already qualified Node/CocoaPods/Ruby/Python environment. The only SHA below is
an explicit final-freeze placeholder; it must be replaced by the actual
integration owner commit, never the historical 11301 or dev revision.

~~~bash
RUNTIME27_MODE=release \
EXPECTED_CHECKOUT_SHA=FINAL_FROZEN_COMMIT \
DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer \
FAITHFUL_RUNTIME27_IDENTIFIER=com.apple.CoreSimulator.SimRuntime.iOS-27-2 \
/opt/homebrew/bin/python3.12 Scripts/CI/runtime27.py \
  --local-release \
  --local-engine-artifacts /Users/m1/builds/otz-integration-release-82e3b3e5/local-engine-artifacts
~~~

Run it as one owned background process, preserving its stdout/stderr in the
parent execution directory outside build/artifacts. Do not set
RUNTIME27_RELEASE_STAGE, diagnostic selections, fake GITHUB_RUN_ID, or any
local-context environment variables manually: the producer creates the latter.
Keep the existing authenticated source/dependency connections.

The local route refuses to overwrite an earlier context/result/provenance.
Preserve prior attempts and their original hosted evidence before a retry,
using the owner's existing artifact retention process. Do not edit an old
context or result to restart it.

Only a genuine complete pass emits:
build/artifacts/runtime27/local-release-provenance.json.
Read its actual SHA-256, then run:

~~~bash
DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer \
/opt/homebrew/bin/python3.12 Scripts/CI/verify-runtime27-release-gate.py \
  --expected-sha FINAL_FROZEN_COMMIT \
  --local-provenance /Users/m1/builds/otz-integration-release-82e3b3e5/source/build/artifacts/runtime27/local-release-provenance.json \
  --local-provenance-sha256 ACTUAL_PRODUCER_ENVELOPE_SHA256 \
  --out build/local-release-gate/result.json
~~~

The gate writes the original runtime27-approved-inputs.json format only after
the full local validation. Its normal --check-prepared-inputs route remains
available immediately before signing. The root owner retains build number,
archive, Distribution identity, four extension signatures/entitlements,
upload and App Store Connect processing/group verification responsibilities.

Keep the sealed artifact roots and actual products unchanged until consumption.
The enclosing stdout log and gate outputs must stay outside build/artifacts,
build/hq-stage2 and build/study-layout-source-oracle. No local evidence is
uploaded or copied to Google by this change.

## Actual resource evidence and safe reuse

The Core owner supplied these already verified, retained Mac2 paths:

- /Users/m1/validation/otz-final01-corpus-v40-20261203/seforim.db:
  4,355,063,808 bytes, the exact v40 digest above.
- The same directory's lexical.db: 57,122,816 bytes,
  SHA-256 b42e36626802629fed178068e8cf11f0f034d6f24ae3b72ac9999b9311bf299f.
- /Users/m1/validation/otz-final01-library-integration-82e3b3e5/managed-corpus:
  the original service-accepted database/search pair and a 74-file Zayit index
  with 4,108,856,448 logical bytes.
- The canonical Otzaria search download remains in otzaria-parts:
  15 parts / 4,150,325,346 compressed bytes; its 5,696,232,697-byte extraction
  was not accepted or executed here. It is distinct from the Zayit index.

The original Library receipt (commit81d186e) records an actual 48.144-second
service acceptance with rollback/fresh-process/book-count checks. Those are
reusable component facts, not R5 or application acceptance.

At the latest owner observations Mac2 had 8,189,120,512 free bytes and Mac1
10,589,278,208. Neither observation authorizes removal of other work. A phase-fit
check must account for real Debug/Release products, simulator installation and
owned caches before full compilation. Use the original native installer for the
actual simulator corpus; do not copy a service fixture into the app or fabricate
its installation receipt. Retained canonical/managed corpora remain read-only.

Mac1 currently has only Xcode27.0, so it cannot execute the actual SDK27.2 full
sequence merely because runtime27.2 is present.

## Validation and limits

- 30 local provenance/control tests: PASS.
- 34 unchanged original handoff controls: PASS.
- Three real CLI refusals: missing original envelope, mixed GitHub/local mode,
  and an output path inside the sealed evidence: PASS, no native work started.
- Original artifact verifier exercised with a fully labelled synthetic current
  136+2 matrix and original R5 policy fixtures; no native/UI credit.
- Exact function-byte checks cover the legacy GitHub and prepared-source gates.
- Original R5 policy source is byte-identical; its measured formula is preserved.
- git diff --check: PASS.

Two separately attempted older standalone test entry points were not counted
as green: the current older main-only gate fixtures lack R5 evidence in six
cases, and the producer fixture imports a missing test_hanlin_runtime.py.
Their raw diagnostics are retained. They are fixture/harness gaps, not evidence
that native acceptance passed or failed. The local controls exercise the
unchanged full artifact verifier with the current mandatory R5 fixtures.

No native full-app, original SDK25, distribution or TestFlight result is
claimed by these controls. See VALIDATION.json and the exact raw logs.
