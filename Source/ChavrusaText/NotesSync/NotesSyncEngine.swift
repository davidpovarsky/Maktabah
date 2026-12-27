import Foundation

// Keeps the notes alike on all the devices of the learner, through the iTorah sync server. The protocol is in
// docs/PROTOCOL.md of itorah-sync-server; src/sync.py of maayanot-linux is the other side.

struct NotesSyncRecord: Sendable {
    enum Content: Sendable {
        case deleted
        case written(Annotation, bookTitle: String?)
    }

    let id: String
    /// Milliseconds. The later change of a note wins.
    let modified: Int64
    let content: Content
}

struct NotesSyncPage: Sendable {
    let records: [NotesSyncRecord]
    let cursor: String
    let hasMore: Bool
}

enum NotesSyncError: Error, Equatable {
    /// The learner has to sign in again.
    case signedOut
    /// The server doesn't know the place in the changes anymore, and everything has to be asked again.
    case cursorExpired
    case server(code: String, status: Int)
    /// The notes are closed now, as when the app goes to the background.
    case notesUnavailable
}

protocol NotesSyncServer: Sendable {
    func changes(after cursor: String) async throws -> NotesSyncPage
    /// For each record, the later one that the server has, or nil when it took this one.
    func push(_ records: [NotesSyncRecord]) async throws -> [NotesSyncRecord?]
}

enum NotesSyncOperation: String, Sendable { case upload, delete }

struct NotesSyncItem: Equatable, Sendable {
    let change: Int64
    let modified: Int64
    var verifyPlace = false
}

/// The notes of this device, and their independent iTorah queue.
protocol NotesSyncStore: AnyObject {
    func annotations(ids: [String]) throws -> [Annotation]
    func queue(_ operation: NotesSyncOperation) throws -> [String: NotesSyncItem]
    func queueEverything() throws
    func acknowledge(_ items: [String: NotesSyncItem]) throws
    func apply(saves: [Annotation], deletes: [String: Int64]) throws
}

struct NotesSyncState: Codable, Equatable, Sendable {
    var cursor = ""
    /// Which library file the places were looked for in.
    var library = ""
    /// Records without a certain place in this library. They wait on the server for one that has it.
    var missing: Set<String> = []
    /// Read only for the upgrade from the old shared queue.
    var deleted: Set<String> = []
    var needsEverything = true
}

struct NotesSyncEngine {
    static let batch = 100
    /// The server refuses a bigger record, and with it all the others of its group.
    static let maxNoteLetters = 60_000

    let server: any NotesSyncServer
    let store: any NotesSyncStore
    let resolver: AnnotationBookResolver
    /// Called after each step that is complete, so a sync that is cut short goes on from there.
    let save: (NotesSyncState) -> Void

    /// Without a library file (only Sefaria, or before the library opens) notes of its books wait, here and on the server.
    func run(_ start: NotesSyncState, library: String?) async throws {
        var state = start
        state.deleted.removeAll()
        if let library, state.library != library {
            state.library = library
            // Notes that had no place may have one in the new library.
            if !state.missing.isEmpty { state.cursor = "" }
        }
        if state.needsEverything {
            try store.queueEverything()
            state.needsEverything = false
            save(state)
        }

        var hasRestarted = false
        while true {
            let page: NotesSyncPage
            do {
                page = try await server.changes(after: state.cursor)
            } catch NotesSyncError.cursorExpired where !hasRestarted {
                hasRestarted = true
                state.cursor = ""
                try store.queueEverything()
                continue
            }
            // It was turned off meanwhile, and the notes are not this account's to change anymore.
            try Task.checkCancellation()
            try take(page.records, &state)
            // Nothing was looked for in the library that is remembered, so its next opening counts as a new one.
            if library == nil, !state.missing.isEmpty { state.library = "" }
            state.cursor = page.cursor
            save(state)
            if !page.hasMore { break }
        }

        let deletes = try store.queue(.delete)
        let deletions = deletes.map { id, queued in
            NotesSyncRecord(id: id, modified: queued.modified, content: .deleted)
        }
        try await send(deletions, deletes, &state)

        let queued = try store.queue(.upload)
        let annotations = try store.annotations(ids: Array(queued.keys))
        // A CloudKit import between these reads can change which places must be verified.
        let current = try store.queue(.upload)
        let found = Set(annotations.compactMap(\.ckRecordId))
        try store.acknowledge(queued.filter { !found.contains($0.key) })
        let uploads = annotations.compactMap { annotation -> NotesSyncRecord? in
            guard let id = annotation.ckRecordId, let item = queued[id], item == current[id],
                  !item.verifyPlace || resolver.confirmsPlace(annotation),
                  (annotation.note?.utf16.count ?? 0) <= Self.maxNoteLetters,
                  resolver.canBeSent(annotation) else { return nil }
            return NotesSyncRecord(id: id, modified: Self.milliseconds(annotation.lastModified),
                                   content: .written(annotation, bookTitle: resolver.title(of: annotation)))
        }
        try await send(uploads, queued, &state)
    }

    private func send(_ records: [NotesSyncRecord], _ queued: [String: NotesSyncItem], _ state: inout NotesSyncState) async throws {
        for start in stride(from: 0, to: records.count, by: Self.batch) {
            let group = Array(records[start ..< min(start + Self.batch, records.count)])
            let later = try await server.push(group)
            try Task.checkCancellation()
            try take(later.compactMap { $0 }, &state)
            var sent: [String: NotesSyncItem] = [:]
            for record in group { sent[record.id] = queued[record.id] }
            try store.acknowledge(sent)
            save(state)
        }
    }

    private func local(_ ids: [String]) throws -> [String: Annotation] {
        var notes: [String: Annotation] = [:]
        for note in try store.annotations(ids: ids) {
            if let id = note.ckRecordId { notes[id] = note }
        }
        return notes
    }

    /// Puts records of the server in the notes. The later change stays.
    private func take(_ records: [NotesSyncRecord], _ state: inout NotesSyncState) throws {
        guard !records.isEmpty else { return }
        let local = try local(records.map(\.id))
        let deletions = try store.queue(.delete)
        var saves: [Annotation] = [], deletes: [String: Int64] = [:]

        for record in records {
            switch record.content {
            case .deleted:
                state.missing.remove(record.id)
                if let note = local[record.id], Self.milliseconds(note.lastModified) > record.modified { continue }
                deletes[record.id] = record.modified
            case let .written(annotation, bookTitle):
                if let queued = deletions[record.id] {
                    if queued.modified >= record.modified { continue }
                }
                if let note = local[record.id], Self.milliseconds(note.lastModified) > record.modified { continue }
                guard var placed = resolver.resolve(annotation, bookTitle: bookTitle) else {
                    state.missing.insert(record.id)
                    continue
                }
                state.missing.remove(record.id)
                placed.ckRecordId = record.id
                placed.lastModified = record.modified / 1000
                saves.append(placed)
            }
        }

        if !saves.isEmpty || !deletes.isEmpty { try store.apply(saves: saves, deletes: deletes) }
    }

    /// The original keeps seconds.
    static func milliseconds(_ seconds: Int64?) -> Int64 { (seconds ?? 0) * 1000 }
}
