# Original background host Swift interop

The read-only `MaktabahSystemIntents` target uses Objective-C interop for its
original React/Expo host. Its C++ and Objective-C++ dependency implementations
continue compiling with their existing C++20 settings. Extension API checks remain
enabled.

## Source evidence

The application enabled Swift C++ interop in
`eb827a0463497d4565961363db1f23b3dc108218` for its original Hanlin C++ imports.
The R2 Intents source manifest has no Hanlin product or direct Swift C++ import.
Its package products are MaktabahBackgroundCore, OtzariaActionCore,
TorahInspectorCore, ZIPFoundation and libzstd.

The exact native build at `8ccc5337993e607216d99c910bbfdf3d8b080709` compiled
the original ExpoModulesCore and Expo Swift modules without
`-cxx-interoperability-mode`. Only MaktabahSystemIntents enabled that mode.
Its original headless entry uses ExpoReactNativeFactory, RCTAppDependencyProvider
and RCTRootViewFactory's Objective-C interfaces.

That diagnostic build compiled the complete original Pods graph and then failed
while Swift explicitly imported the C++ glog module. The original glog 0.3.5
logging header includes two headers inside namespace google; the generated
inferred submodule import is incompatible with that inclusion context.

## Narrow composition

The target manifest's `swiftObjCInteropMode` is explicit for Intents.
The generator accepts only `objc` and `objcxx`; targets without this setting
retain their previous `objcxx` behavior. The existing application configuration,
original glog headers/module map and all compiler/API diagnostics are unchanged.

A target whose Swift source later imports a C++ interface must qualify that
requirement and its original module composition explicitly. This change makes
no claim that every future system target can use the same interop mode.

## Validation boundary

Project generation records membership and configuration only. Actual native
compilation of the corrected source is required; the earlier 8ccc build is a
failed diagnostic and is not release or runtime acceptance.

The retained diagnostic is at
`/Users/m1/builds/otzaria-system-integration-20261130/verification/r2-native-closure/native-intents-8ccc53379-attempt1.json`;
the raw log SHA-256 is
`681f63cf5262a7ddf63ca424d61f726a6dc016fc944154447ed812684821ab4f`.
