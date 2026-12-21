// Transport and host-state checks only. Reader/search validation is covered separately on signed artifacts.
import Foundation

enum LibraryBackendError: Error { case invalidLocator, unavailableOffline }
struct SemanticImportAuthority {
    let ed25519PublicKey: Data
    let scope, catalogSHA256: String
    struct Profile { let profile = "overlay14" }
    func verify(payload: Data, signature: Data) throws -> Profile { Profile() }
}
struct SefariaEmbeddedTextAdapter {
    struct EditionAuthority {
        let ed25519PublicKey: Data
        let catalogSHA256, reviewSHA256, scope: String
    }
    struct GraphAuthority {
        let ed25519PublicKey: Data
        let catalogSHA256, graphSHA256, sourceSHA256: String
    }
    struct WorkLinkAuthority {
        let ed25519PublicKey: Data
        let scope, catalogSHA256, sourceSHA256, payloadSHA256: String
        let signature: Data
    }
    let root: URL
    static func signedEditionReader(root: URL, payload: Data, signature: Data,
                                    authority: EditionAuthority) throws -> Self {
        _ = try EditionDelta.read(root.appendingPathComponent("catalog.json"), limit: 8192, pin: authority.catalogSHA256)
        return Self(root: root)
    }
    func withSignedRelationshipIndex(signature: Data, authority: GraphAuthority) throws -> Self {
        _ = try EditionDelta.read(root.appendingPathComponent("relationships.sqlite"), limit: 8192, pin: authority.graphSHA256)
        return self
    }
    func withWorkLinks(root: URL, authority: WorkLinkAuthority?) throws -> Self {
        if let authority {
            _ = try EditionDelta.read(root.appendingPathComponent("work-links.json"), limit: 8192, pin: authority.payloadSHA256)
        }
        return self
    }
    func workLinks(from: TextLocator, targetEditionID: String) async throws -> [LibraryStudyLink] { [] }
    func workLinkTargets(from: TextLocator) async throws -> [String] { [] }
}
enum PrivateSemanticInstall {
    static let baseFiles = ["semantic-config.json", "semantic-content.sqlite", "e5-fp16.sqlite", "model.onnx", "tokenizer.json"]
}
struct TextLocator {}
struct LibraryStudyLink {}
struct EditionLiteralSearch { let reader: SefariaEmbeddedTextAdapter }
protocol LibrarySearchProviding: Sendable {}
struct EmbeddedEditionSearch {
    init(reader: SefariaEmbeddedTextAdapter, directory: URL, admission: Data, signature: Data,
         authority: SemanticImportAuthority) throws {
        guard try Data(contentsOf: directory.appendingPathComponent("addons/manifest.json")) == admission
        else { throw LibraryBackendError.invalidLocator }
    }
    func search(_ input: Int) async throws -> Int { input }
}
struct SefariaHybridSearchStore: LibrarySearchProviding {
    init(local: EditionLiteralSearch, remote: EditionLiteralSearch, isOffline: () -> Bool, semantic: (Int) async throws -> Int) {}
}
@MainActor enum BackendComposition {}
@MainActor enum SefariaEmbeddedSharedStorage {
    static let sandbox = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    static func searchDirectory() throws -> URL { sandbox.appendingPathComponent("SefariaMobile/Library") }
}
enum Backend { case sefariaEmbedded }
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    let activeBackendID = Backend.sefariaEmbedded
    var generation = 0
    func withExclusiveResourceUpdate(for backend: Backend, prepare: () throws -> Void, operation: () async -> Void) async throws {
        try prepare()
        generation += 1
        await operation()
    }
}
@MainActor final class LibraryCatalogStore {
    static let shared = LibraryCatalogStore()
    let loadedBackendID = Backend.sefariaEmbedded
    var loadedBackendGeneration: Int { BackendCoordinator.shared.generation }
    func loadData() async {}
}
struct SefariaMobileEmbeddedBackend {
    static let shared = Self()
    @MainActor func register(with: BackendCoordinator, editionReader: SefariaEmbeddedTextAdapter,
                             editionSearch: any LibrarySearchProviding) {}
}
extension Notification.Name {
    static let libraryBackendDataDidReload = Self("reload")
    static let activeLibraryBackendDidChange = Self("changed")
}
