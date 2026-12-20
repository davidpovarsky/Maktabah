#if canImport(iTorah3DApple) && canImport(iTorahBoardApple) && (os(iOS) || os(macOS))
import SwiftUI
import UniformTypeIdentifiers
import iTorahBoardKit
import iTorah3DKit
import iTorah3DApple
@preconcurrency import LiveKit

final class CameraFeed: NSObject, RoomDelegate, @unchecked Sendable {
    static let topic = "itorah.scene.camera.v1"
    static func accepts(_ value: SceneCamera, from sender: String, presenter: String,
                        sceneID: String?, following: Bool) -> Bool {
        following && !presenter.isEmpty && sender == presenter && value.sceneID == sceneID
    }
    let incoming = AsyncStream<(String,SceneCamera)>.makeStream(bufferingPolicy: .bufferingNewest(1))
    func room(_ room: Room, participant: RemoteParticipant?, didReceiveData data: Data,
              forTopic topic: String, encryptionType: EncryptionType) {
        guard topic == Self.topic, data.count <= 2048, let sender = participant?.identity?.stringValue,
              let value = try? JSONDecoder().decode(SceneCamera.self,from: data),
              (0...86400).contains(value.time), [value.position,value.target].allSatisfy({
                  $0.count == 3 && $0.allSatisfy { abs($0) <= 100000 }
              }) else { return }
        incoming.continuation.yield((sender,value))
    }
}

@available(iOS 27, macOS 27, *)
@MainActor struct MeetingSceneEntry: View {
    let api: MeetingChatAPIClient
    let roomID, identity: String
    let room: Room?
    @State private var showing = false
    var body: some View {
        Button { showing = true } label: { Label("המחשות",systemImage: "cube") }
            .sheet(isPresented: $showing) {
                ScenePanel(api: api,roomID: roomID,identity: identity,room: room)
            }
    }
}

@available(iOS 27, macOS 27, *)
@MainActor private struct ScenePanel: View {
    let api: MeetingChatAPIClient
    let roomID, identity: String
    let room: Room?
    @Environment(\.dismiss) private var dismiss
    @State private var ids: [String] = []
    @State private var base: Scene3D?
    @State private var draft: Scene3D?
    @State private var importCandidate: Scene3D?
    @State private var camera: SceneCamera?
    @State private var presenter = ""
    @State private var host = false
    @State private var editable = false
    @State private var follow = false
    @State private var broadcast = false
    @State private var importing = false
    @State private var busy = false
    @State private var failed = false
    @State private var conflict = false
    @State private var pending: BoardOperation?
    @State private var undo: Scene3D?
    private var dirty: Bool { draft != base }

