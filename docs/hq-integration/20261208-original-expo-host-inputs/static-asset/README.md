# Original static ExpoAsset ownership

The native Hanlin producer registers ExpoAsset.AssetModule and ExpoUI in HanlinExpoRuntime. HanlinApplication links that original static closure into AnytypeOriginalEditor. The host's generated ExpoModulesProvider also imports ExpoAsset. Linking a second static Asset implementation into the main app would therefore duplicate the same Swift module.

The host input preparer now consumes the original normalized Asset XCFramework through Expo's existing local precompiled archive route. The original podspec metadata, dependency on ExpoModulesCore, prepare command and configuration-switch script remain authoritative. CocoaPods verifies the full normalized framework inventory, the absence of another source implementation and the actual static XCFramework classification. ExpoUI remains owned by the original SDK; it is not an installed host npm module.

The existing shared-runtime projection has a new, bounded Asset branch. Before any projection, the original SDK admission must pass, all seven shared dynamic frameworks and both static UI/Asset frameworks must equal the complete selected normalized slices, and the real AnytypeOriginalEditor binary must define every public Asset Swift symbol observed in the genuine static archive. Private extern definitions are excluded from that public ABI comparison. The original archive has 13 public definitions for arm64 on both device and simulator, including the AssetModule metadata accessor.

Only after those checks, the main application's generated CocoaPods configuration removes its single explicit ExpoAsset framework link and adds the Swift frontend's exact selective framework-autolink suppression. Every other linker token and Swift option is retained. The existing byte-exact inverse covers the entire bounded replacement. Extension processes retain their own original static consumption. The seven dynamic framework embedding owners and all original Firebase/shared-source predicates are unchanged.

The existing final app image scanner additionally requires every Asset public definition in AnytypeOriginalEditor and rejects an Asset Swift implementation in the app or another embedded image. The post-UI reuse path binds the exact same owner proof and unchanged image closure.

## Verified controls

- 14 focused ownership, malformed-input and full inverse controls passed.
- All 24 existing shared-runtime controls passed unchanged.
- 14 actual CocoaPods 1.17 / Xcodeproj 1.28 generator controls passed, including the optional Asset Release wrapper and unchanged required original three.
- The actual original Expo resolver, podspec transformation, CocoaPods downloader and prepare command selected the authenticated producer Asset archive. Every one of its 25 files survived unchanged. CocoaPods classified it as static; the new pre-install contract passed and rejected a changed inventory.
- A real Xcode 27.2 Swift frontend control removed only the selected Foundation framework autolink command and retained all other 25 linker options. It proves the precise selective compiler option used here without rebuilding any product component.
- The producer qualification, both genuine native symbol inventories, original input paths and source hashes are recorded in the copied evidence.

The first Ruby generator dispatch omitted its required root/output arguments and did not execute a control. Its failed log and receipt are retained. The corrected invocation passed. The 14 Python ownership and 24 existing controls from that same first run were already successful; their exact tested source hashes remain unchanged and those runs were reused.

## Scope and next execution

These are source, original-tooling and genuine-input controls. No SDK owner binary, full host pod installation, app archive or runtime acceptance is claimed by this packet.

After this commit is integrated into the release candidate and the actual new SDK admissions exist, regenerate original_expo_pod_inputs.py into the candidate's .build/ci/original-expo-pods directory using the canonical published fifteen-artifact catalog, all twenty assets and physically installed Hanlin source. The recipe remains the existing one documented in the parent original Expo host-input packet. The generated receipt is bound to that exact application HEAD and original SDK admission. A receipt made before integration must not be reused.

Run the existing Podfile/host preparation and native application path. The new owner predicates must pass on the real SDK and the final app; they cannot be replaced by these control fixtures. Keep the original Release/Debug meanings, manufacturer helper authority and exact catalog-vs-publication source distinction.
