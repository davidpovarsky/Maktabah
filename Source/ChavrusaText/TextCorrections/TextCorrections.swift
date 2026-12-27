#if os(iOS)
import Foundation
import Observation
import OSLog
import SwiftUI

/// The learner's corrections of the text: sending them, and what became of them.
///
/// The text of the books is never changed here. A word that waits for review is only marked.
@MainActor
@Observable
final class TextCorrections {
    static let shared = TextCorrections()

    /// Where the service is. It isn't open yet, so there is no address and the app shows nothing of it.
    /// To open it: the same address as `NotesSync.serverURL`.
    nonisolated static let serverURL: URL? = {
        #if targetEnvironment(simulator)
        if let test = ProcessInfo.processInfo.environment["MAAYANOT_CORRECTIONS_SERVER"] { return URL(string: test) }
        #endif
        return nil
    }()

    var isAvailable: Bool { client != nil }
    private(set) var isSignedIn = false
    /// The newest first.
    private(set) var sent: [SentCorrection] = []
    private(set) var profile: CorrectionsProfile?
    /// While the learner approves the connection in the browser: the page, and the code that it shows.
    var approvalPage: NotesSync.ApprovalPage?
    private(set) var approvalCode: String?

    private let account: NotesSyncAccount?
    private let client: CorrectionsClient?
    private var connecting: Task<Void, any Error>?
    private var loading: Task<Void, any Error>?
    /// What waits for review, by the number that its book has in the open library.
    private var waiting: [Int: [SentCorrection]] = [:]
    /// The places in the lines on screen. Looking for them again at every scroll would be felt.
    @ObservationIgnored private var found: [TextLocator: (text: String, marks: [CorrectionMark])] = [:]

