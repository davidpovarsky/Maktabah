# Existing Mac toolchain readiness for the original 27B52 producer

Read-only observations on 2026-12-03 between 21:23 and 21:26 UTC found an already installed matching Xcode on Mac2. No download, installation, global developer-directory change, compile, simulator launch or test was performed. Native producer/catalog ownership remains with the original producer.

## Matching installed toolchain

Mac2 /Applications/Xcode_27.2.app/Contents/version.plist records Xcode 27.2, ProductBuildVersion 27B52. A per-command DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer was used only for bounded readback. The exact xcodebuild binary returned Xcode 27.2 / 27B52, and its direct swiftc returned Apple Swift 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1), target arm64-apple-macosx27.0.0, swift-driver 1.168.6.

Device xcrun SDK queries returned 27.2 and /Applications/Xcode_27.2.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS27.2.sdk. Direct SDK metadata records build 24B8118. Installed Simulator SDK metadata likewise records 27.2/build 24B8118 at /Applications/Xcode_27.2.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/SDKs/iPhoneSimulator.sdk; iPhoneSimulator27.2.sdk is its existing symlink.

The two scoped simulator xcrun queries timed out at five seconds each; scoped xcrun swiftc --version later timed out at eight seconds. These literal failures remain in the receipts. Installed matching executable availability is confirmed, but this does not claim that a fresh ABI importer or App build has executed. The effective xcode-select -p inside the scoped environment reports 27.2; a separate query with DEVELOPER_DIR removed independently confirms the global selection remained /Applications/Xcode.app/Contents/Developer.

## Capacity and existing work

Mac2 reported 208489103360 free bytes (~194.2GiB) and 597.38 MiB swap used on 16 GiB RAM. Its existing PID 16135 (PPID 16117) remained alive on the original /Applications/Xcode.app xcodebuild. Mac1 reported 7268663296 free bytes (~6.77GiB) and 13345 MiB swap used on 16 GiB RAM; it had only 27A266a installed in the checked application locations. No more work was launched there. Bounded owned cache/XIP scans are itemized in the receipts and found no extra archive candidate. Process lists are bounded observations, not a full owner/lease inventory.

Before any full current-App build, the responsible owner must allocate the actual next operation against contemporaneous process/memory/disk state, obtain the real published original catalog and successful install/verify-source, and verify precompiled modules using the same 27B52 / 6.4.2 toolchain. Source equivalence cannot prove serialized Swift module ABI or substitute a .swiftinterface. The 20 component tests retain their recorded 27A266a / Swift 6.4 scope in the parent packet; no 27B test acceptance is added here.
