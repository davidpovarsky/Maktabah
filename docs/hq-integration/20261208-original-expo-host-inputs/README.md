# Original Expo 58 native inputs for the application Pods

The application's Expo 58 npm graph must consume the same original native cohort
as the Anytype/Hanlin SDK. The previous app build reached extension linking but
mixed ExpoBrownfield 58 with ExpoModulesCore 3.0.30. This integration stages the
published, normalized cohort through the original Expo and React Native local
archive interfaces. It does not compile, thin, sign, or rewrite a native binary.

## Admission and ownership

`Scripts/CI/original_expo_pod_inputs.py` requires the original Hanlin catalog
implementation, its published fifteen-artifact/five-support-group catalog, all
verified archives, the installed source, and actual original SDK distribution
admission for every requested platform. It compares every file and symlink in
the selected SDK framework to its normalized catalog slice. The seven shared
dynamic frameworks are ExpoModulesCore, ExpoModulesJSI, ExpoModulesWorklets,
ExpoBrownfield, React, ReactNativeDependencies, and hermesvm.

The host consumes the single original manufacturer JSI CocoaPods helper at
`Scripts/Expo/original-jsi-pod-input.rb` in Hanlin. That helper was published in
commit `53f902570c4ed02753866f6fde2dca43377b9019`, SHA-256
`79919bbb6327052e926a92dad96b3c1621d6f1327d37a7eca85575afe91649d3`.
It retains the actual original pod metadata and dependencies, uses the genuine
JSI XCFramework, and rejects the original stub generator on any modified or
missing framework. Its canonical-path check accepts a symlink to the same
authenticated source directory and rejects a different source tree.

The existing original-expo-pod-projection.rb assigns the seven shared dynamic
frameworks to the existing application SDK embedding owner. CocoaPods keeps
their link, header, dependency and resource wiring. Release binary wrapper
flavor is explicit; Debug application and source pods retain Debug behavior.
All four extension targets and their original source compatibility checks remain.

## Prepare and install

Run the following only after the new original catalog and SDK admission exist.
Replace the uppercase arguments with actual verified paths. The admission JSON
must already be committed in the application source. Repeat --admission for a
second platform when both original SDK distributions are available.

```sh
/opt/homebrew/opt/python@3.12/bin/python3.12 -B Scripts/CI/original_expo_pod_inputs.py \
  --root APP_ROOT --hanlin-root INSTALLED_HANLIN_ROOT \
  --catalog PUBLISHED_CATALOG --assets CATALOG_ASSETS \
  --admission Scripts/CI/ACTUAL_SDK_ADMISSION.json \
  --hermes-tar ORIGINAL_HERMES_TAR \
  --output APP_ROOT/.build/ci/original-expo-pods
```

The ordinary application Podfile then reads the bound input receipt before
dependency resolution. It refuses absent or changed SDK admission, source,
catalog, archive, helper, and complete shared framework ownership. A prepared
receipt belongs to one exact application source commit and must be regenerated
after source integration. No new native build is needed for this archive staging.

React, dependencies, Core and Worklets use their original local archive routes.
Hermes retains the original header/runtime bytes and the genuine locked
hermes-compiler 260318099.0.5 host tool (HBC 99); its SHA-256 is
`692d632cd4093b5225ed9194de0c223a9129b1f852515a0d86907e834c57950e`.
The npm package-lock remains exact. The new Expo 58 source-overlay manifest
preserves exact before/after hashes and the existing extension compatibility
gate; it does not change the upstream dependency checkout.

## Observed validation and limits

- Six focused Python controls passed for whole-tree equality, symlink escape
  rejection, archive preservation and exact device/simulator slice selection.
- Actual CocoaPods 1.17 / Downloader 2.1 and the original React Native podspec
  prepare commands preserved all tested native framework members: React 810,
  ReactNativeDependencies 1,739 and Hermes 5. Both original header namespaces
  were present; the actual packaged Hermes compiler returned the pinned version.
- The original application Podfile rejected a missing genuine SDK/catalog
  receipt before dependency resolution.
- The shared manufacturer JSI helper passed fourteen controls with the real
  CocoaPods API, original Expo installer and genuine three-architecture JSI
  output, including the same-source symlink alias and different-tree rejection.
- Existing projection controls from commit 00d4729 remain applicable because
  that helper is unchanged. They include thirteen CocoaPods/Xcodeproj controls
  and actual Xcode 27.2 build-setting resolution.

The small result receipts are included beside this document. Full logs and
original input archives remain in their recorded owned evidence directories.
These checks do not constitute a full new SDK admission, app build, archive,
runtime test, signature, or TestFlight upload. The next integration step is the
actual admitted catalog/SDK input preparation followed by original pod install;
the Expo provider generator must then be checked against its genuine new output.


## Expo 58 provider source follow-up

Actual original provider generation initially failed because Expo 58 looks up
package.json from --project-root, while the original Ruby manager passed that
option only to resolve. This brownfield Swift app keeps its original JS project
in Vendor/SefariaMobile/Upstream. The host now forwards the already-declared
projectRoot through the original manager base arguments; generator implementation,
registry construction and target scripts remain original.

All six original bootstrap and configure-script invocations then passed. The
complete registry retains all eleven resolved packages, including DomWebView,
LogBox, Core and JSI. Actual captured provider bytes differ only in the prescribed
App Groups literal: the five product targets have their tracked groups, and the
native test target has no invented entitlement. The verifier binds project root,
target name, concrete iOS platform and tracked-or-absent Podfile properties.

Forty-two provider controls and eighteen prepared-source controls passed,
including six new project/target/platform/property substitution controls.
The previous actual Expo54 fixture is retained; the new Expo58 fixture contains
actual new generator outputs and preserves the prior observed PBX test structure.
This source-generation capture does not claim a new dependency installation,
SDK admission, native application build or new PBX integration. The actual SDK
admission and full pod installation remain the next integration step.


The original precompiled-module resolver also assumed the JS package root was
the current Swift app directory. Its original invocation now runs temporarily
in the declared upstream JS root and restores the app cwd. Actual original
resolve and react-native-config calls passed with all eleven Expo packages and
twenty-six React Native dependencies; no native cache was cleared or binary
compiled for those controls. The sixty preceding controls were retained after
only AST-equivalent final-newline normalization; before/after hashes are recorded.

Original catalog publication uses two distinct source identities. The native
manufacturer commit is catalog.sourceCommit; the original verify_installed_source
returns the later installed publication revision after checking every declared
preparation input. SDK Hanlin revision is bound to that verified installed source;
the producer revision remains separately bound in the native input receipt.
The complete catalog archives, installed source inputs and SDK framework bytes
are still required and rechecked.
