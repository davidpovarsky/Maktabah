# Original native dependency compatibility

Owner: system-integration background/native-closure agent. Base native checkpoint:
798bb579677c14ee1d6f9301d5635566f2eab7d6.

The first real iOS 27 extension compilation rejected React Native 0.81.6's
direct UIApplication.sharedApplication call in RCTScrollView.m line 313.
The original RCTUtils.h already exposes RCTSharedApplication(), documented
to return nil in an app extension. Its pinned implementation checks the main
bundle's .appex suffix before accessing the normal app singleton. The generated
overlay changes only that call site to the original helper. The normal app
continues to receive its original UIApplication instance from the same Pod.

Source ownership is preserved:

- The shared installed react-native package is read-only.
- The original package lock, package manifest, source file and original helper
  files must match their recorded SHA256 values.
- CocoaPods generates one verified source under Pods/MaktabahSystemSources and
  binds the original React-Core source build entry to it. All other original
  source and compiler settings remain in place.
- The native verification phase checks source, helper and output bytes and the
  exact source commit before compilation. A changed dependency requires an
  explicit reviewed manifest update; it is never patched by a broad regex.
- APPLICATION_EXTENSION_API_ONLY stays enabled. Shared Pod targets receive no
  extension-specific behavior flag that could change the main app.
- Every system host must declare an .appex product, matching the original
  helper's existing runtime extension check.

The compatibility manifest is native-extension-compatibility-v1.json. The
adjacent patch records the one original connection point for review; the
CocoaPods generator performs the same exact replacement without editing the
installed original file. Generated receipts bind input/output hashes and the
project source commit. They do not certify native execution.

The first failed build retained a real
Build/Products/Debug-iphoneos/MaktabahSystemIntents.appex directory and the
same .appex product reference in the actual CocoaPods-integrated Xcode project.
That verifies the generated wrapper suffix, not Bundle.main during a running
extension. Cold hosted execution remains a separate acceptance requirement.

Controls:
ruby Source/ChavrusaText/SystemIntegration/Background/Verification/test-system-extension-native-sources.rb

The controls reject altered input, ambiguous/missing connection points, wrong
output hashes and linked output destinations. Actual compiler and runtime
results must come from the real Xcode target.
