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

/// The notes of this device, and the queue that the original keeps with them for iCloud.
protocol NotesSyncStore: AnyObject {
    func annotations(ids: [String]) throws -> [Annotation]
    /// Record names with the second in which each was put in the queue.
    func queue(_ operation: NotesSyncOperation) throws -> [String: Int64]
    func queueEverything() throws
    func removeFromQueue(_ ids: [String], _ operation: NotesSyncOperation) throws
    func apply(saves: [Annotation], deletes: [String]) throws
}

struct NotesSyncState: Codable, Equatable, Sendable {
    var cursor = ""
    /// Which library file the places were looked for in.
    var library = ""
    /// Records without a certain place in this library. They wait on the server for one that has it.
    var missing: Set<String> = []
    /// Notes deleted while iCloud was not used, for the day it is used again.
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

        let deletions = try store.queue(.delete).map { id, queued in
            NotesSyncRecord(id: id, modified: Self.deletionTime(queued), content: .deleted)
        }
        try await send(deletions, .delete, &state)

        let queued = Array(try store.queue(.upload).keys)
        let annotations = try store.annotations(ids: queued)
        let found = Set(annotations.compactMap(\.ckRecordId))
        try store.removeFromQueue(queued.filter { !found.contains($0) }, .upload)
        let uploads = annotations.compactMap { annotation -> NotesSyncRecord? in
            guard let id = annotation.ckRecordId, (annotation.note?.utf16.count ?? 0) <= Self.maxNoteLetters,
                  resolver.canBeSent(annotation) else { return nil }
            return NotesSyncRecord(id: id, modified: Self.milliseconds(annotation.lastModified),
                                   content: .written(annotation, bookTitle: resolver.title(of: annotation)))
        }
        try await send(uploads, .upload, &state)
    }

    private func send(_ records: [NotesSyncRecord], _ operation: NotesSyncOperation, _ state: inout NotesSyncState) async throws {
        for start in stride(from: 0, to: records.count, by: Self.batch) {
            let group = Array(records[start ..< min(start + Self.batch, records.count)])
            let later = try await server.push(group)
            try Task.checkCancellation()
            var done = group.map(\.id)
            if operation == .upload {
                // What the learner changed while it was sent waits for the next time.
                let now = try local(done)
                done = group.filter { record in
                    guard case let .written(sent, _) = record.content else { return true }
                    return now[record.id] == sent
                }.map(\.id)
            } else {
                state.deleted.formUnion(done)
            }
            try store.removeFromQueue(done, operation)
            try take(later.compactMap { $0 }, &state)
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
        var saves: [Annotation] = [], deletes: [String] = [], restored: [String] = []

        for record in records {
            switch record.content {
            case .deleted:
                state.missing.remove(record.id)
                if let note = local[record.id], Self.milliseconds(note.lastModified) <= record.modified { deletes.append(record.id) }
            case let .written(annotation, bookTitle):
                if let queued = deletions[record.id] {
                    if Self.deletionTime(queued) >= record.modified { continue }
                    restored.append(record.id)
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

        try store.removeFromQueue(restored, .delete)
        if !saves.isEmpty || !deletes.isEmpty { try store.apply(saves: saves, deletes: deletes) }
        try store.removeFromQueue(deletes, .upload)
        state.deleted.formUnion(deletes)
        state.deleted.subtract(saves.compactMap(\.ckRecordId))
    }

    /// The original keeps seconds.
    static func milliseconds(_ seconds: Int64?) -> Int64 { (seconds ?? 0) * 1000 }

    /// The end of the second, or a deletion would lose to a change of the same second.
    private static func deletionTime(_ seconds: Int64) -> Int64 { seconds * 1000 + 999 }
}
