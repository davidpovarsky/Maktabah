// swift-tools-version: 6.0
import PackageDescription

// The sync of the notes without the app. The sources are symlinks to the ones of the app, never copies.
let package = Package(
    name: "NotesSyncControls",
    platforms: [.macOS(.v15)],
    dependencies: [.package(path: "../../../Source/Otzaria/Actions")],
    targets: [
        .systemLibrary(name: "SQLite3"),
        .systemLibrary(name: "COpenSSL"),
        .target(name: "OSLog"),
        .target(name: "NotesSyncCore", dependencies: [
            .product(name: "OtzariaActionCore", package: "Actions"),
            .target(name: "OSLog", condition: .when(platforms: [.linux])),
            .target(name: "COpenSSL", condition: .when(platforms: [.linux])),
            .target(name: "SQLite3", condition: .when(platforms: [.linux])),
        ], swiftSettings: [.define("ANNOTATION_OPENSSL_CONTROLS", .when(platforms: [.linux])), .define("NOTES_SYNC_CONTROLS")]),
        .testTarget(name: "NotesSyncCoreTests", dependencies: ["NotesSyncCore"]),
    ]
)
