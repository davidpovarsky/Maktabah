# Local full Release: actual sequence and capacity

**Do not start the full run within the currently measured space.** This is a read-only source assessment; it executed no simulator, compiler, installer or application test. SOURCE-AND-CAPACITY.json records exact input hashes and the root owner's 20:56:14 UTC measurement.

## Original order, without partial stages

| Stage | Original command/entry | Bound and retained result |
| --- | --- | --- |
| Cheap native source checks | runtime27.py invokes the original palette/sidebar swiftc checks; optional runtime27-hid.py prepare | 180s each; HID 360s. No UI credit. |
| Debug app and UI runner | hq-stage2-focused-apple.py --build-for-testing --derived-data build/DerivedData --original-editor-routes --local-engine-artifacts <actual directory> |4200s parent budget; actual three editor variants must already be admitted. |
| Hosted original inputs | runtime27-hosted-source-inputs.py |7200s parent budget, hosted native build 2400s; one fresh iPad installs exact v40, then 6 menu cases and 1 Embedded provider oracle. It seals actual source input and deletes its owned simulator after successful cleanup. |
| Separate prototype oracle | build-faithful-prototype-reference.py |900s; original separate prototype app retained. |
| Full native matrix | run-faithful-ipad-matrix.py |12600s parent budget.11-inch 82 UI+1 oracle;13-inch 34 UI+1 oracle and 1 largest-text UI; iPhone 18 UI. These 3 owned devices run serially and are deleted by original cleanup. |
| Production and R5 | run-faithful-production-release.py |54840s parent budget. Builds actual Release with jobs 8, retains Debug, creates a fresh 13-inch iPad, installs v40 through Debug, runs R5, then installs Release in that same container and runs 1 Release UI case. |
| Complete admission | complete_release, then seal_local_release |All 136 UI+2oracles plus R5 remain mandatory. Same frozen SHA, actual products, dependencies, raw results, source and toolchain are reverified. |

R5's original additional budget is 47640s:29 UI invocations contribute 38640s,3 original hosted source exports contribute 7200s, and setup/cleanup 1800s. The ordinary production budget adds 7200s. These are existing maximum orchestration allowances, not measured normal durations; all XCTest deadlines and assertions are unchanged.

There are 5 owned simulators across a successful complete run, with at most 1 active at a time. A cleanup failure is preserved and can leave a device behind; it must not be counted as successfully reclaimed space.

## Concrete space blocker

The original database preflight is remaining compressed bytes +6×archive +one multipart assembly +1GiB. For exact v40, the archive is 2,129,902,636B:

| State | Required free bytes |
| --- | ---: |
| Original new-device/cold installation |18,112,962,912 |
| Both exact complete parts already admitted in that device's cache |15,983,060,276 |
| Root measured actual free bytes at 20:56:14 UTC |13,250,056,192 |

The full original path currently has no production cache-import CLI. The hosted and R5 devices are independent, so plan for two serial cold native installations. The existing canonical DB, parts and service receipts cannot substitute for either installation. Production requests databaseOnly, not a second full search-index extraction.

Root's current reservations are external Hanlin 3GiB, OS 4GiB, source preparation 64MiB and Core SQL 256MiB. Cold installation plus those reservations requires 25,964,700,000B, a deficit of 12,714,643,808B at the recorded free-space measurement. Even after the two small source/SQL phases close, the threshold is 25,629,155,680B, a deficit of 12,379,099,488B. **Both values exclude future compiler, Pods, products, simulator overhead and xcresult growth.** Obtain fresh measurements and an explicit forecast before admitting the run. The SDK's three new producer builds also require their own reservation; they had none active at the quoted checkpoint.

## What must stay

Through final seal and independent gate verification, retain all actual files under build/artifacts, build/hq-stage2 and build/study-layout-source-oracle. The local envelope hashes their complete inventory and evidence mtimes. Retain the actual Debug app/UI Runner, Release app/UI Runner, separate SafariPrototypeReference.app and all generated Debug/Release .xctestrun products; plugins and frameworks inside those bundles are part of their byte inventories.

Retain source/dependency inputs for the final original auditor: exact source and gitlinks, managed Hanlin installation, original Notebook/Sefaria inputs, Pods/generated providers, build/SourcePackages/checkouts, Podfile.lock, package locks, generated configuration and original engine frameworks. SourcePackages is shared by the Debug, hosted and Release builds.

The original monolithic --local-release route rejects RUNTIME27_RELEASE_STAGE. It has no compiler phase-close hook between those builds. Existing compiler-capacity-plans belongs to HQ's direct CLI and is not forwarded by runtime27.py. This review adds no hook and proposes no changed gate. Schedule unrelated completed archive/cleanup phases before the full run; rely only on the original owned simulator cleanup inside it. Compiler caches are not automatically pruned by this path.

## Exact invocation and output placement

After the original producers and final source freeze are complete, run from the physical consumer with its exact reviewed FROZEN_SHA. Use a new external attempt directory. Do not write a supervisor log into any sealed evidence or product root: runtime27 prints after sealing, which would change that log and invalidate its own envelope.

```sh
env -u RUNTIME27_RELEASE_STAGE -u FAITHFUL_RUNTIME27_MANIFEST \
  -u FAITHFUL_DIAGNOSTIC_CASES -u OTZARIA_LOCAL_RELEASE_CONTEXT \
  -u OTZARIA_LOCAL_RELEASE_CONTEXT_SHA256 \
  GIT_ATTR_NOSYSTEM=1 RUNTIME27_MODE=release EXPECTED_CHECKOUT_SHA="$FROZEN_SHA" \
  DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer \
  FAITHFUL_RUNTIME27_IDENTIFIER=com.apple.CoreSimulator.SimRuntime.iOS-27-2 \
  /opt/homebrew/bin/python3.12 Scripts/CI/runtime27.py --local-release \
  --local-engine-artifacts /Users/m1/builds/otz-integration-release-82e3b3e5/local-engine-artifacts
```

Capture the producer's stdout/stderr outside the consumer's sealed roots. Preserve prior attempts first: the local route refuses existing local context/provenance/result files, and the hosted producer refuses an existing runtime27-hosted directory.

On genuine completion, hash the emitted local-release-provenance.json and pass that actual digest; no receipt import or manually built result is accepted:

```sh
/opt/homebrew/bin/python3.12 Scripts/CI/verify-runtime27-release-gate.py \
  --expected-sha "$FROZEN_SHA" \
  --local-provenance "$CONSUMER/build/artifacts/runtime27/local-release-provenance.json" \
  --local-provenance-sha256 "$ACTUAL_PROVENANCE_SHA256" \
  --out "$EXTERNAL_ATTEMPT_DIR/release-gate.json"
```

The --out argument is mandatory and must be outside sealed roots. The gate also writes runtime27-approved-inputs.json beside it. Current max_age_hours is 24 from actual completion, and the tested SHA must remain exact. Signing, archive and TestFlight remain root's subsequent separately authorized work.
