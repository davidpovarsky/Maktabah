import Foundation

// Explicit selected-source/profile/storage-path boundaries. Actual FileManager,
// Date, FileHandle, the stamp, restoreIfNeeded and enqueue remain original.
@MainActor enum StampFixtureWorld { static var root = URL(fileURLWithPath: "/") }
@MainActor enum OtzariaDataProfileRegistry { static var activeProfileID = "fixture-profile" }
@MainActor final class OtzariaMagicDictionaryManager {
    static let shared = OtzariaMagicDictionaryManager()
    var validatedDatabaseURL: URL?
}
@MainActor final class ZayitSearchDataController {
    static let shared = ZayitSearchDataController()
    var revision: UInt64 = 0
}
enum ZayitSearchArtifactManifest { static let currentIndexSchemaVersion: UInt32 = 3 }
struct ZayitSearchDataPaths {
    let seforimDb: String
    let lexicalDb: String
    let indexDir: String
}
@MainActor struct ZayitSearchArtifactStorage {
    let installedManifest: URL
    let finalIndex: URL
    init() throws {
        installedManifest = StampFixtureWorld.root.appendingPathComponent("managed/manifest.json")
        finalIndex = StampFixtureWorld.root.appendingPathComponent("managed/index")
    }
}
@MainActor final class OtzariaDatabaseAccessController {
    enum Source { case managedInternal, externalBookmark }
    struct SelectionObservation {
        let source: Source?
        let url: URL?
        let revision: UInt64
    }
    static let shared = OtzariaDatabaseAccessController()
    var source: Source? = .externalBookmark
    var url: URL?
    var revision: UInt64 = 1
    func selectionObservation() -> SelectionObservation {
        .init(source: source, url: url, revision: revision)
    }
}

@MainActor
final class OriginalZayitStampController {
    enum State: Equatable {
        case notConfigured
        case restoring
        case ready
        case failed(String)
    }
    private(set) var state: State = .restoring
    private var configuredStamp: String?
    private var configuredPaths: ZayitSearchDataPaths?
    private var pendingStamp: String?
    private var restoreTask: Task<Void, Never>?
    private var operationGeneration = 0
    private(set) var restoreCalls = 0

    init(paths: ZayitSearchDataPaths) { configuredPaths = paths }
    func observe(existingSeforimDB: URL?) -> String {
        configurationStamp(existingSeforimDB: existingSeforimDB)
    }
    // This replaces package validation/configuration only. It records whether
    // the ORIGINAL public consumer admitted a restore; no engine is opened.
    private func restore(existingSeforimDB: URL?, generation: Int, stamp: String,
                         allowsExternalFallback: Bool) async {
        restoreCalls += 1
        configuredStamp = configurationStamp(existingSeforimDB: existingSeforimDB)
        state = .ready
    }

__ORIGINAL_RESTORE_IF_NEEDED__
__ORIGINAL_ENQUEUE__
__ORIGINAL_CONFIGURATION_STAMP__
__ORIGINAL_MANAGED_IDENTITY__
}
