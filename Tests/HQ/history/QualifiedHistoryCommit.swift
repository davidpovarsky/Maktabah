import Foundation
import Synchronization

/// Standalone regression. Run from the repository root on the Apple runner.
/// swiftc -swift-version 6 -parse-as-library Source/LibraryBackend/{QualifiedLocatorStore,LibraryBackendModels}.swift Source/ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataFileLease.swift Tests/HQ/history/QualifiedHistoryCommit.swift -o <executable>
@main
struct QualifiedHistoryCommit {
    static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "qualified-locators-v1.json")
        let live = QualifiedLocatorStore(fileURL: file)
        let other = QualifiedLocatorStore(fileURL: directory.appending(path: "other.json"))
        let snapshots = Mutex<[Data]>([])
        let center = NotificationCenter.default
        let token = center.addObserver(forName: QualifiedLocatorStore.didRecordHistory,
                                       object: live, queue: nil) { notification in
            precondition(notification.userInfo == nil)
            snapshots.withLock { $0.append(try! Data(contentsOf: file)) }
        }
        defer { center.removeObserver(token) }

        let a = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(0))
        let b = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(33))
        try await other.record(a, title: "A")
        try await live.setFavorite(true, locator: a, title: "A")
        precondition(snapshots.withLock { $0.isEmpty })
        try await live.record(a, title: "A")
        let first = await live.entriesWithObservation()
        precondition(first.observation?.isCurrent == true)
        try await live.record(b, title: "A")
        precondition(first.observation?.isCurrent == false)
        try await live.record(b, title: "A")
        let durable = try Data(contentsOf: file)
        precondition(snapshots.withLock { $0.count == 3 && $0.last == durable })
        let readback = await QualifiedLocatorStore(fileURL: file).entries()
        precondition(readback.map(\.locator) == [b, a] && readback.last?.isFavorite == true)
        let exclusive = try MaktabahUserDataFileLease(url: file.appendingPathExtension("lock"), exclusive: true)
        defer { withExtendedLifetime(exclusive) {} }
        do {
            try await live.record(a, title: "A")
            preconditionFailure("A busy lease must reject late writes")
        } catch MaktabahUserDataStorageError.busy {}
        let after = try Data(contentsOf: file)
        precondition(snapshots.withLock { $0.count == 3 } && after == durable)
        print("PASS scoped committed history, exact reopen, favorite retention, invalidation, duplicate ordering and busy rejection")
    }
}
