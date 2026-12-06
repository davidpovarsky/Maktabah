// Executes the complete original BookAnnotationsViewModel.
// Store, tree and SQLite installation are controlled external boundaries.
// The repository capture method and one-way lifetime below are original source.
import Foundation
@preconcurrency import Combine
import Synchronization

struct Annotation: Sendable, Equatable {
    let id: Int64
    let bkId: Int
    let context: String
    let note: String?
}
enum AnnotationEvent: Sendable { case changed }
enum AnnotationNodeKind: Sendable { case root, book, annotation }
final class AnnotationNode: Sendable {
    let kind: AnnotationNodeKind
    let children: [AnnotationNode]
    let annotation: Annotation?
    init(_ kind: AnnotationNodeKind, children: [AnnotationNode] = [], annotation: Annotation? = nil) {
        self.kind = kind; self.children = children; self.annotation = annotation
    }
}
final class SQLiteDatabase: Sendable { let label: String; init(_ label: String) { self.label = label } }
final class SyncPendingStore: Sendable {}
struct SQLiteRow: Sendable {}
enum AnnotationLocalEditorError: Error { case retired, noConnection }

final class AnnotationRepository: Sendable {
    private struct State: Sendable {
        var db: SQLiteDatabase?
        var syncPendingStore: SyncPendingStore?
        var dbURL: URL?
        var localEditorLifetime = AnnotationLocalEditorLifetime()
    }
    private let state = Mutex(State())
    init() { replace("profile-a") }
    var db: SQLiteDatabase? { state.withLock { $0.db } }
    func replace(_ name: String) {
        state.withLock {
            $0.localEditorLifetime.retire()
            $0.localEditorLifetime = AnnotationLocalEditorLifetime()
            $0.db = SQLiteDatabase(name)
            $0.syncPendingStore = SyncPendingStore()
            $0.dbURL = URL(fileURLWithPath: "/controlled/" + name + "/Annotations.sqlite")
        }
    }
    func disconnect() {
        state.withLock { $0.localEditorLifetime.retire(); $0.db = nil; $0.syncPendingStore = nil }
    }
    func retire() { state.withLock { $0.localEditorLifetime.retire() } }
    func makeAnnotation(from row: SQLiteRow, tags: [String]) -> Annotation {
        Annotation(id: -1, bkId: -1, context: "", note: nil)
    }
    /* ORIGINAL_CAPTURE_CONNECTION */
}
final class ReadGate: @unchecked Sendable {
    private let condition = NSCondition()
    private var values: [[Annotation]] = []
    private var open = Set<Int>()
    private var next = 0
    private var ended = 0
    private var requested: [Int?] = []
    private var error: String?
    func configure(_ rows: [[Annotation]], held: Set<Int> = []) {
        condition.lock(); defer { condition.unlock() }
        precondition(next == ended, "previous reads still blocked")
        values = rows; open = Set(rows.indices).subtracting(held)
        next = 0; ended = 0; requested = []; error = nil
    }
    func read(_ book: Int?) -> [Annotation] {
        condition.lock(); defer { condition.unlock() }
        let index = next; next += 1; requested.append(book); condition.broadcast()
        guard index < values.count else {
            error = "unplanned read \(index)"; ended += 1; return []
        }
        while !open.contains(index) { condition.wait() }
        ended += 1
        return values[index]
    }
    func release(_ index: Int) { condition.lock(); open.insert(index); condition.broadcast(); condition.unlock() }
    func releaseAll() { condition.lock(); open = Set(values.indices); condition.broadcast(); condition.unlock() }
    var entered: Int { condition.lock(); defer { condition.unlock() }; return next }
    var completed: Int { condition.lock(); defer { condition.unlock() }; return ended }
    var bookArguments: [Int?] { condition.lock(); defer { condition.unlock() }; return requested }
    var fixtureError: String? { condition.lock(); defer { condition.unlock() }; return error }
}
final class AnnotationStore: @unchecked Sendable {
    static let shared = AnnotationStore()
    let events = PassthroughSubject<AnnotationEvent, Never>()
    let repository = AnnotationRepository()
    let gate = ReadGate()
    func loadAnnotations(bkId: Int) -> [Annotation] { gate.read(bkId) }
}
final class AnnotationTreeBuilder: @unchecked Sendable {
    static let shared = AnnotationTreeBuilder()
    let gate = ReadGate()
    private let enabledState = Mutex(false)
    var enabled: Bool {
        get { enabledState.withLock { $0 } }
        set { enabledState.withLock { $0 = newValue } }
    }
    func currentRootNode() -> AnnotationNode? {
        guard enabled else { return nil }
        let rows = gate.read(nil)
        let books = Dictionary(grouping: rows, by: \.bkId).keys.sorted().map { id in
            AnnotationNode(.book, children: rows.filter { $0.bkId == id }.map {
                AnnotationNode(.annotation, annotation: $0)
            })
        }
        return AnnotationNode(.root, children: books)
    }
}
extension String {
    // Normalization is an explicit boundary; tests use plain ASCII strings.
    func normalizeArabic(_ preserve: Bool) -> String { self }
}

