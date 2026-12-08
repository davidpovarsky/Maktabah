# Original Expo Pod projection

This downstream helper preserves the existing native binary owners while the Sefaria host uses the same original Expo 58 cohort as Hanlin. The current original Sefaria autolink resolves ExpoModulesCore, ExpoModulesWorklets and ExpoModulesJSI; ExpoBrownfield remains an SDK-only product. A Brownfield Pod is supported only if actually present, and is never added by this helper.

The helper makes two narrow projections. Binary-only Expo Pod wrapper targets receive their own fully resolved Release preprocessor definitions, so the unmodified Expo flavor-selection script selects the true Release dependency even when the app and native tests compile as Debug. The PodTarget configuration Hash and all source/application/test settings remain unchanged. Before applying a selector it rejects any actual implementation source beyond the original generated CocoaPods dummy.

Only the original CocoaPods embed-script and input/output-list generators receive a detached aggregate projection omitting frameworks already owned by the authenticated original SDK embed phase. The original aggregate maps remain intact for linking, module/header search, target dependencies, Copy XCFrameworks, resources and all four extension hosts. The complete SDK owns seven dynamic framework names; CocoaPods delegates only those actually present in its own graph.

Admission is still required. The helper is not activated by this commit and its low-level proof parameter is not an SDK verifier. The final Podfile/dispatcher integration must first authenticate the original SDK route and full normalized catalog inventory, then register that verified owner before the original generators run. A boolean or an arbitrary JSON record cannot substitute for the original SDK admission. The normalized catalog, not raw factory tarballs that predate interface/signature normalization, is the final byte authority. No current consumer, native binary or generated project was changed by these controls.

## Focused validation

The committed control runner executes the installed original CocoaPods 1.17.0, Xcodeproj 1.28.1 and Expo generator APIs. Thirteen controls cover inherited DEBUG=1, genuine Release dependency selection, unchanged Debug app/tests/source targets, original configuration Hash preservation, unexpected implementation refusal, complete ownership refusal, original script generation, matching input/output generation and intact linking maps. The original Expo switch script itself executes before and after projection.

A separate real Xcode 27.2 -showBuildSettings call on the generated control project confirms the effective Debug settings: only the binary wrappers use their original Release definitions; the app, native tests and unrelated source Pod retain DEBUG=1. This is configuration/generator evidence, not native compilation or SDK acceptance. Exact receipts are retained alongside this document.
