# Original Google sign-in compiler ownership

Owner: `source_audit`, isolated `codex/system-native-closure-20261130`.
This is an additive downstream compatibility seam; it does not modify the installed original package.

## Actual blocker

The strict R2 native build at `13d112557ee3ec14adbb859cb2a33749ab5d08a9` reached the original `RNGoogleSignin.mm`. GoogleSignIn 9.2.0 marks its interactive `signInWithPresentingViewController:hint:additionalScopes:completion:` and `addScopes:presentingViewController:completion:` methods unavailable in iOS application extensions. A runtime check cannot make those calls legal in an extension compiler target.

The ordinary application must retain the original interactive implementation. Extension API checks stay enabled. There is no selector invocation, warning suppression, substitute engine, or shared compile flag that disables the application's sign-in.

## Narrow composition

`Scripts/CI/system-extension-auth-pods.rb` checks the original npm lock, package metadata, all ten files in the package's iOS tree, and the original React Native autolinker's explicit dependency support. It then prepares a generated local Pod package with:

- The exact original package metadata.
- A hash-bound original podspec with an `Application` default subspec that explicitly owns the original source-file pattern, and a `SystemExtension` marker subspec.
- Byte-identical copies of the ten small, fully pinned original iOS files. CocoaPods does not traverse directory symlinks when discovering source files. After target generation, all compiler source entries bind back to the physical originals; generated header copies are verified before compilation. Original dependency files are never rewritten.

The application declares `RNGoogleSignin/Application` before the original autolinker. The pinned original autolinker explicitly skips a root dependency already declared by its caller. Each system host retains complete original Pod inheritance and additionally selects the `SystemExtension` marker.

The actual CocoaPods resolver must produce two distinct native static libraries. Admission rejects deduplication, wrong aggregate ownership, a changed application source binding, or missing extension API checking. The application product continues compiling the exact original `RNGoogleSignin.mm`. Only the system product compiles a generated copy whose two interactive method bodies reject through the package's existing `NULL_PRESENTER` promise error and message. Original silent sign-in, token refresh, current-user and other APIs remain unchanged.

The marker's compile definition identifies only the system variant. It does not conditionally change the shared React/Expo products.

## Provenance and verification

`native-extension-auth-v1.json` contains the exact source, podspec and whole iOS-tree identities. `original-native-auth-extension-v1.patch` is the human-readable transformation. Both affected outputs are checked against approved SHA256 values:

| Input | Original SHA256 | Generated SHA256 |
| --- | --- | --- |
| RNGoogleSignin.podspec | 50e4c8ec91bb448f4cb5d7dd291b0baea940607a5d3cb6230a96958cb9bb6493 | affe1c2a8655ad3e5773bde767d07a3b738f70aedb696cefa7ae7b7a64b4dbf3 |
| ios/RNGoogleSignin.mm | 1cf1c80767673cb506257c060e128aeb275bd194ca2b1b14ae6532bf220992de | f1fc2998984e9b034288882455f3dc3f3203c377dd76aa832d26d5e139233c73 |

After CocoaPods generation, the helper verifies each aggregate's selected wrapper target, each target's source membership and compiler mode, and distinct native product identities. It writes a source-commit-bound receipt under `Pods/MaktabahSystemSources/auth/receipt.json`. Both wrapper targets verify original and generated inputs before compilation.

Pod graph/source admission is not native compilation or runtime acceptance. Those results must be retained separately against the exact source commit; no successful app, cold extension or TestFlight result is claimed by this document.

## Generated project allocation

CocoaPods 1.17's target UUID stabilization preserves sequential IDs for non-target objects while resetting Xcodeproj's allocation bookkeeping. Additional post-install objects can exhaust the remaining pool and collide with existing IDs. The downstream native-source helper selects the original Xcodeproj collision-aware allocator for this one generated project instance. It does not modify either gem, renumber existing objects, or alter native API checking. The post-integrate check reopens the serialized Pods project; a parse failure or changed native-target set fails installation.

The bounded allocator regression uses actual CocoaPods/Xcodeproj objects, adds enough post-install references to cross the allocation pool boundary, saves the project, and reopens it. This validates project integrity, not application compilation or runtime behavior.
