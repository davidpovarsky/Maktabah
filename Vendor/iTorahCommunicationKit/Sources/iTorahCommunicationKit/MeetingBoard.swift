#if canImport(iTorahBoardApple) && (os(iOS) || os(macOS))
import SwiftUI
import CryptoKit
@preconcurrency import LiveKit
import iTorahBoardKit
import iTorahBoardApple

private final class BoardWake: NSObject, RoomDelegate, @unchecked Sendable {
    static let topic = "itorah.board.refresh.v1"
    let events = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    func room(_ room: Room, participant: RemoteParticipant?, didReceiveData data: Data,
              forTopic topic: String, encryptionType: EncryptionType) {
        guard topic == Self.topic, participant != nil, data == Data([1]) else { return }
        events.continuation.yield(())
    }
    func room(_ room: Room, didCompleteReconnectWithMode reconnectMode: ReconnectMode) {
        events.continuation.yield(())
    }
}

private struct BoardList: Decodable, Sendable { let boardIDs: [String] }
private struct Snapshot: Decodable, Sendable { let document: BoardDocument; let canEdit: Bool }
private struct Share: Encodable { let document: BoardDocument }
private struct Ack: Decodable, Sendable { let revision: Int; let operationID: String }
private struct Asset: Codable, Sendable { let hash: String; let mimeType: String; let data: Data }
private struct Uploaded: Decodable, Sendable { let hash: String }
private struct BoardDelta: Decodable, Sendable {
    struct Change: Decodable, Sendable { let revision: Int; let operation: BoardOperation }
    let changes: [Change]
    let revision: Int
    let canEdit: Bool
}

@available(iOS 27, macOS 27, *)
@MainActor
struct MeetingBoardEntry: View {
    let api: MeetingChatAPIClient
    let roomID: String
    let identity: String
    let room: Room?
    @State private var showing = false
    @Environment(\.locale) private var locale
    var body: some View {
        Button { showing = true } label: {
            Label(locale.language.languageCode?.identifier == "he" ? "לוחות" : "Boards",
                  systemImage: "rectangle.and.pencil.and.ellipsis")
        }
        .padding(8)
        .sheet(isPresented: $showing) {
            MeetingBoardPanel(api: api, roomID: roomID, identity: identity, room: room)
        }
    }
}

@available(iOS 27, macOS 27, *)
@MainActor
private struct MeetingBoardPanel: View {
    let api: MeetingChatAPIClient
    let roomID: String
    let identity: String
    let room: Room?
    @State private var ids: [String] = []
    @State private var session: BoardPaperSession?
    @State private var isHost = false
    @State private var saving = false
    @State private var failed = false
    @State private var pending: BoardOperation?
    @State private var permitted = false
    @State private var conflict = false
    @State private var confirmDiscard = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    private func t(_ en: String, _ he: String) -> String {
        locale.language.languageCode?.identifier == "he" ? he : en
    }

