// swift-tools-version: 6.0
import Foundation
import PackageDescription

// A present shared-root key selects the original annotation-component graph.
// The absent-key path retains the application Corpus/Zayit graph and its Kit pin.
// These are separate acceptance graphs; they never share ZstdShim ownership.
let package: Package
if ProcessInfo.processInfo.environment["OTZARIA_COMPONENT_SHARED_ROOT"] != nil {
    // This package compiles the original production annotation files directly.
    // The Xcode application remains the product host; this target is a component
    // acceptance boundary and does not replace its scene, editor or native SDKs.
    let repositoryRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    guard let configuredRoot = ProcessInfo.processInfo.environment["OTZARIA_COMPONENT_SHARED_ROOT"],
          configuredRoot.hasPrefix("/") else {
        fatalError("Set OTZARIA_COMPONENT_SHARED_ROOT to the verified original anytype-swift checkout.")
    }
    let sharedRoot = URL(fileURLWithPath: configuredRoot).standardizedFileURL

    let productionSources = [
        "Core/Database/SQLiteDatabase.swift",
        "Core/Database/ZstdDecompressor.swift",
        "Core/Database/ZSTDContextWrapper.swift",
        "Core/Database/ZstdShim.swift",
        "Core/Configuration/AppLogger.swift",
        "ChavrusaText/SharedOriginal/Configuration/ReusableFunc+Alerts.swift",
        "ChavrusaText/SharedOriginal/Collections/Array+Chunked.swift",
        "ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
        "Core/CloudKit/SyncPendingStore.swift",
        "LibraryBackend/LibraryBackendModels.swift",
        "Features/Annotations/Models/Annotation.swift",
        "Features/Annotations/Database/AnnotationRepository.swift",
        "ChavrusaText/Annotations/AnnotationCloudImportIdentity.swift",
        "ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift",
        "ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift",
        "ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift",
        "ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift",
        "ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorPersistence.swift",
        "ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorCloudOwnership.swift",
        "ChavrusaText/Annotations/LocalEditor/AnnotationCloudEnvelope.swift",
        "ChavrusaText/Annotations/LocalEditor/AnnotationCloudEnvelopeStore.swift",
        "ChavrusaText/Annotations/UnifiedEditors/FirstSave/AnnotationFirstSavePersistence.swift",
        "ChavrusaText/Annotations/UnifiedDocuments/AnnotationExchangeUnifiedDocumentsModels.swift",
        "ChavrusaText/Annotations/UnifiedDocuments/AnnotationExchangeUnifiedDocumentsLedger.swift",
        "ChavrusaText/Annotations/UnifiedDocuments/OtzariaUnifiedAnnotationCarrierAuthority.swift",
        "ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataEnvironment.swift",
        "ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataStorage.swift",
        "ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataFileLease.swift",
        "ChavrusaText/SystemIntegration/Writes/Storage/LegacyIdentitySharedDatabase.swift",
        "LibraryBackend/LegacyIdentityRegistry.swift",
        "LibraryBackend/QualifiedLocatorStore.swift",
        "Otzaria/Storage/ITorahAppGroupIdentifiers.swift",
    ]
    let acceptanceSources = [
        "AnnotationFirstSaveAcceptanceTests.swift",
        "UnifiedAnnotationLedgerAcceptanceTests.swift",
    ]

    // Exclude unrelated application files from this target, without generating,
    // copying, truncating or changing any compiler input. The whitelist above is
    // the source contract; directory enumeration only avoids unhandled-file noise.
    func exclusions(at relativeRoot: String, keeping sources: [String]) -> [String] {
        let directory = repositoryRoot.appendingPathComponent(relativeRoot)
        let fileManager = FileManager.default
        for source in sources {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: directory.appendingPathComponent(source).path,
                                         isDirectory: &isDirectory), !isDirectory.boolValue else {
                fatalError("Missing original component source: \(relativeRoot)/\(source)")
            }
        }
        var result: [String] = []
        func visit(_ relative: String) throws {
            let current = relative.isEmpty ? directory : directory.appendingPathComponent(relative)
            for name in try fileManager.contentsOfDirectory(atPath: current.path).sorted() {
                let path = relative.isEmpty ? name : relative + "/" + name
                if sources.contains(path) { continue }
                if sources.contains(where: { $0.hasPrefix(path + "/") }) {
                    try visit(path)
                } else {
                    result.append(path)
                }
            }
        }
        do { try visit("") }
        catch { fatalError("Cannot enumerate original component source: \(error)") }
        return result.sorted()
    }

    func originalPackage(_ name: String) -> Package.Dependency {
        .package(path: sharedRoot.appendingPathComponent("Modules").appendingPathComponent(name).path)
    }

    package = Package(
        name: "OtzariaAnnotationComponentAcceptance",
        platforms: [.macOS(.v15)],
        dependencies: [
            .package(path: "Source/Otzaria/Actions"),
            originalPackage("UnifiedDocumentsSDK"),
            originalPackage("UnifiedDocumentsProvenance"),
            originalPackage("PinkhaAnyEngine"),
            .package(url: "https://github.com/facebook/zstd.git", exact: "1.6.0"),
            // Preserve the original SDK/provenance lock's transitive resolution.
            // This is an exact constraint, not a fork or a replacement ASN.1 type.
            .package(url: "https://github.com/apple/swift-asn1.git", exact: "1.7.6"),
        ],
        targets: [
            .target(
                name: "Maktabah",
                dependencies: [
                    .product(name: "OtzariaActionCore", package: "actions"),
                    .product(name: "UnifiedDocumentsSDK", package: "unifieddocumentssdk"),
                    .product(name: "UnifiedDocumentsProvenance", package: "unifieddocumentsprovenance"),
                    .product(name: "libzstd", package: "zstd"),
                ],
                path: "Source",
                exclude: exclusions(at: "Source", keeping: productionSources),
                sources: productionSources
            ),
            .testTarget(
                name: "AnnotationComponentAcceptanceTests",
                dependencies: [
                    "Maktabah",
                    .product(name: "OtzariaActionCore", package: "actions"),
                    .product(name: "UnifiedDocumentsSDK", package: "unifieddocumentssdk"),
                    .product(name: "UnifiedDocumentsProvenance", package: "unifieddocumentsprovenance"),
                    .product(name: "PinkhaAnyEngine", package: "pinkhaanyengine"),
                ],
                path: "Maktabah-iOSNativeTests",
                exclude: exclusions(at: "Maktabah-iOSNativeTests", keeping: acceptanceSources),
                sources: acceptanceSources
            ),
        ],
        swiftLanguageModes: [.v6]
    )
} else {
    let inspectorDependency: Package.Dependency
    if let local = ProcessInfo.processInfo.environment["TORAH_INSPECTOR_KIT_ROOT"], !local.isEmpty {
        inspectorDependency = .package(name: "TorahInspectorKit", path: local)
    } else {
        // Moves together with project.pbxproj, Package.resolved and the pins inside
        // Vendor/HanlinSDK and Vendor/NotebookEditorSDK (docs/FORK_DECISIONS.md).
        inspectorDependency = .package(
            url: "https://github.com/davidpovarsky/TorahInspectorKit.git",
            revision: "ad49bf1c3eadf8caefb3b9e1763ed8fa50262cc0"
        )
    }

    // Compile the original reader implementation in place. No SQL or decoder copy.
    let readerSources = [
        // The library models name their icons since the icons have one catalogue.
        "ChavrusaText/Naming/MaayanotIcon.swift",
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
        "Otzaria/SharedCorpus/OtzariaCorpusLibrary.swift",
        "Otzaria/SharedCorpus/OtzariaCorpusProvenance.swift",
        "Otzaria/Storage/ITorahAppGroupIdentifiers.swift",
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

    package = Package(
        name: "OtzariaSharedCorpus",
        platforms: [.iOS("17.0"), .macOS("14.0")],
        products: [.library(name: "OtzariaSharedCorpus", targets: ["OtzariaSharedCorpus"])],
        dependencies: [
            inspectorDependency,
            .package(url: "https://github.com/facebook/zstd.git", exact: "1.6.0"),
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
}
