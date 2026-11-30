# Original native dependency compatibility

Owner: system-integration background/native-closure agent. Initial real native
checkpoint: 798bb579677c14ee1d6f9301d5635566f2eab7d6.

Actual iOS 27 extension compilation rejected React Native 0.81.6's direct
UIApplication.sharedApplication use in RCTScrollView.m, followed by AppAuth's
custom-browser calls. A source audit of the actual generated Pods membership
found the same unguarded application access in Fabric scrolling and several
original Expo/authentication UI modules. All affected Pods inherit
APPLICATION_EXTENSION_API_ONLY=YES in their generated xcconfigs.

The original RCTUtils.h already exposes RCTSharedApplication(), documented to
return nil in an app extension. Its pinned implementation checks the main
bundle's .appex suffix before accessing the normal app singleton. These
generated overlays connect the exact UI access points to that original helper.
The normal app receives the same original UIApplication instance. No content
provider, text parser, search algorithm, authentication store or engine is
replaced.

| Original owner | Exact native connection |
| --- | --- |
| React Native | Classic and Fabric scroll responder application lookup |
| Expo Modules Core | Existing delegate fallback and current-view-controller lookup |
| Expo Constants | Status bar lookup, which has no application in this host |
| Expo KeepAwake | Original idle timer access; activation explicitly rejects an extension |
| AppAuth | Custom-browser launch returns NO before app-only configuration when no application exists |
| GoogleSignIn | Existing nil-window/completion path in its UI error handler |
| RN Apple Authentication and InAppBrowser | Existing presentation-window lookups |

Source ownership and admission:

- Shared node_modules and the downloaded original Pod sources remain unchanged.
- The original package lock, npm package manifests or CocoaPods version/spec
  identities, source files and original helper files match recorded hashes.
- CocoaPods generates only the approved files under Pods/MaktabahSystemSources
  and binds the original source build entries to those exact outputs.
- The two previously independent authentication Pods gain an explicit build
  dependency on the already-linked original React-Core helper product.
- Every native build verifies source, helper and output bytes and the exact
  project commit. An upstream change fails admission until its small connection
  points are reviewed again.
- No compiler availability suppression or shared extension behavior flag is
  added. The same Pod product preserves normal app behavior.
- Every system host declares an .appex product, matching the original runtime
  check. The first real build actually created MaktabahSystemIntents.appex in
  Build/Products/Debug-iphoneos, matching its CocoaPods-integrated PBX reference.
  That is wrapper evidence; Bundle.main in a running extension remains a
  separate cold-host acceptance requirement.

The manifest is native-extension-compatibility-v2.json. The adjacent
original-native-extension-helpers-v2.patch records all exact original changes
for review. The generator applies the same bounded replacements in generated
copies and does not edit the installed source. Receipts bind every input and
output and do not certify native execution.

Controls:
ruby Source/ChavrusaText/SystemIntegration/Background/Verification/test-system-extension-native-sources.rb

Ten controls cover unchanged surrounding source, changed inputs, exact approved
occurrence counts, missing/ambiguous connection points, output hashes and linked
output destinations. The actual Xcode compiler and cold extension execution
provide native qualification.
