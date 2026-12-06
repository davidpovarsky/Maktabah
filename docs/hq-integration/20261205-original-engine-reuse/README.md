# Reuse of exact original Mac-built search frameworks

## Implemented route

The original HQ runner now accepts the explicit --local-engine-artifacts DIRECTORY option. This selects only the two fresh, original source-qualified Mac artifacts reviewed in Scripts/CI/reviewed-local-engine-artifacts.inputs.json. Both archives and both already installed frameworks must match the review exactly. This route performs no extraction or overwrite and never invents a prior application-build receipt.

The old GitHub artifact route, original Zayit rebuild selector and prior full-app prepared-input mechanism retain their original functions. The new route cannot be combined with --prepared-inputs-manifest. Other package/resource restoration, original SDK admission, CocoaPods, framework verification, actual source/package checks and the real native build continue in the original runner.

The new route records actual Mac tar SHA256 values in artifact_inputs. It does not label those files as the historical GitHub ZIP artifacts. A future whole-app prepared capture cannot silently reuse these new component records through the old prepared-input path.

## Source and artifact identity

The current product freeze is 95c4e64ebbeefd2bf30fc6f3eb607d48cfb35f38. The immutable original engine producer is 99f7927e4da72f2463417f5c2de2c4d20c6aa168. The Otzaria producer's 43 entries are preserved exactly; the only added paths are 78 explicitly identified standalone OccurrenceSwift test files. Its 18 actual non-test inputs match the original current-build receipt.

Zayit's 18 original Rust entries and unchanged original build script match the producer. The only Rust packaging addition is include/module.modulemap from original commit8f52d792be1ee86bea003ccdb7e9593b7f54fb2b, SHA2569252228d2eb2c9da13c844c6be454ace057648d096af763d72913c7ce77d06ac. The original builder copies this include directory into both framework slices. The new actual framework contains that exact module map. The old boolean rebuild selector is unchanged and still rejects this source delta when no local artifact route is chosen.

The admission validates the current whole engine/Rust/upstream trees, exact Git and physical identities for 39 producer/verifier files, original producer receipts, all12 framework files, complete archive membership, headers, Info.plist platforms and actual lipo architectures. Device arm64 and Simulator arm64+x86_64 remain required. It rechecks selected installed frameworks before and after app linking.

| Artifact | Bytes | SHA256 |
| --- | ---: | --- |
| OtzariaSearchEngine.xcframework.tar | 201912320 | 70f6c6d17018d70549d3bcb0b2024f14a0651de273129eafa6c0245cd2739ab5 |
| MaktabahZayitSearch.xcframework.tar | 123811840 | 5eaba3c468e7b14a779bc1501119da858312ca4e82264436861bec5bcc9a23b8 |

The review SHA256 is d9a63ce9c1be1c6a11ca88ec72eebf307cd045a95fe71331f4d117f10f409801. These are the new current builds, not the11301 maintenance binaries. Original producer logs are retained byte-for-byte, including lipo's original trailing spaces.

## Validation and limitations

All61 final focused controls pass: 15 new local-artifact controls, eight original Zayit source-closure controls, 12 original verified-cache controls and 26 original release-stage controls. The new negative cases reject substituted or stale binary/archive bytes, changed physical Rust/compiler lock/builder inputs, incorrect architecture/platform declarations, missing or duplicate members and symbolic/hard link archive aliases.

Two original suites initially encountered macOS's /var to /private/var temporary-path alias. Rerunning just those suites with an owned canonical TMPDIR passed; no original test or production guard was changed. Both attempts are preserved.

The new helpers also read the actual original Zayit tar and installed framework on Mac1, verified all seven files and all three architecture targets, and passed. No new compiler was launched. The original Otzaria build and architecture receipts are preserved. Root must run the standalone combined admission on Mac2 after branch intake to exercise the new helper against both actual installed frameworks together.

This is source and native artifact input admission only. The coherent original SDK cohort, original full source preparation, application build, runtime acceptance, signing and distribution are still separate mandatory work.

## Commands for root

After merging this branch, run the component-only combined admission from the root checkout:

~~~sh
GIT_ATTR_NOSYSTEM=1 /opt/homebrew/bin/python3.12 Scripts/CI/local_engine_artifacts.py --root /Users/m1/builds/otz-integration-release-82e3b3e5/source --artifact-directory /Users/m1/builds/otz-integration-release-82e3b3e5/local-engine-artifacts
~~~

After the coherent original SDK and full application source binding are prepared, add the same directory to the unchanged original app build route:

~~~sh
GIT_ATTR_NOSYSTEM=1 /opt/homebrew/bin/python3.12 Scripts/CI/hq-stage2-focused-apple.py --build-for-testing --original-editor-routes --local-engine-artifacts /Users/m1/builds/otz-integration-release-82e3b3e5/local-engine-artifacts
~~~

The existing original SDK flags remain subject to their actual admitted cohort. The command is not a claim that current8b application metadata or the missing99 installation marker has been resolved.

STATUS.json lists the exact additional module, review and receipt paths for the new cohort's execution-input closure. Bind them through the reviewed source preparation rather than editing a frozen old receipt. Production Source, Vendor, app project, SDK pins and package lock were not changed in this branch.
