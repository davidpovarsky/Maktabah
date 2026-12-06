# Original glog namespace-module repair

## Outcome and exact scope

The actual full app HQ09 build stopped at 21:31:50 UTC on 6 December 2026, before UI execution. Its log contains three error lines, all from the glog PCM import: logging.h includes log_severity.h inside namespace google, but CocoaPods inferred a separate submodule. The earlier 20-module redefinition cascade did not recur.

The narrow repair uses the existing CocoaPods 1.17 ModuleMap::Header.textual field for exactly log_severity.h and vlog_is_on.h. Both are deliberately included within namespace google by the unchanged original logging.h. The Podfile loads this scoped generator extension before original Pods generation. No dependency header, CocoaPods installation, generated map, compiler warning policy, C++ interoperability mode, or acceptance gate is edited or disabled.

The guard checks the original glog 0.3.5 Git/tag, static module/header/source-file declarations, all five public header names and complete bytes, canonical paths, and both actual React Native producers. Other Pods use the unchanged generator. The complete original umbrella, exports and inferred submodules remain. The new helper is declared in both prepared-source PRODUCERS and authoritative LOCAL_RELEASE_INPUTS.

## Executed evidence

- 23/23 focused original CocoaPods generator and rejection controls pass. They check exact two-line map delta, all original exports, unaffected other Pods, idempotence, wrong pins/context, five changed headers, missing/extra/aliased headers and changed producers.
- The exact failing Xcode 27.2 Swift frontend PCM command succeeds in 1.0548 seconds, with empty stderr. Only the input root/map and output are relocated to isolated byte-identical inputs; the two textual declarations are the sole map delta. Output glog.pcm is 1,549,568 bytes, SHA256 ac1c9d27e1c53cd1f0527cb69db4b8152ea67823aaa44cd7a6bcd682d070012d.
- A dependent module using the same original Swift PCM driver passes the original google severity namespace, InitGoogleLogging, SetVLOGLevel, LOG and VLOG API assertions in 0.2682 seconds, with empty stderr. Its PCM is 76,960 bytes, SHA256 efbbe26bc998581b7077b3febd620b1e76156e770f9f2cadfa87c71d67a4efe3.
- One new prepared-source identity control passes: positive capture/verification, changed-helper rejection, missing-helper rejection, and membership in both authoritative input lists. No unchanged prepared-source, Expo, Clang or full app suite was replayed.
- Final RESULT SHA256 8749438c571d2e6976a0f8471712d0389dee96a19a64891464076cb9c401c3f4, finished 21:51:16 UTC. Lease affb74ca565ff31778192cc6 closed, child null, estimate zero.

This is a focused generator/import proof. It does not grant full app, link-time single-implementation ownership, UI, Study22, release, signing, or TestFlight acceptance. The original complete gates remain required on the next combined frozen source.

## Preserved unsuccessful attempts

1. native01 stopped before generator/compiler because the isolated sparse worktree lacked its tracked Podfile. Continuation materialized only the exact original blob, SHA256 46233d34117a2197c7aaa1e5ca3d702b7f3b80af51b6e4d39be3948a6e5bffb4.
2. native02 passed all 23 generator controls and the actual glog PCM command. An additional probe invoked Clang directly against the Swift-generated PCM and correctly failed the PCH configuration compatibility check. No compatibility check was suppressed.
3. native03 stopped before the new test assertions or native probe because the sparse worktree lacked the exact original Expo fixture. Continuation materialized its unchanged tracked bytes, SHA256 fc5f3a36ce99a4b0894162794cdc4c65da51e283824acd3c6749f8a14b0a0c11.
4. native04 reused the successful 23 controls and glog PCM, ran only the new identity control and corrected same-driver namespace probe, and passed.

All attempts, commands, source bindings, stdout/stderr, admissions, leases and operational scripts are retained. The failed raw full app result and log are saved losslessly; compressed files have original/published byte and SHA256 bindings.

## Ownership and continuation

Consumer remains cfd745723ca6ed532b6c7b39e01c34c922bb42e1 (product 7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f) at /Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk15-published-consumer. Original build/DerivedData stays at its canonical inode 29752340. No consumer source, generated map or warm compiler cache was changed by these focused runs.

Root will review and integrate this six-file repair with accepted next-product source 18dc77317e7b40f8ffdbc53cf20658907390cd9b, then provide a new explicit freeze for original source preparation and fresh full app gates. The cfd build failure or focused proof must not be relabelled as acceptance of the new source. Full UI/observer/source-pack work must bind to that final source.

## Primary references

- Clang module-map textual-header semantics: https://clang.llvm.org/docs/Modules.html#header-declaration
- Actual installed CocoaPods producer: /opt/homebrew/lib/ruby/gems/3.3.0/gems/cocoapods-1.17.0/lib/cocoapods/generator/module_map.rb
- Actual original React Native glog podspec and ios-configure-glog.sh are preserved in raw/native02/source-inputs.
