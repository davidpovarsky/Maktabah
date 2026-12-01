// swift-tools-version: 6.0
import Foundation
import PackageDescription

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
    "Core/Configuration/ReusableFunc+Alerts.swift",
    "Core/Collections/Array+Chunked.swift",
    "Core/TextProcessing/String+ArabicDigits.swift",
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
    "ChavrusaText/Annotations/UnifiedEditors/FirstSave/AnnotationFirstSavePersistence.swift",
    "ChavrusaText/Annotations/UnifiedDocuments/AnnotationExchangeUnifiedDocumentsModels.swift",
    "ChavrusaText/Annotations/UnifiedDocuments/AnnotationExchangeUnifiedDocumentsLedger.swift",
    "ChavrusaText/Annotations/UnifiedDocuments/OtzariaUnifiedAnnotationCarrierAuthority.swift",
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

let package = Package(
    name: "OtzariaAnnotationComponentAcceptance",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(path: "Source/Otzaria/Actions"),
        originalPackage("UnifiedDocumentsSDK"),
        originalPackage("UnifiedDocumentsProvenance"),
        originalPackage("PinkhaAnyEngine"),
        .package(url: "https://github.com/facebook/zstd.git", exact: "1.5.7"),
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