struct FixtureFailure: Error { let reason: String }
@main
@MainActor
struct BookAnnotationsLifetimeControls {
    static var checks = 0
    static var failures: [String] = []
    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        checks += 1
        if !condition() { failures.append(message) }
    }
    static func wait(_ description: String, until body: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !body() {
            if Date() > deadline { throw FixtureFailure(reason: "timeout: " + description) }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
    static func note(_ id: Int64, book: Int = 1, text: String = "source", note: String? = nil) -> Annotation {
        Annotation(id: id, bkId: book, context: text, note: note)
    }
    static func ids(_ vm: BookAnnotationsViewModel) -> [Int64] { vm.bookAnnotations.map(\.id) }
    static func main() async {
        let name = CommandLine.arguments.dropFirst().first ?? ""
        let store = AnnotationStore.shared
        let tree = AnnotationTreeBuilder.shared
        let vm = BookAnnotationsViewModel(bookId: 1)
        var fixtureFailure: String?
        do {
            switch name {
            case "current-store":
                store.gate.configure([[note(1), note(2)]])
                await vm.loadBookAnnotations(bookId: 1)
                check(ids(vm) == [1,2], "current rows")
                check(vm.filteredAnnotations == vm.bookAnnotations, "current unfiltered projection")
                check(vm.hasLoaded && vm.bookId == 1, "loaded current book")
                check(store.gate.bookArguments == [1], "original store argument")
            case "current-empty":
                store.gate.configure([[]])
                await vm.loadBookAnnotations(bookId: 1)
                check(vm.hasLoaded, "empty is still a completed current read")
                check(ids(vm).isEmpty && vm.filteredAnnotations.isEmpty, "empty arrays")
            case "tree-route":
                tree.enabled = true; tree.gate.configure([[note(1), note(2)]])
                store.gate.configure([])
                await vm.loadBookAnnotations(bookId: 1)
                check(ids(vm) == [1,2] && vm.hasLoaded, "original book tree path")
                check(store.gate.entered == 0, "no duplicate store read")
            case "tree-miss-fallback":
                tree.enabled = true; tree.gate.configure([[note(9, book: 2)]])
                store.gate.configure([[note(1)]])
                await vm.loadBookAnnotations(bookId: 1)
                check(ids(vm) == [1], "wrong tree book is not adopted")
                check(store.gate.bookArguments == [1], "original fallback")
            case "reverse-same", "reverse-empty-new", "reverse-empty-old", "reverse-tree", "reverse-different":
                let isTree = name == "reverse-tree"
                let different = name == "reverse-different"
                let oldRows = name == "reverse-empty-old" ? [] : [note(1)]
                let newRows = name == "reverse-empty-new" ? [] : [note(2, book: different ? 2 : 1)]
                let gate = isTree ? tree.gate : store.gate
                tree.enabled = isTree; gate.configure([oldRows,newRows], held:[0,1])
                let old = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("old read entered") { gate.entered == 1 }
                let new = Task { await vm.loadBookAnnotations(bookId: different ? 2 : 1) }
                try await wait("new read entered") { gate.entered == 2 }
                gate.release(1); await new.value
                check(vm.bookAnnotations == newRows && vm.hasLoaded, "new result published")
                gate.release(0); await old.value
                check(vm.bookAnnotations == newRows, "older completion cannot replace newest result")
                check(vm.filteredAnnotations == newRows, "older completion cannot replace filtered projection")
                check(vm.bookId == (different ? 2 : 1), "current book identity retained")
            case "cancel-before-entry":
                store.gate.configure([[note(3, book: 2)]])
                let task = Task { await vm.loadBookAnnotations(bookId: 2) }
                task.cancel(); await task.value
                check(store.gate.entered == 0, "cancelled request does not fetch")
                check(vm.bookId == 1 && !vm.hasLoaded, "cancelled request does not claim book")
                check(ids(vm).isEmpty && vm.filteredAnnotations.isEmpty, "cancelled request does not publish")
            case "cancel-during":
                store.gate.configure([[note(3)]],held:[0])
                let task = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("cancel read entered") { store.gate.entered == 1 }
                task.cancel(); store.gate.release(0); await task.value
                check(!vm.hasLoaded, "cancelled completion is not accepted")
                check(ids(vm).isEmpty && vm.filteredAnnotations.isEmpty, "cancelled rows suppressed")
            case "cancel-current-refresh-preserves":
                store.gate.configure([[note(1)]])
                await vm.loadBookAnnotations(bookId: 1)
                store.gate.configure([[note(2)]],held:[0])
                let task = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("refresh entered") { store.gate.entered == 1 }
                task.cancel(); store.gate.release(0); await task.value
                check(ids(vm) == [1] && vm.hasLoaded, "accepted rows survive cancelled same-book refresh")
            case "cancelled-new-does-not-revive-old":
                store.gate.configure([[note(1)],[note(2)]],held:[0,1])
                let old = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("old entered") { store.gate.entered == 1 }
                let new = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("new entered") { store.gate.entered == 2 }
                new.cancel(); store.gate.release(1); await new.value
                store.gate.release(0); await old.value
                check(ids(vm).isEmpty && !vm.hasLoaded, "cancelled newest read does not reinstate superseded rows")
            case "cancelled-entry-does-not-retire-live":
                store.gate.configure([[note(1)],[note(2,book:2)]],held:[0])
                let live = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("live entered") { store.gate.entered == 1 }
                let cancelled = Task { await vm.loadBookAnnotations(bookId: 2) }
                cancelled.cancel(); await cancelled.value
                store.gate.release(0); await live.value
                check(ids(vm) == [1] && vm.bookId == 1 && vm.hasLoaded, "unentered cancellation leaves live owner intact")
                check(store.gate.entered == 1, "cancelled second request did not fetch")
            case "book-change", "book-aba":
                store.gate.configure([[note(1)]],held:[0])
                let task = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("book read entered") { store.gate.entered == 1 }
                vm.bookId = 2
                if name == "book-aba" { vm.bookId = 1 }
                store.gate.release(0); await task.value
                check(ids(vm).isEmpty && !vm.hasLoaded, "retired book request cannot publish")
                check(vm.bookId == (name == "book-aba" ? 1 : 2), "external book identity retained")
            case "book-change-clears-old":
                store.gate.configure([[note(1)]])
                await vm.loadBookAnnotations(bookId: 1)
                vm.scrollPositionId = 1
                vm.bookId = 2
                check(ids(vm).isEmpty && vm.filteredAnnotations.isEmpty, "new book does not display previous book rows")
                check(!vm.hasLoaded && vm.scrollPositionId == nil, "new book has no old load/scroll claim")
            case "same-book-assignment-preserves":
                store.gate.configure([[note(1)]])
                await vm.loadBookAnnotations(bookId: 1)
                vm.scrollPositionId = 1
                vm.bookId = 1
                check(ids(vm) == [1] && vm.hasLoaded && vm.scrollPositionId == 1, "same book assignment is not invalidation")
            case "owner-replaced", "owner-retired", "owner-disconnected", "owner-same-path-reopened":
                store.gate.configure([[note(1)]],held:[0])
                let task = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("owner read entered") { store.gate.entered == 1 }
                switch name {
                case "owner-replaced": store.repository.replace("profile-b")
                case "owner-retired": store.repository.retire()
                case "owner-disconnected": store.repository.disconnect()
                default: store.repository.replace("profile-a")
                }
                store.gate.release(0); await task.value
                check(ids(vm).isEmpty && vm.filteredAnnotations.isEmpty && !vm.hasLoaded,
                      "old original connection lifetime cannot publish")
            case "disconnected-cached-tree":
                store.repository.disconnect()
                tree.enabled = true; tree.gate.configure([[note(1)]])
                await vm.loadBookAnnotations(bookId: 1)
                check(!vm.hasLoaded && ids(vm).isEmpty, "cached tree is not current disconnected-store ownership")
                check(tree.gate.entered == 0, "no read admitted without original connection")
            case "owner-new-current":
                store.repository.replace("profile-b")
                store.gate.configure([[note(2)]])
                await vm.loadBookAnnotations(bookId: 1)
                check(ids(vm) == [2] && vm.hasLoaded, "real new owner can load independently")
            case "filter-current-query":
                store.gate.configure([[note(1,text:"needle source"),note(2,text:"other"),note(3,note:"needle note")]],held:[0])
                let task = Task { await vm.loadBookAnnotations(bookId: 1) }
                try await wait("filter read entered") { store.gate.entered == 1 }
                vm.searchText = "needle"
                store.gate.release(0); await task.value
                check(ids(vm) == [1,2,3], "full current rows preserved")
                check(vm.filteredAnnotations.map(\.id) == [1,3], "current query applied on completion")
                vm.searchText = ""
                check(vm.filteredAnnotations == vm.bookAnnotations, "original empty-query reset")
            case "event-reload":
                store.gate.configure([[note(4)]])
                store.events.send(.changed)
                try await wait("actual Combine reload") { vm.hasLoaded }
                check(ids(vm) == [4] && vm.bookId == 1, "original store event reaches original load")
                check(store.gate.bookArguments == [1], "event uses current book")
            default: throw FixtureFailure(reason: "unknown case: " + name)
            }
            if let e = store.gate.fixtureError ?? tree.gate.fixtureError { throw FixtureFailure(reason:e) }
            check(store.gate.entered == store.gate.completed, "no pending store reads")
            check(tree.gate.entered == tree.gate.completed, "no pending tree reads")
        } catch { fixtureFailure = String(describing:error) }
        store.gate.releaseAll(); tree.gate.releaseAll()
        let status = fixtureFailure != nil ? "FIXTURE_ERROR" : failures.isEmpty ? "PASS" : "FAIL"
        let payload: [String:Any] = ["case":name,"status":status,"assertions":checks,"failures":failures,
                                    "fixture_error":fixtureFailure ?? "",
                                    "store_reads":store.gate.entered,"tree_reads":tree.gate.entered]
        let data = try! JSONSerialization.data(withJSONObject:payload,options:[.sortedKeys])
        print(String(data:data,encoding:.utf8)!)
        exit(fixtureFailure != nil ? 2 : failures.isEmpty ? 0 : 1)
    }
}
