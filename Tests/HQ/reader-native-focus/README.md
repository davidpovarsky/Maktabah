# Native reader focus controls

These focused Apple tests execute the original reader focus, annotation-scroll,
drag delegate and TextKit range-layout methods against a real `UIWindow`,
`UITextView`, `NSTextStorage` and `NSTextLayoutManager` on an iOS simulator.
The observer subclass records focus requests and always calls the exact
production implementation; native scrolling and geometry are not doubled.
Assertions observe actual native content offsets and retained object identities.
The text view uses UIKit's own TextKit graph, matching the original reader's
default native initializer. Geometry and native initial focus are prerequisites;
the test waits for observed scrolling for at most two seconds.

Reader/provider models, source-to-display range mapping, chrome reporting and
popup presentation are explicit boundary doubles. Drag arbitration invokes the
real production delegate callback and changes the native scroll offset; it is
not a HID gesture test. The wrapper shell is a test adapter, not the full
SwiftUI `UIViewRepresentable` host. No full-app, live-engine, VoiceOver, physical
device, two-window, Native116 or Study22 acceptance follows from this package.

## Prepare from the exact source under test

From the repository root:

```sh
python3 Tests/HQ/reader-native-focus/prepare.py \
  --wrapper Source/UI/iOS/Wrappers/iOSIbarotTextView.swift \
  --text-storage Source/Core/TextProcessing/TextStorage.swift \
  --tests Tests/HQ/reader-native-focus/ReaderNativeFocusTests.swift \
  --output /tmp/otzaria-reader-native-focus
```

Run Xcode from the generated package directory with an owned available iPad
simulator and task-specific DerivedData/result paths:

```sh
xcodebuild -scheme OtzariaReaderNativeFocus \
  -destination 'platform=iOS Simulator,id=YOUR_OWNED_SIMULATOR_UUID' \
  -derivedDataPath /tmp/otzaria-reader-native-derived \
  -resultBundlePath /tmp/otzaria-reader-native.xcresult \
  -parallel-testing-enabled NO -collect-test-diagnostics never \
  test CODE_SIGNING_ALLOWED=NO
```

The generator retains full source inputs and hashes each exact extracted region
and generated file in `SOURCE-MANIFEST.json`. It does not alter any production
method body. Recheck these hashes after the run and inspect the actual XCTest
counts and failures from the result bundle before reporting success.

## Behavior covered

- The initial focus scrolls the long native document; completed focus does not
  replay after a reported user drag or unrelated render updates.
- Hebrew RTL and English LTR views scroll and accept a newly selected range.
- A queued focus cannot scroll a replacement native document.
- Detached views retain an unconsumed focus until attached to a real window.
- Persistent annotation targets do not replay on ordinary refreshes.
- Out-of-bounds annotation ranges never reach UIKit's scrolling API.

For a baseline reproduction, select only
`ReaderNativeFocusTests/testNativeViewportSurvivesRepeatedUpdatesAfterManualDrag`
against the original wrapper. Do not run the intentionally unsafe original
out-of-bounds annotation implementation merely to obtain a crash.

The actual full-app acceptance must additionally use the existing original
viewport observation, real provider/fixture admission, real selection and HID
gesture, appearance/sidebar/resize flows, and all required accessibility and
window gates. Existing guards and original acceptance suites are unchanged.

## Observed execution and open native gate

The 2026-12-03 iPad Air 11-inch (M3), iOS 27.0, Xcode 27 execution used
the original wrapper at `1642d47a25b9ea34d6743b71fad3f046654dcbc4` and
the focus fix at `50d66d39647ec4aec9c57a035359f12d1ab926cd`.

- The baseline replay case issued three scroll requests instead of one.
- The candidate's six cases compiled and executed. Two passed: rejecting an
  invalid annotation range, and rejecting queued focus for replaced content.
- Four candidate cases failed, with five failed assertions, because the
  initial native focus left `contentOffset.y` at zero. The same initial-focus
  prerequisite failed on the baseline. The candidate's request counts,
  retained native object identities and manually changed offset assertions
  passed, but these do not establish focus scrolling or viewport acceptance.
- The recorded geometry showed a foreground window, enabled native scrolling,
  real TextKit 2, a 6,390-point document, and a target caret at 3,816 points.
  A default UIKit-owned TextKit graph and bounded animation settling did not
  resolve the failed initial-focus prerequisite.

An independent probe then used a plain, unmodified `UITextView` in the same
window and document. `scrollRangeToVisible` left the offset at zero, while
`scrollRectToVisible` for its measured first text rectangle moved the offset to
3,423.5. The diagnostic's range assertion remains an intentional reproduction
of the observed native API behavior; it is not included in the generated suite.

The production `scrollReaderRangeToVisible` helper now validates the source
range, asks TextKit 2 for the requested text geometry, and uses UIKit's native
rectangle scrolling. It retains native range scrolling for unsupported
geometry or TextKit 1. Empty ranges use the actual caret rectangle; invalid
bounds are rejected without overflowing the end offset. Annotation, search and
segment focus share this helper. Focus identity and manual-drag guards remain
unchanged.

The four previously failing cases then passed with their original viewport
assertions unchanged. One additional native case passed for empty-range caret
navigation, end-of-document caret navigation and invalid bounds. Xcode and its
valid result bundle report **5 passed, 0 failed, 0 skipped**, exit 0. The two
earlier negative guard cases were not repeated; their test bodies and the
production rejection paths are unchanged. The portable focus suite also
compiled and passed all 30 controls with its native-helper seam explicitly
doubled; those controls do not establish native geometry.

The executed helper/method regions match the fix applied to upstream
`6042034a4443e05d7f423dbecef5db9bc80b38ff`. Its exact wrapper postimage SHA-256 is
`103356f6e8182281a7cec4ff90a46c891c5f21f271d8af14b353b36c90c461f5`.
The retained test input has one additional terminal newline; the complete
compiled method regions are byte-identical. Keep this distinction when
matching full-file evidence.

The original full-reader acceptance still requires an admitted application,
real provider data, HID gestures, accessibility and window gates. This component
result does not grant full-app viewport, RTL/LTR focus, annotation navigation,
Native116 or Study22 credit. Do not remove the offset assertions or substitute
request counts.
