// swift-tools-version: 6.0
import Foundation
import PackageDescription

let inspectorDependency: Package.Dependency
if let local = ProcessInfo.processInfo.environment["TORAH_INSPECTOR_KIT_ROOT"], !local.isEmpty {
    inspectorDependency = .package(name: "TorahInspectorKit", path: local)
} else {
    inspectorDependency = .package(
        url: "https://github.com/davidpovarsky/TorahInspectorKit.git",
        revision: "96c94e6d730516982fc51bbdaaf78a0a2ce46963"
    )
}

// Compile the original reader implementation in place. No SQL or decoder copy.
let readerSources = [
    "Core/Database/ZstdShim.swift",
    "Otzaria/Core/OtzariaSQLiteConnection.swift",
    "Otzaria/Core/OtzariaSQLiteError.swift",
    "Otzaria/Core/OtzariaSQLiteStatement.swift",
    "Otzaria/Core/String+OtzariaText.swift",
    "Otzaria/Data/OtzariaBookSchemaCompatibility.swift",
    "Otzaria/Data/OtzariaSchema.swift",
    "Otzaria/Data/OtzariaSQLiteBookTextRepository.swift",
    "Otzaria/Data/OtzariaSQLiteLibraryRepository.swift",
    "Otzaria/Data/OtzariaSQLiteSourceRepository.swift",
    "Otzaria/Domain/OtzariaModels.swift",
    "Otzaria/Domain/OtzariaCorpusIdentity.swift",
    "Otzaria/Domain/OtzariaRepositories.swift",
    "Otzaria/Reading/OtzariaCategoryPathResolver.swift",
    "Otzaria/Reading/OtzariaRelationshipClassifier.swift",
    "Otzaria/SharedCorpus/OtzariaCorpusReader.swift",
    "Otzaria/SharedCorpus/OtzariaCorpusProvider.swift",
    "Otzaria/SharedCorpus/OtzariaCorpusProvenance.swift",
]

// Exclude the app's unrelated files without changing their Xcode membership.
let sourceRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Source", isDirectory: true)
func unrelatedPaths(in directory: String = "", root: URL = sourceRoot,
                    sources: [String] = readerSources) -> [String] {
    let url = directory.isEmpty ? root : root.appendingPathComponent(directory)
    return ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).flatMap { name -> [String] in
        let relative = directory.isEmpty ? name : directory + "/" + name
        if sources.contains(relative) { return [] }
        if sources.contains(where: { $0.hasPrefix(relative + "/") }) {
            return unrelatedPaths(in: relative, root: root, sources: sources)
        }
        return [relative]
    }
}

let package = Package(
    name: "OtzariaSharedCorpus",
    platforms: [.iOS("17.0"), .macOS("14.0")],
    products: [.library(name: "OtzariaSharedCorpus", targets: ["OtzariaSharedCorpus"])],
    dependencies: [
        inspectorDependency,
        .package(url: "https://github.com/facebook/zstd.git", exact: "1.5.7"),
    ],
    targets: [
        .target(
            name: "OtzariaSharedCorpus",
            dependencies: [
                .product(name: "TorahInspectorCore", package: "TorahInspectorKit"),
                .product(name: "libzstd", package: "zstd"),
            ],
            path: "Source",
            exclude: unrelatedPaths(),
            sources: readerSources,
            swiftSettings: [.define("OTZARIA_SHARED_CORPUS")],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .testTarget(
            name: "OtzariaSharedCorpusTests",
            dependencies: ["OtzariaSharedCorpus"],
            path: "Tests/OtzariaSharedCorpusTests",
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
    ]
)


// Optional original native search. The archived binary is never modified.
// The build owner must explicitly supply a VERIFIED package-relative copy.
// Without that configuration the public runtime fails closed at initialization.
let packageRoot = sourceRoot.deletingLastPathComponent()
let originalZayitBinary = ProcessInfo.processInfo.environment["OTZARIA_ORIGINAL_ZAYIT_XCFRAMEWORK"]
var zayitDependencies: [Target.Dependency] = [
    "OtzariaSharedCorpus",
    .product(name: "TorahInspectorCore", package: "TorahInspectorKit"),
]
var zayitSettings: [SwiftSetting] = [.define("OTZARIA_SHARED_ZAYIT")]
if let path = originalZayitBinary {
    let parts = path.split(separator: "/", omittingEmptySubsequences: false)
    precondition(!path.hasPrefix("/") && !parts.contains("..") && !parts.contains(".")
                 && path.hasSuffix(".xcframework"),
                 "OTZARIA_ORIGINAL_ZAYIT_XCFRAMEWORK must be a verified package-relative XCFramework path.")
    precondition(FileManager.default.fileExists(
        atPath: packageRoot.appendingPathComponent(path).appendingPathComponent("Info.plist").path
    ), "The explicitly configured original Zayit XCFramework is absent.")
    package.targets.append(.binaryTarget(name: "MaktabahZayitSearch", path: path))
    // Package-side module metadata references the unchanged original C header.
    // It does not modify Headers inside any retained or copied XCFramework.
    package.targets.append(.systemLibrary(
        name: "OriginalZayitC", path: "Vendor/ZayitSearchPort/Rust/include"
    ))
    zayitDependencies.append(.target(name: "MaktabahZayitSearch", condition: .when(platforms: [.iOS])))
    zayitDependencies.append(.target(name: "OriginalZayitC", condition: .when(platforms: [.iOS])))
    zayitSettings.append(.define("OTZARIA_ORIGINAL_ZAYIT_AVAILABLE", .when(platforms: [.iOS])))
}
let zayitSources = [
    "Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchDataValidator.swift",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchEngineBridge.swift",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift",
    "Source/Otzaria/SharedZayit/OtzariaSharedZayitRuntime.swift",
]
package.products.append(.library(name: "OtzariaSharedZayit", targets: ["OtzariaSharedZayit"]))
package.targets.append(.target(
    name: "OtzariaSharedZayit",
    dependencies: zayitDependencies,
    path: ".",
    exclude: unrelatedPaths(root: packageRoot, sources: zayitSources),
    sources: zayitSources,
    swiftSettings: zayitSettings,
    linkerSettings: [.linkedLibrary("sqlite3")]
))
package.targets.append(.testTarget(
    name: "OtzariaSharedZayitTests",
    dependencies: ["OtzariaSharedZayit", "OtzariaSharedCorpus",
                   .product(name: "TorahInspectorCore", package: "TorahInspectorKit")],
    path: "Tests/OtzariaSharedZayitTests"
))
