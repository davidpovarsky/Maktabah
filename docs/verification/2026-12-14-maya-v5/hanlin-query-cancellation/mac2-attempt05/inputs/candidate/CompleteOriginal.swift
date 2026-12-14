#if os(iOS) && canImport(AppIntents)
import AppIntents
import Foundation

struct MaktabahHanlinConnectionEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Saved model connection", table: "SystemIntegration"))
    static let defaultQuery = MaktabahHanlinConnectionQuery()
    let id: String
    @Property(title: LocalizedStringResource("Study profile and group", table: "SystemIntegration")) var name: String
    @Property(title: LocalizedStringResource("Model", table: "SystemIntegration")) var model: String
    var displayRepresentation: DisplayRepresentation { .init(title: "\(name)", subtitle: "\(model)") }

    init(_ saved: MaktabahHanlinConnections.Saved) {
        id = saved.id
        name = saved.title
        model = saved.configuration.modelID
    }
}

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
#endif
