#if os(iOS) && !MAKTABAH_EXTENSION
import SwiftUI
import iTorahCommunicationKit

private final class OtzariaMeetingRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// The navigation owner retains one session as the participant moves between reader tabs.
@MainActor
final class OtzariaReaderMeeting: ObservableObject {
    private struct Grant: Decodable {
        let roomID, identity, sessionToken, admission: String
        let serverURL: URL
        let token, inviteCode: String?
    }
    private struct Media: Decodable { let token, roomID, identity: String; let serverURL: URL }
    private struct Shares: Decodable {
        struct Item: Decodable { let id: String; let anchor: StudyShareAnchor; let recipientIdentity: String? }
        let shares: [Item]
    }
    private let endpoint = URL(string: "https://api.itorah.pp.ua/meetings")!
    private let api = URLSession(configuration: .ephemeral, delegate: OtzariaMeetingRedirectPolicy(), delegateQueue: nil)
    private var grant: Grant?
    private var study: StudySharingTransport?
    private var generation = UUID()
    private var leaving = false
    let session = CommunicationSession()
    @Published private(set) var invite: String?
    @Published private(set) var connected = false
    @Published private(set) var busy = false
    @Published private(set) var failed = false

    private func request(_ path: String, body: [String:String]? = nil, bearer: String? = nil) async throws -> Data {
        var request = URLRequest(url:endpoint.appendingPathComponent("v2/"+path),cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
        if let bearer { request.setValue("Bearer "+bearer,forHTTPHeaderField:"Authorization") }
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField:"Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data,response) = try await api.data(for:request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { throw StudySharingFailure.refused }
        return data
    }

    func join(code: String, name: String, host: Bool, reader: ReaderViewModel) async {
        guard !busy, grant == nil, InvitationClient.isValidCode(code), !name.isEmpty else { failed = true; return }
        let id = UUID()
        generation = id; busy = true; failed = false
        defer { if generation == id { busy = false } }
        do {
            let data = try await request("redeem",body:["code":code,"displayName":name,"role":host ? "host":"guest"])
            let issued = try JSONDecoder().decode(Grant.self,from:data)
            guard generation == id, !issued.roomID.contains("/"), issued.roomID != ".", issued.roomID != "..",
                  !issued.roomID.isEmpty, !issued.sessionToken.isEmpty else { throw StudySharingFailure.invalidRoom }
            grant = issued
            let service = try StudyCanonicalAPIClient(brokerURL:endpoint) { issued.sessionToken }
            var token = issued.token
            if issued.admission == "waiting" {
                while generation == id {
                    try await Task.sleep(for:.seconds(2))
                    let view = try await request("session", bearer:issued.sessionToken)
                    let object = try JSONSerialization.jsonObject(with:view) as? [String:Any]
                    let member = object?["member"] as? [String:Any]
                    if member?["admission"] as? String == "waiting" { continue }
                    let media = try JSONDecoder().decode(Media.self,from:try await request("media-token",body:[:],bearer:issued.sessionToken))
                    guard media.roomID == issued.roomID, media.identity == issued.identity, media.serverURL == issued.serverURL else { throw StudySharingFailure.invalidRoom }
                    token = media.token
                    break
                }
            }
            guard generation == id, let token, issued.serverURL.scheme == "wss",
                  let canonical = try? await service.roomState(roomID:issued.roomID),
                  canonical.permits(roomID:issued.roomID,identity:issued.identity), generation == id else { throw StudySharingFailure.refused }
            await session.join { CommunicationCredentials(serverURL:issued.serverURL, token:token) }
            guard generation == id, !session.connectionFailed else { throw StudySharingFailure.notConnected }
            let lookup = OtzariaMeetingLookup(reader:reader)
            let transport = StudySharingTransport(room:session.room,roomID:issued.roomID,service:service,
                resolver:StudyContentAvailabilityResolver(lookup:lookup,policy:.init(maxTransferBytes:0,allowedRemoteOrigins:[])),
                supportedContentTypes:[.text])
            study = transport
            try await transport.start()
            guard generation == id else { return }
            connected = true; invite = issued.inviteCode
        } catch {
            if generation == id { await leave(); failed = true }
        }
    }

    /// Present only a source already authorized for this room. Never upload the local book.
    func present(_ reader: ReaderViewModel) async {
        guard let grant, let study, !busy, connected else { return }
        let id = generation
        busy = true; failed = false
        defer { if generation == id { busy = false } }
        do {
            let capture = try await OtzariaReaderStudyCapture.capturePublishedContent(from:reader)
            let data = try await request("rooms/"+grant.roomID+"/shares",bearer:grant.sessionToken)
            let sources = try JSONDecoder().decode(Shares.self,from:data)
            let snapshot = try await capture.revalidatedSnapshot()
            let anchor = try OtzariaStudyCommunicationAdapter.anchor(from:.validatingDTO(snapshot))
            guard generation == id, let share = sources.shares.first(where: {
                $0.recipientIdentity == nil && $0.anchor.source == anchor.source && $0.anchor.locationID == anchor.locationID
            }) else { throw StudySharingFailure.invalidShare }
            try Task.checkCancellation()
            try study.setSharingEnabled(true)
            defer { try? study.setSharingEnabled(false) }
            _ = try await study.publish(anchor,shareID:share.id)
        } catch { if generation == id { failed = true } }
    }

    /// Share a validated native selection only against a live, room-visible share.
    func presentSelection(_ witness: OtzariaReaderStudyViewWitness) async {
        guard let grant, let study, !busy, connected else { return }
        let id = generation
        busy = true; failed = false
        defer { if generation == id { busy = false } }
        do {
            let value = try await witness.revalidatedStudySnapshot()
            let expected = try OtzariaStudyCommunicationAdapter.selectionAnchor(from:value)
            let data = try await request("rooms/"+grant.roomID+"/shares",bearer:grant.sessionToken)
            let sources = try JSONDecoder().decode(Shares.self,from:data)
            guard generation == id, let share = sources.shares.first(where: {
                $0.recipientIdentity == nil && $0.anchor.contentType == .text &&
                $0.anchor.source == expected.source && $0.anchor.locationID == expected.locationID
            }) else { throw StudySharingFailure.invalidShare }
            try study.setSharingEnabled(true)
            defer { try? study.setSharingEnabled(false) }
            _ = try await witness.publishSelection(in:study,shareID:share.id) { anchor, roomID, shareID in
                guard self.generation == id, self.connected, roomID == grant.roomID,
                      shareID == share.id, anchor == expected else { throw StudySharingFailure.refused }
            }
        } catch { if generation == id { failed = true } }
    }

    /// A one-shot return never subscribes the participant to further changes.
    func returnToPresenter(_ navigation: iOSNavigationManager) async {
        guard let study, !busy, connected else { return }
        let id = generation, startingTab = navigation.activeTabId
        let originalTabs = navigation.openTabs
        let backend = BackendCoordinator.shared
        let version = backend.generation, transition = backend.activeTransitionToken
        busy = true; failed = false
        defer { if generation == id { busy = false } }
        do {
            try await study.refreshFromCanonicalState()
            guard let state = study.state, let target = state.sharedAnchor, target.isValid,
                  target.contentType == .text, target.contentEngineID == "otzaria.reader.v1" else {
                throw StudySharingFailure.invalidAnchor
            }
            let hint = try OtzariaStudySourceDescriptor.lookupHint(bookID: target.bookID, locationID: target.locationID)
            func validateReturn() throws {
                try Task.checkCancellation()
                guard generation == id, connected, navigation.readerMeeting === self,
                      navigation.activeTabId == startingTab, navigation.openTabs == originalTabs,
                      backend.activeBackendID == .otzaria, !backend.isTransitioning, backend.pendingBackendID == nil,
                      backend.generation == version, backend.activeTransitionToken == transition,
                      study.active, let current = study.state, current.presenterEpoch == state.presenterEpoch,
                      current.presenterID == state.presenterID, current.lastSequence == state.lastSequence,
                      current.sharedAnchor == target else { throw StudySharingFailure.refused }
            }
            try validateReturn()
            for tab in originalTabs where tab.book.id == hint.book {
                guard let capture = try? await OtzariaReaderStudyCapture.capturePublishedContent(from:tab.viewModel),
                      let snapshot = try? await capture.revalidatedSnapshot(),
                      let local = try? OtzariaStudyCommunicationAdapter.anchor(from:.validatingDTO(snapshot)),
                      local.source == target.source, local.locationID == target.locationID else { continue }
                try validateReturn()
                guard navigation.openTabs.contains(where: { $0.id == tab.id && $0.viewModel === tab.viewModel }) else {
                    throw StudySharingFailure.refused
                }
                navigation.selectTab(id:tab.id)
                return
            }

            // Never retarget an existing private tab or manufacture a book from wire metadata.
            try validateReturn()
            guard let book = try OtzariaMaktabahBridge.shared.fetchBook(byId: hint.book),
                  book.id == hint.book, let root = book.backendLocator, root.backend == .otzaria else {
                throw StudySharingFailure.invalidShare
            }
            let locator = TextLocator(backend: .otzaria, workKey: root.workKey, position: .legacyLine(hint.ordinal))
            let reader = ReaderViewModel(book: book)
            reader.recordHistory = false
            reader.loadBackendContent(LibraryReaderDestination(sectionLocator: locator, focusLocator: locator))
            guard let load = reader.backendLoadTask else { throw StudySharingFailure.invalidShare }
            await load.value
            try validateReturn()
            let capture = try await OtzariaReaderStudyCapture.capturePublishedContent(from: reader)
            try await study.refreshFromCanonicalState()
            let snapshot = try await capture.revalidatedSnapshot()
            let local = try OtzariaStudyCommunicationAdapter.anchor(from: .validatingDTO(snapshot))
            try validateReturn()
            guard local.source == target.source, local.locationID == target.locationID,
                  reader.currentBook === book else { throw StudySharingFailure.invalidShare }
            let tab = iOSNavigationManager.ReaderTab(id: UUID(), book: book,
                initialContentId: reader.currentContentId, viewModel: reader)
            navigation.openTabs.append(tab)
            navigation.selectTab(id: tab.id)
        } catch { if generation == id { failed = true } }
    }

    func leave() async {
        guard !leaving else { return }
        leaving = true
        defer { leaving = false }
        let previous = grant, transport = study
        generation = UUID(); busy = true; grant = nil; study = nil; invite = nil; connected = false
        await transport?.stop()
        await session.leave()
        if let previous { _ = try? await request("rooms/"+previous.roomID+"/leave",body:[:],bearer:previous.sessionToken) }
        busy = false
    }
}

@MainActor
private final class OtzariaMeetingLookup: StudyContentEngineLookup {
    weak var reader: ReaderViewModel?
    init(reader: ReaderViewModel) { self.reader = reader }
    func availability(for anchor: StudyShareAnchor) async throws -> StudySourceAvailability {
        guard let reader else { return .init() }
        let capture = try await OtzariaReaderStudyCapture.capturePublishedContent(from:reader)
        let snapshot = try await capture.revalidatedSnapshot()
        let local = try OtzariaStudyCommunicationAdapter.anchor(from:.validatingDTO(snapshot))
        guard anchor.source == local.source, anchor.locationID == local.locationID else { return .init() }
        return .init(local:.init(source:local.source,locationID:local.locationID,readable:true,handle:local.locationID))
    }
}

struct OtzariaMeetingReaderPanel: View {
    @ObservedObject var meeting: OtzariaReaderMeeting
    @Environment(iOSNavigationManager.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    let reader: ReaderViewModel
    @State private var code = ""
    @State private var name = ""
    @State private var host = false
    @Environment(\.locale) private var locale
    var body: some View {
        let he = locale.language.languageCode?.identifier == "he"
        Form {
            if meeting.connected {
                CommunicationRoomPanel(hostedSession: meeting.session, hostedLeave: meeting.leave)
                Button(he ? "חזרה למציג" : "Return to presenter") {
                    Task {
                        await meeting.returnToPresenter(navigation)
                        if !meeting.failed && meeting.connected { dismiss() }
                    }
                }.disabled(meeting.busy)
                if let invite = meeting.invite { ShareLink(item:invite) }
                Button(he ? "הצגת מקור קיים" : "Present room source") { Task { await meeting.present(reader) } }.disabled(meeting.busy)
            } else if meeting.busy { ProgressView() }
            else {
                Toggle(he ? "אירוח" : "Host",isOn:$host)
                TextField(he ? "שם" : "Name",text:$name)
                SecureField(he ? "קוד" : "Code",text:$code)
                Button(he ? "כניסה" : "Join") {
                    let input = code.trimmingCharacters(in:.whitespacesAndNewlines)
                    code = ""
                    Task { await meeting.join(code:input,name:name,host:host,reader:reader) }
                }
            }
            if meeting.busy || meeting.connected {
                Button(he ? "יציאה" : "Leave",role:.destructive) { Task { await meeting.leave() } }
            }
            if meeting.failed { Text(he ? "הפעולה נכשלה" : "Action failed").foregroundStyle(.red) }
        }
    }
}
#endif
