// swift-tools-version: 6.0
import Foundation
import PackageDescription

let inspectorDependency: Package.Dependency
if let local = ProcessInfo.processInfo.environment["TORAH_INSPECTOR_KIT_ROOT"], !local.isEmpty {
    inspectorDependency = .package(name: "TorahInspectorKit", path: local)
} else {
    inspectorDependency = .package(
        url: "https://github.com/davidpovarsky/TorahInspectorKit.git",
        revision: "968893c1eb902b7a78e227cb6df9aa26980f96f2"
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
]

// Exclude the app's unrelated files without changing their Xcode membership.
let sourceRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("Source", isDirectory: true)
func unrelatedPaths(in directory: String = "") -> [String] {
    let url = directory.isEmpty ? sourceRoot : sourceRoot.appendingPathComponent(directory)
    return ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).flatMap { name -> [String] in
        let relative = directory.isEmpty ? name : directory + "/" + name
        if readerSources.contains(relative) { return [] }
        if readerSources.contains(where: { $0.hasPrefix(relative + "/") }) {
            return unrelatedPaths(in: relative)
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
