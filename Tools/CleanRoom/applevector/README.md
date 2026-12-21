# Native Apple E5 query encoder

The Swift API opens the pinned multilingual-e5-small FP32 ONNX weights and tokenizer JSON, verifies their SHA-256 digests, and runs local inference. Its native dependencies are the Hugging Face Rust tokenizer library 0.22.1 and ONNX Runtime 1.23.2. SQLite, Foundation and CryptoKit come from the Apple SDK. Dependencies and build products live outside the main project.

```swift
let encoder = try E5QueryEncoder(assets: modelDirectory)
let index = try E5DocumentIndex(database: gpuSQLite, sha256: trustedIndexDigest)
let hits = try index.search("מתי קוראים קריאת שמע בערב", encoder: encoder)
```

Supply plain text. The encoder removes Hebrew combining marks, adds the E5 query prefix, uses the model's actual normalization and special-token rules, and truncates at 512 tokens. A single unpadded input uses an all-ones attention mask. Masked mean pooling and L2 normalization yield 384 float coordinates. The SQLite search scores every per-row int8 vector by cosine and resolves exact ties by ascending document ID. The digest and manifest bind the index to the document recipe and model revision. Reuse both handles for subsequent queries.

## Dependencies and test

Use Rust 1.89.0 with the checked-in Cargo.lock. For macOS extract the official ARM64 ONNX Runtime 1.23.2 archive (SHA-256 `b4d513ab2b26f088c66891dbbc1408166708773d7cc4163de7bdca0e9bbb7856`). Set ORT_ROOT to the extracted directory and APPLE_VECTOR_BUILD to an isolated build directory. The test expects model.onnx and tokenizer.json from revision `614241f622f53c4eeff9890bdc4f31cfecc418b3` in ASSETS. The trusted batch03 SQLite digest is `dd2740f0db44b1b38e3904b121df2d573356e1d154afb17b1bc96df8f7f095b6`. [Model files](https://huggingface.co/intfloat/multilingual-e5-small/tree/614241f622f53c4eeff9890bdc4f31cfecc418b3/onnx) · [Runtime release](https://github.com/microsoft/onnxruntime/releases/tag/v1.23.2)

```sh
Tests/CleanRoomSwift/vector/run.sh "$ASSETS" "$GPU_DB" "$GPU_SHA" \
    --test Tests/CleanRoomSwift/vector/reference.json
```

The fixture comes from Python FP32 ONNX execution and a separate NumPy cosine scan of all 96,726 SQLite documents. Tests compare token IDs, every embedding coordinate, the five ordered work/edition/reference tuples and their scores. Three queries also compare directly to the original query vectors saved by the T4 run. Cases cover pointed Hebrew, emoji, special tokens, long-input truncation and blank-input rejection. The macOS M4 run matched all cases (maximum coordinate error 5.97×10⁻⁸); measured embedding plus full-index scanning took 122–154 ms for short queries and 1.01 s for the 512-token input. The evidence file is Tests/CleanRoomSwift/vector/mac-result.json. This harness is independent of the production app.

## iOS Simulator

Install the Rust standard library target `aarch64-apple-ios-sim`. For ONNX Runtime 1.23.2 the official Microsoft.ML.OnnxRuntime NuGet archive contains `runtimes/ios/native/onnxruntime.xcframework.zip`. Validate the NuGet package against the catalogue's SHA-512 (base64 `sVAnmG5xfi4JW7YU70jY6z4kSWaCt39tnyRHnqy7QlLIHA4RZ+mBBnzKUKAjhJYyTyPDPy92Wui7MY/kFgs2mA==`) before extracting. ORT_XCFRAMEWORK points to the extracted XCFramework directory. The macOS dylib and simulator static framework have different platform targets. [Microsoft package catalogue entry](https://api.nuget.org/v3/catalog0/data/2025.10.25.04.09.18/microsoft.ml.onnxruntime.1.23.2.json)

Set SIMULATOR_SET to an isolated CoreSimulator device set and SIMULATOR_UDID to a simulator owned for the test. Use absolute fixture and asset paths. The code runs as a command-line test with the iOS Simulator SDK. VECTOR_SIM_STANDALONE=1 invokes CoreSimulator's standalone spawn mode, which uses the target runtime with no connection to simulated system services.

```sh
Tests/CleanRoomSwift/vector/run-simulator.sh "$ASSETS" "$GPU_DB" "$GPU_SHA" \
    --test "$PWD/Tests/CleanRoomSwift/vector/reference.json"
```

The separate arm64 simulator executable identified its target as IOSSIMULATOR, minimum iOS 16.0, SDK 27.0. In standalone mode on the isolated iOS 27.0 iPhone 17 Pro runtime all six cases passed. Short-query embedding plus search took 77–144 ms and the 512-token case took 1.11 s. The run reads verified fixture files directly. It does not exercise an installed app's sandbox, UI, or physical-device performance.

The ordinary booted simulator session subsequently passed all six cases and all 30 ordered references and scores. That run measured 333–733 ms for short inputs and 5.31 s for the 512-token case on the shared M4 runner. The first ordinary launch had stalled at the CoreSimulator launch service and was interrupted; its subsequent run exited successfully. The two simulator receipts are Tests/CleanRoomSwift/vector/sim-regular.json and sim-standalone.json. The isolated simulator was shut down and deleted after evidence capture.

## Embedded provider integration

Use EmbeddedSemanticProvider.swift **in the app target**. Its protocol and DTOs resolve in the app module. Build AppleVector.swift and SemanticLibrary.swift **in the separate MaktabahVector module** using build-module.sh. The separate module imports the C bridge from the bridge/ directory. No app or CI configuration is changed by the script.

The embedded semantic routing branch calls the registration with the installed semantic bundle directory. Missing local files or a build without MaktabahVector produce LibraryBackendError.unavailableOffline. A changed generation produces staleRequest. A corrupt projection, digest, or index produces corruptData. Keep ordinary text modes on the existing archive engine. The native semantic provider performs no network fallback.

```swift
let folder = try SefariaEmbeddedSharedStorage.searchDirectory()
    .appendingPathComponent("semantic", isDirectory: true)
let provider = try EmbeddedSemanticRegistration.make(directory: folder)
return try await provider.search(request)
```

Install each semantic generation atomically as one directory from a trusted build. The five fixed filenames are semantic-config.json, e5-fp16.sqlite, semantic-content.sqlite, tokenizer.json and model.onnx. The config binds the two database digests; trust in the config comes from the enclosing installation process. The projection builder verifies every segment payload against admitted edition evidence, matches it to GPU and archive revisions, and joins by work ID, edition ID and complete canonical reference. It preserves the archive's actual title, version, language and category path. Snippets use up to 320 characters of visible staging text. Category filters use exact or slash-delimited parent paths and combine with exact work scopes. Canonical sort uses edition order and source ordinal; chronological requests follow the existing offline canonical fallback. Semantic totals count all eligible vector-bearing passages.

```sh
python3 Tools/CleanRoom/applevector/bundle.py "$STAGE" "$ORIGINAL_ZIP" "$GPU_DB" \
    "$FP32_ONNX" "$TOKENIZER_JSON" "$NEW_DIRECTORY" "$GPU_SHA"
```

Use APPLE_VECTOR_PLATFORM=macosx, iphonesimulator, or iphoneos with build-module.sh. For iOS set ORT_XCFRAMEWORK and supply the matching Rust target from the previous section (aarch64-apple-ios for devices). Add the output module directory and the bridge header/module-map directory to the app Swift import search paths. Link libMaktabahVector.a, the matching libmaktabah_query_tokenizer.a, ONNX Runtime for the same SDK and architecture, libc++, Foundation, SQLite3, CoreML and Accelerate. Simulator and device builds use separate Rust, ONNX and Swift module slices. The macOS build uses the dylib and its runpath. The checked-in harness builds with the module enabled and disabled against the app's actual LibrarySearchProviding and library types.

```sh
LIBRARY_SOURCE_ROOT="$FULL_APP_CHECKOUT" Tests/CleanRoomSwift/vector/check-provider.sh \
    "$INSTALLED_SEMANTIC_DIRECTORY" "$ORIGINAL_ZIP"
```

Registration holds one revision-keyed actor and lazily opens its native handles. The actor reuses its most recent query's 96,726 scores across pages. The real batch03 index projected with batch06/original.zip produced semantic-content.sqlite with SHA-256 `64bc4a9b04d262dfc17b515ea16e65bee6863b56946e6d658c4a44b3497779b7`. The first creation-query hit was Genesis 1:1; the test independently read that verse from the original ZIP and compared its text to the returned snippet. The Genesis work scope contained 1,533 passages.

The Mac routing harness invokes SefariaEmbeddedSearchAdapter.shared with the production SefariaHybridSearchStore and a fresh defaults home. It sets Sefaria.localSearch.v1 to semantic. Only the library directory and the remote runtime/JS bridge are test boundaries. The semantic route returned the independently checked Genesis 1:1 snippet, continued to page two, and rejected a stale preference. The build without the optional module returned unavailableOffline. With LIBRARY_SOURCE_ROOT and CLEANROOM_APP_DEPS pointing at the complete app source and its built ZIPFoundation/MaktabahBackgroundCore modules, run Tests/CleanRoomSwift/vector/check-routing.sh with the same bundle and archive arguments as check-provider.sh.

The picker probe at revision 456f1433ab224da902926d6ad468e9926fc5bf35 typechecks the actual optional picker row twice with the iOS Simulator SDK, and exercises the embedded-backend/search-capability predicate from GlobalSearchSessionPresentation.swift. Its command is Tests/CleanRoomSwift/vector/check-picker.sh. This covers the optional compilation gate and capability predicate; a full app build, user-driven picker interaction, device signing and distribution require separate integration. The Mac receipt is Tests/CleanRoomSwift/vector/provider-receipt.txt.

## Opt-in linking in Xcode

MaktabahVector.xcconfig supplies ARM64 iOS import and linker settings. Use MaktabahVector-Debug.xcconfig and MaktabahVector-Release.xcconfig as the main Maktabah-iOS target's configuration-specific base files. Each wrapper first includes CocoaPods' matching generated app configuration, then the common vector settings. The default value of MAKTABAH_VECTOR_ENABLED is NO. Set it to YES and point MAKTABAH_VECTOR_SDK_ROOT at the staged SDK root to opt in. The base configuration preserves inherited flags. Extensions opt in independently when their target configurations include this file.

Prepare each SDK slice using the same Xcode toolchain as the app. For reproducible dependency selection use the checked-in Cargo.lock and the Microsoft XCFramework checksum recorded above. Each slice has a Swift module, the private native header/module map, and one static library containing the Swift provider engine, C++ bridge, Rust tokenizer and the ARM64 slice of ONNX Runtime. No runtime framework embedding or signing step is needed for these static archives.

```sh
export APPLE_VECTOR_BUILD="$BUILD_PRIVATE"
export MAKTABAH_VECTOR_SDK_ROOT="$OUTPUT_SDK"
export ORT_XCFRAMEWORK="$VERIFIED_RUNTIME/onnxruntime.xcframework"
APPLE_VECTOR_PLATFORM=iphonesimulator Tools/CleanRoom/applevector/stage-sdk.sh
APPLE_VECTOR_PLATFORM=iphoneos Tools/CleanRoom/applevector/stage-sdk.sh
```

Use a fresh SDK root when regenerating existing slices. Each slice's SHA256SUMS and toolchain.txt record its outputs. The 600 MB corpus/model bundle is a separate on-device installation under the embedded library's semantic directory. The static SDK contains only code and headers.

For the isolated unsigned Xcode integration test, set LIBRARY_SOURCE_ROOT, ZIPFOUNDATION_CHECKOUT, MAKTABAH_VECTOR_SDK_ROOT, SEMANTIC_BUNDLE, SIMULATOR_SET, SIMULATOR_UDID and XCODE_VECTOR_WORK. Run Tests/CleanRoomSwift/vector/xcode/run.sh. It builds an iOS SwiftUI app using the production Sefaria sources, adapter, router and library models, installs into the nominated simulator, copies the data into its application container, selects the semantic preference and checks both optional link configurations.

### Unsigned production workspace on the Apple runner

Use a disposable complete checkout with the pinned HanlinSDK, NotebookEditorSDK and SefariaMobile/Upstream submodules, their admitted native artifacts, and the workspace's resolved SwiftPM packages. The normal application preparation uses Scripts/CI/prepare-normal-ios-workspace.py. Its CocoaPods setup and native receipts are required by the app and its extensions. A bare project build omits those dependencies. The checked production workspace had 139 declared dependencies and 149 installed pods.

The tested Hanlin ExpoUI and ExpoAsset simulator modules contain Swift 6.4.2 binaries built against iPhoneSimulator27.2.sdk. Select Xcode 27.2 for both the app and the staged vector SDK. Set APP_ROOT to the prepared checkout, VECTOR_SDK to the matching staged vector SDK root, SOURCE_PACKAGES to its SwiftPM cache, and NATIVE_RECEIPT to the original Expo Pod admission for this exact checkout. Paths below are absolute. This build uses the admitted Release simulator configuration.

```bash
export DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer
cd "$APP_ROOT"
DD="$APP_ROOT/build/VectorDerived27-2"
PROJECTION="$APP_ROOT/build/vector-release-react-headers"
mkdir -p "$DD/Build/Products/Release-iphonesimulator/include"
python3 Scripts/CI/react_header_projection.py \
    --root "$APP_ROOT" --receipt "$NATIVE_RECEIPT" \
    --receipt-sha256 "$(shasum -a 256 "$NATIVE_RECEIPT" | cut -d' ' -f1)" \
    --products-include "$DD/Build/Products/Release-iphonesimulator/include" \
    --out "$PROJECTION"

# Run only in the disposable generated workspace after pod install.
ruby Tools/CleanRoom/applevector/prepare-scratch-react-alias.rb "$APP_ROOT" "$PROJECTION"

xcodebuild -workspace Maktabah.xcworkspace -scheme Maktabah-iOS \
    -configuration Release -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath "$DD" -clonedSourcePackagesDirPath "$SOURCE_PACKAGES" \
    -skipPackageUpdates -onlyUsePackageVersionsFromResolvedFile \
    -xcconfig "$PROJECTION/ReactHeaderProjection.xcconfig" -jobs 4 \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO \
    COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf \
    RCT_NO_LAUNCH_PACKAGER=1 SKIP_BUNDLING=1 FAIL_ON_MISSING_BUNDLE=1 \
    PROJECT_ROOT="$APP_ROOT/Vendor/SefariaMobile/Upstream" \
    NODE_PATH="$APP_ROOT/Vendor/SefariaMobile/Upstream/node_modules" \
    MAKTABAH_VECTOR_ENABLED=YES MAKTABAH_VECTOR_SDK_ROOT="$VECTOR_SDK" build
```

Xcode can spell a private temporary workspace as /tmp while the authenticated React header projection uses /private/tmp. The helper adds a second spelling for each affected virtual path. Both spellings reference the same authenticated header. It updates Release C flags in the generated project only for targets compiling ChavrusaSefariaBridgeModule.m, keeps strict module diagnostics, and leaves the original projection receipt valid. On a normal checkout without that alias it makes no changes. The CocoaPods Ruby environment supplies the xcodeproj gem.
