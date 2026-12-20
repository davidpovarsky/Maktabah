import AppIntents
import Foundation
import UniformTypeIdentifiers
import iTorahShortcutsKit
import iTorahShortcutsActions

/// Only an opt-in generation is shared. User data stays in the original provider.
enum MaayanotActions {
    private static let key = "maayanot.actions.generation.v1"
    private static var defaults: UserDefaults? {
        guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:
            ITorahAppGroupIdentifiers.chavrusaTextAppGroupIdentifier) != nil else { return nil }
        return UserDefaults(suiteName: ITorahAppGroupIdentifiers.chavrusaTextAppGroupIdentifier)
    }
    static var available: Bool { defaults != nil }
    private static var generation: UUID? { defaults?.string(forKey: key).flatMap(UUID.init(uuidString:)) }
    static var enabled: Bool { generation != nil }
    #if !MAKTABAH_EXTENSION
    static func setEnabled(_ enabled: Bool) {
        if enabled { defaults?.set(UUID().uuidString, forKey: key) }
        else { defaults?.removeObject(forKey: key) }
    }
    #endif

    enum Failure: Error { case sourceChanged }

    @MainActor static func export(id: String, kind: String, source: String,
                                  resolve: @MainActor () async throws -> (String, String, String, String)) async throws -> IntentFile? {
        guard let grant = generation else { return nil }
        try Task.checkCancellation()
        let (verifiedID, verifiedSource, title, excerpt) = try await resolve()
        try Task.checkCancellation()
        guard id == verifiedID, source == verifiedSource else { throw Failure.sourceChanged }
        guard generation == grant else { return nil }
        return try file(id: id, kind: kind, source: source, title: title, excerpt: excerpt)
    }

    static func file(id: String, kind: String, source: String, title: String, excerpt: String) throws -> IntentFile {
        struct Reference: Encodable { let source: String; let identifier: String }
        let reference = try JSONEncoder().encode(Reference(source: source, identifier: id))
        var payload = BridgePayload()
        payload.objects = [BridgeObject(kind: kind, title: title, notes: excerpt,
                                        json: String(decoding: reference, as: UTF8.self))]
        try payload.validate()
        try BridgeShortcutRoute(name: "iTorah Actions", input: .objects).validate(payload: payload, files: [])
        return IntentFile(data: try JSONEncoder().encode(payload), filename: "Maayanot.json", type: .json)
    }
}
