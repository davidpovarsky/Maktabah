import Combine
import Darwin
import Foundation

private struct Failure: Error, CustomStringConvertible { let description: String }
private func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
    guard try condition() else { throw Failure(description: message) }
}

private struct Snapshot: Sendable {
    let notes: [Annotation]
    let tags: [String]
    let favorites: QualifiedLocatorStore.PublishedEntries
}

@main
struct SharedUserDataRefreshAcceptance {
    static let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Genesis",
                                    position: .canonicalRef("Genesis 1:3"))
    static let text = "הערה מקורית\nملاحظة أصلية\n👩🏽‍💻 e\u{301}"

    @MainActor
    static func main() async {
        do {
            if CommandLine.arguments.count >= 4 {
                try await child(); return
            }
            try await run()
        } catch {
            FileHandle.standardError.write(Data("FAIL \(error)\n".utf8))
            exit(1)
        }
    }

    @MainActor
    static func run() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("original-refresh-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { AnnotationStore.shared.disconnect(); try? FileManager.default.removeItem(at: root) }
        let signal = SharedUserDataChangeSignal(name: "com.davidpovarsky.chavrusatext.refresh-acceptance." + UUID().uuidString)
        let directory = root.appendingPathComponent("Annotations")
        let favoriteURL = root.appendingPathComponent("qualified-locators-v1.json")
        let favorites = QualifiedLocatorStore(fileURL: favoriteURL)
        try AnnotationStore.shared.setup(at: directory)
        try await favorites.record(locator, title: "Original fixture")
        let oldPublication = await favorites.entriesWithObservation()
        try require(oldPublication.observation?.isCurrent == true, "initial original favorite witness")
        try require(AnnotationStore.shared.loadAnnotations(bkId: -10, contentId: -20).isEmpty, "cache initial empty note page")
        try require(AnnotationStore.shared.allTagNames().isEmpty, "cache initial empty tags")

        var invalidations = 0
        let events = AnnotationStore.shared.events.sink { event in
            if case .treeInvalidated = event {
                MainActor.assumeIsolated { invalidations += 1 }
            }
        }
        defer { events.cancel() }
        let (snapshots, continuation) = AsyncStream<Snapshot>.makeStream()
        var callbacks = 0
        guard let observation = signal.observe(onChange: {
            callbacks += 1
            AnnotationStore.shared.reloadAfterExternalChanges()
            let notes = AnnotationStore.shared.loadAnnotations(bkId: -10, contentId: -20)
            let tags = AnnotationStore.shared.allTagNames()
            Task {
                // The exact read used by the original history model. The
                // native app's full view model and rendered rows remain a
                // separate hosted UI acceptance requirement.
                let entries = await favorites.entriesWithObservation()
                continuation.yield(Snapshot(notes: notes, tags: tags, favorites: entries))
            }
        }) else { throw Failure(description: "real Darwin registration failed") }
        defer { observation.cancel(); continuation.finish() }

        // Wait synchronously only in this harness to keep the app-like main
        // actor from consuming the queued Darwin event until stale cache
        // observations below have been made. The child is a distinct process.
        try runChild("write", root: root, signal: signal, extra: "1")
        try require(AnnotationStore.shared.loadAnnotations(bkId: -10, contentId: -20).isEmpty,
                    "uninvalidated original cache really is stale")
        try require(AnnotationStore.shared.allTagNames().isEmpty, "uninvalidated original tag cache is stale")
        try require(oldPublication.observation?.isCurrent == false, "external original favorite write invalidates old file witness")
        let fresh = try await next(snapshots)
        try require(fresh.notes.count == 1 && fresh.notes[0].note?.utf8.elementsEqual(text.utf8) == true,
                    "real signal reloads exact original note UTF8")
        try require(Set(fresh.tags) == Set(["תורה", "شرح"]), "real signal reloads original normalized tags")
        try require(fresh.favorites.entries.count == 1 && fresh.favorites.entries[0].isFavorite,
                    "real signal rereads the original atomic favorite file")
        try require(fresh.favorites.entries[0].locator == locator && fresh.favorites.observation?.isCurrent == true,
                    "original source-qualified favorite and current publication preserved")
        let pending = AnnotationRepository.shared.syncPendingStore!.fetchPendingSync(operation: "upload")
        try require(pending == [fresh.notes[0].ckRecordId!], "original same-transaction CloudKit pending upload remains available")
        try require(invalidations == 1, "one original treeInvalidated event reaches subscribers")
        print("PASS actual separate-process note, tags, favorite and original event reload")

        try runChild("post", root: root, signal: signal, extra: "64")
        _ = try await next(snapshots)
        try await Task.sleep(for: .milliseconds(300))
        try require(callbacks == 2 && invalidations == 2, "64 queued hints coalesce into one additional original reload")
        print("PASS fixed-window burst coalescing and later refresh")

        observation.cancel()
        try runChild("post", root: root, signal: signal, extra: "8")
        try await Task.sleep(for: .milliseconds(200))
        try require(callbacks == 2, "canceled observation receives no queued callbacks")
        print("PASS explicit cancellation suppresses queued delivery")

        try await lifetime(signal: signal, root: root)
        try await subscribers(signal: signal, root: root)

        // No observer remains for this signal. Preserve the original missed-
        // event activation fallback: ask the existing owners to reload again.
        try runChild("write-silent", root: root, signal: signal, extra: "2")
        try require(AnnotationStore.shared.loadAnnotations(bkId: -10, contentId: -20).count == 1,
                    "missed hint leaves the cached page unchanged until original fallback")
        AnnotationStore.shared.reloadAfterExternalChanges()
        let fallback = AnnotationStore.shared.loadAnnotations(bkId: -10, contentId: -20)
        let fallbackFavorites = await favorites.entriesWithObservation()
        try require(fallback.count == 2 && fallback.contains { $0.note == text + " 2" }, "original activation reload recovers missed note signal")
        try require(fallbackFavorites.entries.count == 1 && !fallbackFavorites.entries[0].isFavorite,
                    "original activation read recovers missed favorite signal")
        print("PASS original activation fallback after deliberately omitted notification")
        print("PASS 6 cross-process refresh groups; actual Darwin/SQLite/cache/events/favorite owner; nativeAppUIExecuted=0")
    }

    @MainActor
    static func lifetime(signal: SharedUserDataChangeSignal, root: URL) async throws {
        var calls = 0
        var observation = signal.observe { calls += 1 }
        try require(observation != nil, "lifetime registration")
        weak let weakObservation = observation
        try runChild("post", root: root, signal: signal, extra: "1")
        try await Task.sleep(for: .milliseconds(25))
        observation = nil
        try require(weakObservation == nil, "queued refresh must not retain its observation")
        try await Task.sleep(for: .milliseconds(200))
        try require(calls == 0, "deallocation cancels a pending refresh")
        print("PASS observation deallocation before the coalesced callback")
    }

    @MainActor
    static func subscribers(signal: SharedUserDataChangeSignal, root: URL) async throws {
        let (stream, continuation) = AsyncStream<Int>.makeStream()
        var first = 0, second = 0
        guard let one = signal.observe(onChange: { first += 1 }),
              let two = signal.observe(onChange: { second += 1; continuation.yield(second) }) else {
            throw Failure(description: "independent registrations failed")
        }
        defer { one.cancel(); two.cancel(); continuation.finish() }
        one.cancel()
        try runChild("post", root: root, signal: signal, extra: "1")
        _ = try await next(stream)
        try require(first == 0 && second == 1, "retiring one token preserves another listener")
        print("PASS independent subscription registration after retirement")
    }

    static func next<Value: Sendable>(_ stream: AsyncStream<Value>) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask {
                for await value in stream { return value }
                throw Failure(description: "observation ended without delivery")
            }
            group.addTask {
                try await Task.sleep(for: .seconds(5))
                throw Failure(description: "real Darwin delivery timed out")
            }
            defer { group.cancelAll() }
            return try await group.next()!
        }
    }

    @MainActor
    static func runChild(_ mode: String, root: URL, signal: SharedUserDataChangeSignal, extra: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = [mode, root.path, signal.name, extra]
        try process.run()
        try require(process.processIdentifier != ProcessInfo.processInfo.processIdentifier, "writer must be a distinct OS process")
        process.waitUntilExit()
        try require(process.terminationStatus == 0, "child original write/signal failed")
    }

    @MainActor
    static func child() async throws {
        let mode = CommandLine.arguments[1]
        let root = URL(fileURLWithPath: CommandLine.arguments[2])
        let signal = SharedUserDataChangeSignal(name: CommandLine.arguments[3])
        guard root.lastPathComponent.hasPrefix("original-refresh-") else {
            throw Failure(description: "component test must use its owned temporary fixture")
        }
        if mode == "post" {
            guard let count = Int(CommandLine.arguments[4]), (1...64).contains(count) else { throw Failure(description: "invalid burst") }
            for _ in 0..<count { try require(signal.publish(), "real notify_post failed") }
        } else {
            guard ["write", "write-silent"].contains(mode) else { throw Failure(description: "unknown child mode") }
            let second = CommandLine.arguments[4] == "2"
            let repository = AnnotationRepository.shared
            _ = try repository.setupAnnotationsDatabase(at: root.appendingPathComponent("Annotations"))
            defer { repository.disconnect() }
            let annotation = Annotation(id: nil, bkId: -10, contentId: -20,
                range: NSRange(location: 2, length: 4), rangeDiacritics: NSRange(location: 2, length: 5),
                colorHex: "#FFFF00", type: .highlight, note: text + (second ? " 2" : ""),
                createdAt: 1_700_000_000, context: "אור", page: 3, part: 1,
                tags: [" תורה ", "תורה", "شرح"], backendLocator: locator)
            _ = try repository.addAnnotation(annotation)
            let favorites = QualifiedLocatorStore(fileURL: root.appendingPathComponent("qualified-locators-v1.json"))
            _ = try favorites.setFavoriteSynchronously(!second, locator: locator, title: "Original fixture",
                requestID: UUID(), requestPayload: "owned-refresh-fixture-" + (second ? "2" : "1"), authorizing: {})
            if mode == "write" { try require(signal.publish(), "real committed-change notification failed") }
        }
        print("PASS child \(ProcessInfo.processInfo.processIdentifier) \(mode)")
    }
}
