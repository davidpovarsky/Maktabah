import Foundation

// Deterministic storage boundary only. No Keychain, shared defaults, saved
// connection, account, network or Hanlin SDK is opened by these controls.
enum QueryStorageAction: Sendable { case normal, cancel, throwCancellation, unavailable }

final class QueryStorageFixture: @unchecked Sendable {
    static let shared = QueryStorageFixture()
    private let lock = NSLock()
    private var loadAction: QueryStorageAction = .normal
    private var availableAction: QueryStorageAction = .normal
    private var loads = 0
    private var lists = 0

    func reset(load: QueryStorageAction = .normal, available: QueryStorageAction = .normal) {
        lock.withLock {
            loadAction = load; availableAction = available; loads = 0; lists = 0
        }
    }

    var calls: (load: Int, available: Int) { lock.withLock { (loads, lists) } }

    func read(list: Bool) throws {
        let action = lock.withLock {
            if list { lists += 1; return availableAction }
            loads += 1; return loadAction
        }
        switch action {
        case .normal: break
        case .cancel: withUnsafeCurrentTask { $0?.cancel() }
        case .throwCancellation: throw CancellationError()
        case .unavailable: throw QueryStorageError.unavailable
        }
    }
}

enum QueryStorageError: Error { case unavailable }

enum MaayanotHanlinConnections {
    struct Configuration: Sendable { let modelID: String }
    struct Saved: Sendable { let id: String; let title: String; let configuration: Configuration }
    struct Scope {
        let id: String
        static func decode(_ value: String) throws -> Self { .init(id: value) }
    }
    private static let records: [Saved] = [
        .init(id: "a", title: "Study Alpha", configuration: .init(modelID: "Model Beta")),
        .init(id: "b", title: "Study Gamma", configuration: .init(modelID: "Model Delta"))
    ]
    static func load(_ scope: Scope) throws -> Saved {
        try QueryStorageFixture.shared.read(list: false)
        guard let item = records.first(where: { $0.id == scope.id }) else { throw QueryStorageError.unavailable }
        return item
    }
    static func available() throws -> [Saved] {
        try QueryStorageFixture.shared.read(list: true)
        return records
    }
}

#if !NATIVE_APPINTENTS_TYPECHECK
// The behavioral component retains the complete original query declaration
// and method bytes. These are declaration/presentation ports, not App Intents
// framework acceptance. The complete original file is typechecked separately
// against the real iOS AppIntents framework with this section excluded.
protocol EntityStringQuery: Sendable {}
enum IntentExecutionTargets: Sendable { case appIntentsExtension }
struct MaktabahHanlinConnectionEntity: Sendable {
    let id: String
    let name: String
    let model: String
    init(_ saved: MaayanotHanlinConnections.Saved) {
        id = saved.id; name = saved.title; model = saved.configuration.modelID
    }
}
#endif
