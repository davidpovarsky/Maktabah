// swift-tools-version: 6.0
import PackageDescription

// The learners' text corrections without the app. The sources are symlinks to the ones of the app, never copies.
let package = Package(
    name: "TextCorrectionsControls",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "TextCorrectionsCore"),
        .testTarget(name: "TextCorrectionsCoreTests", dependencies: ["TextCorrectionsCore"]),
    ]
)
