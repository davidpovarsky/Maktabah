// swift-tools-version: 6.0
import PackageDescription

// The share window's own reading of what the other app attached. The sources
// are symlinks to the originals, never copies.
let package = Package(
    name: "OriginalShareInput",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "OriginalShareInput", swiftSettings: [.define("MAKTABAH_SHARE_INPUT_TESTS")]),
        .testTarget(name: "OriginalShareInputTests", dependencies: ["OriginalShareInput"])
    ],
    swiftLanguageModes: [.v5]
)
