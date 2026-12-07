import Foundation

// These two app-group entry points are deliberately unavailable to this private-root
// fixture. SefariaOfflinePaths itself is the complete original source. Every case
// supplies its existing root initializer; any accidental user-container access fails.
enum ITorahSharedContainer {
    static var sharedRootURL: URL { fatalError("private-root fixture attempted App Group access") }
}
enum ITorahStorageLock {
    static func tryWithLock<T>(name: String, block: () throws -> T) throws -> T? {
        fatalError("private-root fixture attempted App Group lock")
    }
}

enum HQEvents {
    static let root = URL(fileURLWithPath: ProcessInfo.processInfo.environment["HQ_EVENTS"]!)
    static func url(_ name: String) -> URL { root.appendingPathComponent(name) }
    static func present(_ name: String) -> Bool { FileManager.default.fileExists(atPath: url(name).path) }
    static func mark(_ name: String) {
        // Observational only: this never changes an installer return value or throws.
        let data = Data(String(Date().timeIntervalSince1970).utf8)
        if (try? data.write(to: url(name), options: .atomic)) == nil {
            fatalError("fixture event write failed: \(name)")
        }
    }
    static func decoded(_ url: URL?) {
        if url?.path.hasSuffix("/last_updated.json") == true { mark("client-decoded") }
    }
    static func wait(_ name: String) async throws {
        let deadline = Date().addingTimeInterval(8)
        while !present(name) {
            if Date() >= deadline { throw HQFailure.timeout(name) }
            try await Task.sleep(for: .milliseconds(1))
        }
    }
}

enum HQFailure: Error { case timeout(String), invalidArguments }

final class HQProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []
    private var completedTask: Task<Void, Error>?
    func capture(_ task: Task<Void, Error>) { lock.withLock { completedTask = task } }
    func record(_ progress: OfflineInstallProgress) {
        let cancel = lock.withLock { () -> Task<Void, Error>? in
            values.append(progress.phase.rawValue)
            return progress.phase == .finished ? completedTask : nil
        }
        if let cancel { cancel.cancel(); HQEvents.mark("late-child-cancelled") }
    }
    var phases: [String] { lock.withLock { values } }
}