    var body: some View {
        NavigationStack {
            VStack {
                if conflict || failed {
                    Label(conflict ? "התנגשות בעריכה" : "הסנכרון נכשל",systemImage: "exclamationmark.triangle")
                }
                if let draft {
                    if editable {
                        Torah3DEditor(scene: Binding(get: { self.draft ?? draft }, set: { self.draft = $0 }),
                                      camera: $camera).disabled(busy || pending != nil || conflict)
                    } else { Torah3DViewer(scene: draft,camera: $camera) }
                    HStack {
                        if presenter == identity { Toggle("שידור מצלמה",isOn: $broadcast) }
                        else { Toggle("מעקב",isOn: $follow) }
                        if let undo, editable && !dirty {
                            Button("ביטול עריכה") { self.draft = undo }
                        }
                        if dirty {
                            Button("שמירה") { perform { try await save() } }.disabled(!editable || conflict)
                            Button("ויתור על שינויים",role: .destructive) {
                                self.draft = base; pending = nil; conflict = false
                            }
                        }
                    }.disabled(busy).padding()
                } else {
                    List {
                        if host {
                            Button("בחירת המחשה") { importing = true }
                            if let candidate = importCandidate {
                                Torah3DViewer(scene: candidate).frame(height: 250)
                                Button("שיתוף בחדר") { perform { try await share(candidate) } }
                            }
                        }
                        ForEach(ids,id: \.self) { id in
                            Button(id) { perform { try await read(id) } }
                        }
                    }.disabled(busy)
                }
            }
            .navigationTitle("המחשות")
            .toolbar {
                Button("סגירה") { dismiss() }.disabled(dirty || busy)
            }
        }
        .interactiveDismissDisabled(dirty || busy)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            importCandidate = nil
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let data = try handle.read(upToCount: 8388609) ?? Data()
                importCandidate = try Scene3D(document: .read(data))
            } catch { failed = true }
        }
        .task { await listen() }
        .task { await cameras() }
        .task(id: broadcast && presenter == identity) {
            var last: SceneCamera?
            while broadcast && presenter == identity && !Task.isCancelled {
                if let camera, camera != last, let data = try? JSONEncoder().encode(camera) {
                    try? await room?.localParticipant.publish(data: data,
                        options: DataPublishOptions(topic: CameraFeed.topic,reliable: false))
                    last = camera
                }
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
        }
    }

    private func cameras() async {
        let feed = CameraFeed()
        room?.add(delegate: feed)
        defer { room?.remove(delegate: feed); feed.incoming.continuation.finish() }
        for await (sender,value) in feed.incoming.stream {
            if CameraFeed.accepts(value,from: sender,presenter: presenter,sceneID: draft?.document.id,following: follow) {
                camera = value
            }
        }
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { try await action(); failed = false } catch { failed = true }
        }
    }

    private func listen() async {
        let wake = BoardWake()
        room?.add(delegate: wake)
        let timer = Task {
            while !Task.isCancelled {
                wake.events.continuation.yield(())
                try await Task.sleep(for: .seconds(3))
            }
        }
        defer { timer.cancel(); room?.remove(delegate: wake); wake.events.continuation.finish() }
        for await _ in wake.events.stream {
            guard !busy else { continue }
            do {
                let state = try await api.roomState(roomID: roomID)
                guard state.permits(roomID: roomID,identity: identity) else { dismiss(); return }
                host = state.member.role == "host"
                presenter = state.presenterIdentity
                if let base { try await read(base.document.id,refresh: true) }
                else {
                    ids = try await api.request(roomID: roomID,segments: ["boards"],as: BoardList.self).sceneIDs ?? []
                }
            } catch let e as MeetingChatFailure where e.terminalSession { dismiss(); return }
            catch { failed = true; editable = false; presenter = ""; host = false }
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
        }
    }

    private func read(_ id: String, refresh: Bool = false) async throws {
        guard UUID(uuidString: id) != nil else { throw BoardFailure.invalidScope }
        let r = try await api.request(roomID: roomID,segments: ["boards",id],as: Snapshot.self)
        guard r.document.id == id, r.document.workspaceID == roomID else { throw BoardFailure.invalidScope }
        if refresh && (busy || base?.document.id != id) { return }
        let scene = try Scene3D(document: r.document)
        editable = r.canEdit
        if dirty {
            if let pending, let base, try base.applying(pending) == scene {
                self.pending = nil
            } else {
                conflict = scene != base
                return
            }
        }
        if scene != base { undo = nil; base = scene; draft = scene }
        failed = false
    }

    private func share(_ source: Scene3D) async throws {
        var doc = source.document
        doc.id = UUID().uuidString.lowercased()
        doc.revision = 0
        doc.accountID = identity; doc.workspaceID = roomID; doc.ownerID = identity
        let _: Snapshot = try await api.request(roomID: roomID,segments: ["boards",doc.id,"share"],
            body: JSONEncoder().encode(Share(document: doc)),as: Snapshot.self)
        importCandidate = nil
        try await read(doc.id)
        await announce()
    }

    private func save() async throws {
        guard let base, let draft, editable else { throw BoardFailure.invalidScope }
        let op = try pending ?? draft.operation(from: base,operationID: UUID().uuidString.lowercased())
        pending = op
        let next = try base.applying(op)
        let ack = try await api.request(roomID: roomID,segments: ["boards",op.boardID,"operations"],
                                       body: JSONEncoder().encode(op),as: Ack.self)
        guard ack.operationID == op.operationID, ack.revision == next.document.revision else { throw BoardFailure.conflict }
        var previous = base.document
        previous.revision = ack.revision
        undo = try Scene3D(document: previous)
        self.base = next; self.draft = next; pending = nil
        await announce()
    }

    private func announce() async {
        try? await room?.localParticipant.publish(data: Data([1]),
            options: DataPublishOptions(topic: BoardWake.topic,reliable: false))
    }
}
#endif
