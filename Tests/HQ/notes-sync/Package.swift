// swift-tools-version: 6.0
import PackageDescription

// The sync of the notes without the app. The sources are symlinks to the ones of the app, never copies.
let package = Package(
    name: "NotesSyncControls",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "NotesSyncCore"),
        .testTarget(name: "NotesSyncCoreTests", dependencies: ["NotesSyncCore"]),
    ]
)
