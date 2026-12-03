// swift-tools-version: 6.0
import PackageDescription

// A focused harness for the original app engine. Sources below are relative
// symlinks to its unchanged production closure, never copies or replacements.
let package = Package(
    name: "OriginalSefariaExactControls",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "OriginalSefariaEngine"),
        .testTarget(name: "OriginalSefariaEngineTests", dependencies: ["OriginalSefariaEngine"])
    ],
    // Matches the original swiftc-based Sefaria native harness's language mode.
    swiftLanguageModes: [.v5]
)
