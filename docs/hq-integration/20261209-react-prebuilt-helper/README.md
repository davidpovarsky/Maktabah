# Original prebuilt React helper dependency repair

The full original application input route at addc3826ea3087b3b31c01644bb746de52bb8baf failed in the native source overlay post-install hook with “Missing original helper product: React-Core”. CocoaPods 1.17 / Xcodeproj 1.28.1 represents the original React 0.88.1 core as an aggregate facade, which depends on the aggregate React-Core-prebuilt target and its original [CP] Copy XCFrameworks phase. The native-target-only lookup rejected that valid original representation.

The unchanged Vendor manifest declares React-Core and imports React/RCTUtils.h for the original AppAuth and GoogleSignIn overlays. Its public header directory is absent with this prebuilt cohort. Both genuine React.framework slices carry the exact original RCTUtils.h bytes bound by that manifest.

## Change

Only the host overlay helper changes production behavior. Resolve one exact native or aggregate helper target; reject self/duplicate/unsupported identities; require the original prebuilt facade/provider/dependency chain and copy phase. Verify original local specifications, both iOS slice headers against the existing supporting-file hash, and the original framework copy input. Preserve declared HEADER_SEARCH_PATHS and existing target settings while adding the effective original CocoaPods XCFramework intermediate FRAMEWORK_SEARCH_PATHS. Retain declarations, effective path and input proofs in the source-bound receipt and reverify them.

Vendor SHA-256 remains 725f0fb209ab9f5b55ab012e4a9360424d06d1d881a75553582acb1579ac696f. SDK pins, original transformations, extension API checks, other Pod hooks, release/admission guards and prepared roots remain unchanged.

## Actual controls

The controller copies the real failed Pods project and exact required inputs into two private projections. Official AppAuth/GoogleSignIn specification bytes come from the installed CocoaPods spec cache and are authenticated by the unchanged original admission checksums. INPUTS.json records all original paths and hashes; original inputs were reread unchanged afterward.

The unchanged addc helper reproduces the exact failure. The repaired helper passes 25 actual Xcodeproj graph controls: install/verify, idempotence, preservation of declared/effective/inherited paths, save/reopen, native helper representation, and rejection of missing, duplicate, self, unsupported or wrong helper/provider, changed chain, missing or changed copy phase, missing consumer dependency, missing search paths, altered slice headers, wrong provider identity/version and changed framework copy input. The original 10 transformation/filesystem controls also pass.

Job job_721b86cf171f ran 2026-12-09 13:26:06.999–13:26:21.904 UTC, exit 0. RESULT.json SHA-256 is bf374882909e8ce89d5c189d28bea502bc232f1c6f9d00e31f91a259245ed852. The copied graph and outputs are in copied-pod-graph-evidence.tar.gz; every member was read back after packaging.

Earlier harness attempts remain preserved: one assumed remote CocoaPods specs lived in Local Podspecs; one attempted Pod::Project.open instead of the supported Xcodeproj reader; one reached successful fixed install/reopen but its wrong-provider mutation left a dangling test dependency. The corrected final run passes all controls. FAILED-ATTEMPTS.json records actual jobs and errors; private failed projections remain intact.

## Scope and handoff

This establishes host source and real copied-graph component behavior. It does not establish app/extension compilation, real UI, Archive, signing or TestFlight acceptance. No framework binary was copied into the controls or rebuilt. BUILD owns the full original application route on the newly frozen source. Product owns six-metadata regeneration and the exact new test-file source delta.

Source: /Users/m1/builds/otz-react-helper-05536079/source, branch otz/react-prebuilt-helper-05536079, based on addc3826ea3087b3b31c01644bb746de52bb8baf.
