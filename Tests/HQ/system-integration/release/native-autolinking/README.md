# Original React Native paths for the Maktabah host

The original Sefaria CLI reports its upstream `ios` directory as the iOS project root. CocoaPods then derives paths such as `../node_modules/react-native-config`. When that output is consumed by Maktabah's Podfile, those paths resolve outside the app workspace. The existing source and generated privacy audit correctly rejected this preparation.

The downstream adapter executes the original CLI and changes exactly `project.ios.sourceDir` to the actual Maktabah CocoaPods project. All other configuration fields, including the complete dependency graph, remain unchanged. The Podfile contains only the adapter entry point. No Swift, UI, engine, upstream npm source or dependency pin changes are included.

## Actual validation

The retained proof was produced on the Mac against R1 product source at `2c0716053186631582226932d81a9e6fcdff42d4` using the real installed original CLI and original React Native `list_native_modules!` CocoaPods function. It is bound to candidate helper SHA-256 `9161e44709776f7af21a739fdb4cc635675efe10870d6b03a39138e8411cf9ba`.

- The original CLI returned 28 dependencies. The full parsed output before and after was identical except for `project.ios.sourceDir`.
- The original CocoaPods autolinking function selected 26 iOS packages. Every generated relative path resolved to the same original physical podspec and stayed inside the host workspace. Exact paths and podspec hashes are recorded in the proof.
- The validation restored the original generated autolinking JSON after observation. It did not change the immutable R1 or R2 stage's source.
- Node syntax validation passed on Windows.

This checkpoint proves configuration preservation and actual original autolinking path resolution. A complete Pod install with the adopted adapter, the unchanged source/privacy audit, the app compiler and all native runtime acceptance remain required. No SDK, app, UI or release acceptance is inferred.

Raw original/adapted CLI output and the original Ruby output remain in the owned Mac R1 `build/system-r1-autolinking` evidence directory.
