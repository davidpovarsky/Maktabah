# R5: preserve the original per-target Simulator/host SDK selection

Status: exact invocation delta and Python syntax verified on Scaleway Mac1. Current full application compilation remains NOT_RUN.

The Release runner retained a global `-sdk iphonesimulator` override. Its original `xcodebuild_environment` boundary only removes download tokens; it does not alter arguments or SDK selection. Original Maktabah compiler run [44465725912](https://github.com/davidpovarsky/Maktabah/actions/runs/44465725912), source `b4477a9e4fc69fe7f3c85b7a65b736feeb3e2041`, reported EquatableMacros targeting the iOS Simulator while its SwiftSyntax modules were for macOS. Original fix `963842a7396a98e3614efe65fd6f24f357232db5` removed exactly this override from the HQ Debug build and retained the Simulator destination. The original diagnosis is recorded in `docs/hq-integration/hanlin-consumer-20261119/HOST_SDK_AND_XCTEST_20261119.md`; its exact change is copied here as `ORIGINAL-PRECEDENT.patch.gz`.

This separately reviewed successor applies the same two-argument removal to `Scripts/CI/run-faithful-production-release.py` and records the original `PER_TARGET_FROM_ORIGINAL_SIMULATOR_DESTINATION` selection label. The real application still targets `generic/platform=iOS Simulator`, Release, arm64 and the same scheme/workspace. Every other build argument, original SDK route, macro/plugin validation, signing setting, pinned package policy, required test case and acceptance assertion is retained. The canonical v40 argument fix in parent `41e6efdf11d40fa1c43e2c4470abd9f3e2ccd78c` remains present.

The executable file is downstream CI orchestration, absent from maintained upstream `4203de5fd77beb119e5826e039be1a61325f7be0`. Source/Vendor/project files and all original verifier policies are unchanged.

`VALIDATION.json` retains both actual source-derived argument arrays, confirms that deleting only `-sdk iphonesimulator` produces the complete new array, records the current original environment boundary and both file hashes, and records syntax/diff checks. These are source checks, not a replacement native build. Full release acceptance still requires the real current Apple build and original UI/runtime gates.

- Worktree: `/Users/m1/builds/otz-integration-r5-v40-82e3b3e5/source`.
- Branch: `otz/integration-r5-v40-82e3b3e5`.
- File SHA256 before: `1d669a0287e06010f93b5bcb821ce973b4db868f93dc900b50ed4240e37fc738`.
- File SHA256 after: `692c5b3ce536663835fcaf73a94cf2a2927b08d94a13bd0ed3c7dc2831108a36`.

Root owns integration/build/release. Reader's local-source binder must capture this final hash after intake and before the positive source freeze. A revert restores the old override and the same documented host-target mismatch risk.
