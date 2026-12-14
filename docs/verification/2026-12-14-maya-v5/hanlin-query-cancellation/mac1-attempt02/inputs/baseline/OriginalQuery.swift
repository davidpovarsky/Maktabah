import Foundation

struct MaktabahHanlinConnectionQuery: EntityStringQuery {
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension

    func entities(for identifiers: [String]) async throws -> [MaktabahHanlinConnectionEntity] {
        guard identifiers.count <= 64, Set(identifiers).count == identifiers.count else {
            throw MaktabahHanlinFailure.invalidScope
        }
        do {
            return try identifiers.map {
                try Task.checkCancellation()
                return .init(try MaktabahHanlinConnections.load(.decode($0)))
            }
        } catch { throw MaktabahHanlinFailure.unavailable }
    }

    func suggestedEntities() async throws -> [MaktabahHanlinConnectionEntity] {
        do { return try MaktabahHanlinConnections.available().map(MaktabahHanlinConnectionEntity.init) }
        catch { throw MaktabahHanlinFailure.unavailable }
    }

    func entities(matching string: String) async throws -> [MaktabahHanlinConnectionEntity] {
        guard string.utf8.count <= 512 else { throw MaktabahHanlinFailure.invalidScope }
        let values = try await suggestedEntities()
        guard !string.isEmpty else { return values }
        return values.filter {
            $0.name.localizedStandardContains(string) || $0.model.localizedStandardContains(string)
        }
    }
}
