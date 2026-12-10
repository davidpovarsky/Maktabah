@_exported import Combine
import Foundation

// The unchanged services share a source file with application UI entry points.
// These boundaries always fail if used. No application activation, signed App
// Group, dictionary UI, native engine or engine query is represented by them.
final class OtzariaMaktabahBridge {
    static let shared = OtzariaMaktabahBridge()
    var databaseURL: URL? { fatalError("Application bridge is outside this service boundary") }
    struct Transition {
        func activate(_ admission: ITorahSharedContainer.CorpusPublicationAdmission) throws {
            fatalError("Application activation is outside this service boundary")
        }
    }
    func withManagedCorpusTransition<T>(
        expected: OtzariaDatabaseAccessController.SelectionObservation,
        _ body: (Transition) throws -> T
    ) rethrows -> T {
        fatalError("Application transition is outside this service boundary")
    }
    func withClosedCorpusRecovery<T>(_ body: () throws -> T) rethrows -> T {
        fatalError("Application transition is outside this service boundary")
    }
}
final class OtzariaMagicDictionaryManager {
    static let shared = OtzariaMagicDictionaryManager()
    var validatedDatabaseURL: URL? {
        fatalError("Dictionary UI entry point is outside this service boundary")
    }
}