    var body: some View {
        NavigationStack {
            VStack {
                if conflict, let pending, let bytes = try? JSONEncoder().encode(pending) {
                    Label(t("Edit conflict", "התנגשות בעריכה"), systemImage: "exclamationmark.triangle")
                    ShareLink(item: String(decoding: bytes, as: UTF8.self)) {
                        Label(t("Export draft", "ייצוא טיוטה"), systemImage: "square.and.arrow.up")
                    }
                } else if failed { Label(t("Sync failed", "הסנכרון נכשל"), systemImage: "exclamationmark.triangle") }
                if let session {
                    BoardPaperEditor(session: session)
                        .disabled(saving || conflict || (session.editable && !permitted))
                } else {
                    List {
                        if isHost {
                            Button(t("Share new board", "שיתוף לוח חדש")) {
                                Task { await perform { try await create() } }
                            }
                        }
                        ForEach(ids, id: \.self) { id in
                            Button(id) { Task { await perform { try await load(id) } } }
                        }
                    }.disabled(saving)
                }
            }
            .navigationTitle(t("Boards","לוחות"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Close","סגירה")) {
                        if session == nil { dismiss() } else { session = nil; pending = nil }
                    }.disabled(saving || (session?.changeCount ?? 0) > 0)
                }
                if let session, session.editable {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(t("Save","שמירה")) { Task { await perform { try await save(session) } } }
                            .disabled(saving || !permitted)
                    }
                    ToolbarItem {
                        Button(t("Discard","ביטול שינויים"),role: .destructive) {
                            confirmDiscard = true
                        }.disabled(saving)
                    }
                }
            }
        }
        .interactiveDismissDisabled(session != nil || saving)
        .confirmationDialog(t("Discard changes?", "לבטל שינויים?"), isPresented: $confirmDiscard) {
            Button(t("Discard","ביטול שינויים"), role: .destructive) {
                session = nil; pending = nil; conflict = false; failed = false
            }
        }
        .task {
            let relay = BoardWake()
            room?.add(delegate: relay)
            let poll = Task {
                while !Task.isCancelled {
                    relay.events.continuation.yield(())
                    try await Task.sleep(for: .seconds(3))
                }
            }
            defer {
                poll.cancel()
                relay.events.continuation.finish()
                room?.remove(delegate: relay)
            }
            for await _ in relay.events.stream {
                guard !Task.isCancelled else { return }
                if !saving {
                    do {
                        if let current = session {
                            try await load(current.base.id, refreshing: current)
                        } else {
                            let state = try await api.roomState(roomID: roomID)
                            isHost = state.member.role == "host" && state.permits(roomID: roomID, identity: identity)
                            ids = try await api.request(roomID: roomID, segments: ["boards"], as: BoardList.self).boardIDs
                        }
                    } catch let error as MeetingChatFailure where error.terminalSession {
                        session = nil; pending = nil; ids = []; permitted = false; dismiss(); return
                    } catch { if !Task.isCancelled { failed = true } }
                }
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
            }
        }
    }

    private func perform(_ action: () async throws -> Void) async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do { try await action(); failed = false } catch { failed = true }
    }

    private func announce() {
        guard let room, room.connectionState == .connected else { return }
        Task {
            try? await room.localParticipant.publish(data: Data([1]),
                options: DataPublishOptions(topic: BoardWake.topic, reliable: false))
        }
    }

    private func create() async throws {
        let doc = BoardDocument(id: UUID().uuidString.lowercased(),accountID: identity,
                                workspaceID: roomID,ownerID: identity)
        let _: Snapshot = try await api.request(roomID: roomID, segments: ["boards",doc.id,"share"],
                                                body: JSONEncoder().encode(Share(document: doc)), as: Snapshot.self)
        announce()
        try await load(doc.id)
    }

    private func load(_ id: String, refreshing old: BoardPaperSession? = nil) async throws {
        guard UUID(uuidString: id) != nil else { throw BoardFailure.invalidScope }
        let path = ["boards",id]
        let result = try await api.request(roomID: roomID, segments: path, as: Snapshot.self)
        let board = result.document
        guard board.workspaceID == roomID, board.id == id else { throw BoardFailure.invalidScope }
        try board.validate()
        if let old {
            guard session === old, !saving else { return }
            permitted = result.canEdit
            guard old.changeCount == 0, board.revision > old.base.revision || result.canEdit != old.editable else { return }
        }
        var files: [String: Data] = [:]
        for item in board.elements where item.kind == "image" {
            guard case .string(let hash) = item.properties["assetHash"], files[hash] == nil else { continue }
            let asset = try await api.request(roomID: roomID, segments: path + ["assets",hash], as: Asset.self)
            guard asset.hash == hash, asset.data.count <= 262144,
                  SHA256.hash(data: asset.data).map({ String(format: "%02x",$0) }).joined() == hash
            else { throw BoardFailure.malformed }
            files[hash] = asset.data
        }
        if let old {
            guard session === old, !saving, old.changeCount == 0 else { return }
        }
        session = try BoardPaperSession(document: board, editable: result.canEdit, assets: files)
        permitted = result.canEdit
        pending = nil
        conflict = false
    }

    private func reconcile(_ original: BoardOperation, base: BoardDocument) async throws -> BoardOperation {
        var board = base
        var local = original
        var target: Int?
        repeat {
            let delta = try await api.request(roomID: roomID, segments: ["boards",base.id,"operations"],
                query: [URLQueryItem(name: "after",value: String(board.revision))], as: BoardDelta.self)
            if target == nil { target = delta.revision }
            guard delta.canEdit, !delta.changes.isEmpty, delta.revision >= (target ?? 0) else {
                throw BoardFailure.conflict
            }
            for change in delta.changes {
                guard change.revision == board.revision + 1 else { throw BoardFailure.conflict }
                local = try local.rebased(over: change.operation, in: board)
                board = try board.applying(change.operation, editableKinds: BoardDocument.portableKinds)
                if board.revision == target { return local }
            }
        } while board.revision < (target ?? 0)
        throw BoardFailure.conflict
    }

    private func save(_ current: BoardPaperSession) async throws {
        guard session === current, permitted else { throw BoardFailure.invalidScope }
        let base = current.base
        let draft = try await current.draft()
        let original = Dictionary(uniqueKeysWithValues: base.elements.map { ($0.id,$0) })
        let kept = Set(draft.document.elements.map(\.id))
        let upsert = draft.document.elements.filter { original[$0.id] != $0 }
        let remove = base.elements.map(\.id).filter { !kept.contains($0) }
        guard !upsert.isEmpty || !remove.isEmpty else { return }
        let path = ["boards",base.id]
        for (hash,data) in draft.assets {
            guard data.count <= 262144 else { throw BoardFailure.tooLarge }
            let asset = Asset(hash: hash, mimeType: "image/png", data: data)
            let receipt = try await api.request(roomID: roomID, segments: path + ["assets",hash],
                                                body: JSONEncoder().encode(asset), as: Uploaded.self)
            guard receipt.hash == hash else { throw BoardFailure.malformed }
        }
        let operation = BoardOperation(operationID: UUID().uuidString.lowercased(),boardID: base.id,
                                       expectedRevision: base.revision,upsert: upsert,remove: remove)
        if pending?.upsert != upsert || pending?.remove != remove { pending = operation }
        guard var op = pending else { throw BoardFailure.conflict }
        _ = try base.applying(operation, editableKinds: BoardDocument.portableKinds)
        func commit(_ edit: BoardOperation) async throws -> Ack {
            let body = try JSONEncoder().encode(edit)
            guard body.count <= 524288 else { throw BoardFailure.tooLarge }
            return try await api.request(roomID: roomID, segments: path + ["operations"], body: body, as: Ack.self)
        }
        let ack: Ack
        do { ack = try await commit(op) }
        catch let failure as MeetingChatFailure where failure.safeCode == "board_conflict" {
            op.expectedRevision = base.revision
            do { op = try await reconcile(op, base: base) }
            catch BoardFailure.conflict { conflict = true; throw BoardFailure.conflict }
            pending = op
            ack = try await commit(op)
        }
        guard ack.operationID == op.operationID, ack.revision == op.expectedRevision + 1 else { throw BoardFailure.conflict }
        announce()
        try await load(base.id)
    }
}
#endif
