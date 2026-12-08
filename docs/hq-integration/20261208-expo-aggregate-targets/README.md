# Original CocoaPods aggregate binary targets

The actual original installation at source e7441fbebbcd67b55ee51d3ef0ca0a5a1d924d2f passed current source, installed Hanlin, SDK admission and complete native input inventory checks, then stopped during the release-flavor projection. CocoaPods 1.17 generated ExpoAsset, ExpoModulesCore, ExpoModulesJSI and ExpoModulesWorklets as PBXAggregateTarget because each original vendored target has no source implementation. The existing lookup searched only native_targets.

The change accepts CocoaPods' original aggregate product only when should_build? is false and no Sources phase is present. It keeps the existing native wrapper dummy-source checks, every original source/artifact check, and the actual Release definitions used by Expo's original configuration-switch scripts. It also includes unrelated aggregates in the unchanged-configuration check. No wrapper, native implementation, SDK payload, Pod declaration or embed ownership was replaced.

CONTROLS.json records 22 passing original generator and actual-project controls. The generated installation was opened in memory and never saved. All original script phases, dependencies and target structure remained identical; unrelated target and project configurations remained identical. Both a compilable aggregate and a source-bearing aggregate were rejected. Xcodeproj's own Sources-phase type guard also rejected the malformed object. Original native-wrapper and embedding controls remain passing.

The first controls01 attempt exercised the upstream Xcodeproj type guard before reaching the deliberate fault injection. Its raw failure is retained at /Users/m1/builds/otz-host-current-492f9042-evidence/asset-aggregate-recovery01/controls01.stderr. controls02 explicitly records both guards. This is component verification; the real pod-install retry and full application build are still required.

Original failed project SHA256: 5d4c303daa0597183a98ed439d88ed7b49f0057008a6f1abed49c60b852784a9.
Production helper SHA256: dcf18409dba2adb67e09c0b551fdaba08e8f4068304b7fb05e4dcaed33be4052.
The genuine SDK framework bytes, sparse installation proof b3116d574ad6344fae391006c625f847a088c512a613b14219be8510f6020085, original failed installation and every source-bound receipt remain untouched.