    private init() {
        guard let server = Self.serverURL else {
            account = nil
            client = nil
            return
        }
        let session = URLSession(configuration: .ephemeral)
        let transport: NotesSyncTransport = { request in
            let (data, response) = try await session.data(for: request)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        let account = NotesSyncAccount(server: server, path: CorrectionsClient.accountPath,
                                       secrets: NotesSyncKeychain(service: "corrections"), transport: transport)
        self.account = account
        client = CorrectionsClient(server: server, account: account, transport: transport)
        Task {
            isSignedIn = await account.isSignedIn
            if isSignedIn { try? await load() }
        }
        Task {
            for await _ in NotificationCenter.default.notifications(named: .otzariaManagedLibraryDidUpdate).map({ _ in }) {
                await findBooks()
            }
        }
    }

    // MARK: The account

    /// Opens the approval page and returns when the learner has approved it.
    func signIn() async throws {
        guard let account else { return }
        connecting?.cancel()
        let task = Task {
            let request = try await account.start(name: MaayanotName.appName.text)
            try Task.checkCancellation()
            approvalCode = request.code
            approvalPage = NotesSync.ApprovalPage(url: request.address)
            try await account.finish(request)
        }
        connecting = task
        defer {
            if connecting == task {
                connecting = nil
                approvalPage = nil
                approvalCode = nil
            }
        }
        try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
        isSignedIn = true
        Task { try? await load() }
    }

    /// The learner closed the page, maybe straight after approving. The answer comes within a few seconds, or not at all.
    func approvalPageClosed() {
        guard let task = connecting else { return }
        Task {
            try? await Task.sleep(for: .seconds(8))
            task.cancel()
        }
    }

    func signOut() async {
        await account?.signOut()
        forget()
    }

    private func forget() {
        isSignedIn = false
        profile = nil
        sent = []
        waiting = [:]
        found = [:]
    }

    /// An ended connection is noticed wherever it happens.
    private func watching<Value>(_ work: (CorrectionsClient) async throws -> Value) async throws -> Value {
        guard let client else { throw NotesSyncError.signedOut }
        do { return try await work(client) } catch NotesSyncError.signedOut {
            forget()
            throw NotesSyncError.signedOut
        }
    }

    // MARK: Sending

    func suggestion(for place: CorrectionPlace) async -> String? {
        guard isSignedIn else { return nil }
        return try? await watching { try await $0.suggestion(for: place) }
    }

    func send(_ proposal: CorrectionProposal, title: String, version: String?, at place: CorrectionPlace, isVariant: Bool, note: String,
              photo: Data?, key: String) async throws -> CorrectionsClient.Receipt {
        try await watching {
            try await $0.send(proposal, title: title, version: version, at: place, isVariant: isVariant, note: note,
                              photo: photo, key: key)
        }
    }

    func withdraw(_ ids: [String]) async throws {
        defer { Task { try? await load() } }
        for id in ids { try await watching { try await $0.withdraw(id) } }
    }

    /// Everything that was sent, and the credits. One request at a time, and the last one sees the latest change.
    func load() async throws {
        let previous = loading
        let task = Task {
            _ = try? await previous?.value
            let (sent, profile) = try await watching { client in
                async let sent = client.sent()
                async let profile = client.profile()
                return try await (sent, profile)
            }
            self.sent = sent
            self.profile = profile
            await findBooks()
        }
        loading = task
        try await task.value
    }

    // MARK: Marks in the text

    private func findBooks() async {
        let pending = sent.filter { $0.outcome == .pending }
        // The library file may be busy, and the page doesn't wait for it.
        let titles = Set(pending.map(\.title))
        let books = await Task.detached {
            Dictionary(uniqueKeysWithValues: titles.map { ($0, AnnotationBookResolver.Library.current.books($0)) })
        }.value
        var waiting: [Int: [SentCorrection]] = [:]
        for correction in pending {
            for book in books[correction.title] ?? [] { waiting[book, default: []].append(correction) }
        }
        guard waiting != self.waiting else { return }
        found = [:]
        self.waiting = waiting
    }

    static func book(of locator: TextLocator) -> Int? {
        guard locator.backend == .otzaria, locator.workKey.hasPrefix("book:") else { return nil }
        return Int(locator.workKey.dropFirst("book:".count))
    }

    /// The words of a line that this learner corrected and that wait for review.
    func marks(in text: String, at locator: TextLocator, reference: String?) -> [CorrectionMark] {
        guard let book = Self.book(of: locator), let corrections = waiting[book] else { return [] }
        if let known = found[locator], known.text.utf8.elementsEqual(text.utf8) { return known.marks }
        let marks = corrections.compactMap { correction -> CorrectionMark? in
            // The same words may stand in another verse too.
            let here = CorrectionPlace.reference(reference, in: correction.title)
            guard correction.reference.isEmpty || here.isEmpty || correction.reference == here else { return nil }
            return CorrectionEdits.range(of: correction.proposal, in: text).map { CorrectionMark(id: correction.id, range: $0) }
        }
        found[locator] = (text, marks)
        return marks
    }

    /// The marks of a whole page, by the ranges that its lines have in it.
    func marks(in model: LibraryReaderRenderModel?) -> [CorrectionMark] {
        guard !waiting.isEmpty, let model, model.mode != .translation else { return [] }
        return model.renderedSegments.flatMap { line in
            marks(in: line.segment.sourceText.readerPlainText, at: line.locator, reference: line.segment.heRef).map {
                CorrectionMark(id: $0.id, range: NSRange(location: line.visualRange.location + $0.range.location, length: $0.range.length))
            }
        }
    }

    // MARK: The menu of the chosen words

    static var menuTitle: String { StudyWorkspaceText(locale: .current)("Suggest a Correction", "הצעת תיקון") }

    /// The chosen words of the book page, or nil when they aren't inside one line of the book itself.
    /// `version` names the edition shown at a line, or nil when it isn't known.
    func target(in model: LibraryReaderRenderModel?, range: NSRange, version: (TextLocator) -> String?) -> CorrectionTarget? {
        guard isAvailable, let (line, text, range) = model?.sourceLine(of: range) else { return nil }
        return target(at: line.locator, reference: line.segment.heRef, text: text, range: range, version: version(line.locator))
    }

    func target(at locator: TextLocator, reference: String?, text: String, range: NSRange, version: String?) -> CorrectionTarget? {
        guard isAvailable, let book = Self.book(of: locator), case let .legacyLine(line) = locator.position,
              let place = CorrectionPlace(reference: reference ?? "", lineNumber: line + 1, text: text, selection: range) else { return nil }
        return CorrectionTarget(book: book, place: place, version: version)
    }

    /// What went wrong, for the learner.
    static func explanation(_ error: any Error) -> String {
        let words = StudyWorkspaceText(locale: .current)
        guard case let NotesSyncError.server(code, _) = error else {
            if error is URLError { return words("No connection to the server. Try again when you are online.", "אין חיבור לשרת. נסו שוב כשיש אינטרנט.") }
            if case NotesSyncError.signedOut = error { return words("Please sign in again.", "צריך להיכנס שוב לחשבון.") }
            return words("Something went wrong. Try again in a moment.", "משהו לא עבד. נסו שוב בעוד רגע.")
        }
        switch code {
        case "already_corrected": return words("This place was already corrected.", "המקום הזה כבר תוקן.")
        case "closed": return words("A decision was already made, so it can't be changed.", "כבר התקבלה החלטה, אי אפשר לשנות.")
        case "ineligible": return words("You already reviewed a correction of this place.", "כבר בדקתם הצעה על המקום הזה.")
        case "slow_down": return words("That was a lot in a short time. Try again in a minute.", "שלחתם הרבה תיקונים בזמן קצר. נסו שוב בעוד דקה.")
        case "invalid_photo", "photo_too_large", "too_big": return words("The photo can't be sent. Try another one.", "אי אפשר לשלוח את הצילום. נסו צילום אחר.")
        case "invalid_fields": return words("This change can't be sent. Try changing one word.", "אי אפשר לשלוח את השינוי הזה. נסו לשנות מילה אחת.")
        case "no_text": return words("This book isn't open for corrections yet.", "הספר הזה עוד לא פתוח לתיקונים.")
        case "temporarily_unavailable": return words("The service isn't available right now. Try again later.", "השירות לא זמין כרגע. נסו שוב מאוחר יותר.")
        // The server can admit appointed accounts only, and then refuses every request of the others.
        case "forbidden": return words("This account has no access to corrections.", "לחשבון הזה אין גישה לתיקונים.")
        case "access_denied", "expired_token": return words("The sign-in was not completed.", "הכניסה לא הושלמה.")
        default: return words("Something went wrong. Try again in a moment.", "משהו לא עבד. נסו שוב בעוד רגע.")
        }
    }
}

struct CorrectionTarget: Equatable {
    let book: Int
    let place: CorrectionPlace
    /// The name of the edition on screen, or nil when it isn't known.
    let version: String?
}
#endif
