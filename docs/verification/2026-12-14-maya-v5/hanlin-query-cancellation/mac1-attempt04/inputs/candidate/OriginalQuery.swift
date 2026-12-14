import Foundation

struct MaktabahHanlinConnectionQuery: EntityStringQuery {
    static let allowedExecutionTargets: IntentExecutionTargets = .appIntentsExtension

    func entities(for identifiers: [String]) async throws -> [MaktabahHanlinConnectionEntity] {
        try Task.checkCancellation()
        guard identifiers.count <= 64, Set(identifiers).count == identifiers.count else {
            throw MaktabahHanlinFailure.invalidScope
        }
        do {
            let values: [MaktabahHanlinConnectionEntity] = try identifiers.map {
                try Task.checkCancellation()
                return .init(try MaktabahHanlinConnections.load(.decode($0)))
            }
            try Task.checkCancellation()
            return values
        } catch is CancellationError { throw CancellationError() }
        catch { throw MaktabahHanlinFailure.unavailable }
    }

    func suggestedEntities() async throws -> [MaktabahHanlinConnectionEntity] {
        do {
            try Task.checkCancellation()
            let values = try MaktabahHanlinConnections.available().map(MaktabahHanlinConnectionEntity.init)
            try Task.checkCancellation()
            return values
        } catch is CancellationError { throw CancellationError() }
        catch { throw MaktabahHanlinFailure.unavailable }
    }

    func entities(matching string: String) async throws -> [MaktabahHanlinConnectionEntity] {
        try Task.checkCancellation()
        guard string.utf8.count <= 512 else { throw MaktabahHanlinFailure.invalidScope }
        let values = try await suggestedEntities()
        try Task.checkCancellation()
        guard !string.isEmpty else { return values }
        let matches = values.filter {
            $0.name.localizedStandardContains(string) || $0.model.localizedStandardContains(string)
        }
        try Task.checkCancellation()
        return matches
    }
}
