#if os(iOS)
import Foundation
import AI_Hanlin
import HanlinHostContracts
import HanlinPlatformContracts
import OtzariaActionCore

extension ActionReaderDestination {
    /// The reader shows the asked line inside a larger unit. `shown` comes from the reader's
    /// own text on screen, which proves the line itself, so only the line has to agree.
    func isShown(by shown: ActionReaderDestination) -> Bool {
        focusLocator != nil && shown.focusLocator == focusLocator
            && shown.sectionLocator.backend == sectionLocator.backend
            && shown.sectionLocator.workKey == sectionLocator.workKey
    }
}

/// A place in the library as a short link, so an answer can cite it and a tap can open it.
/// The app's full navigation link is a long opaque token, which a model does not copy
/// reliably. This one holds the same locator in the open, and is checked again when tapped.
enum MaayanotNavonSource {
    private static let scheme = "maktabah"
    private static let host = "book"
    /// The app's full navigation link, which the sources of imported chats hold.
    private static let savedHost = "action"
    /// Brackets are encoded too: a bare ")" would end a Markdown link in the middle.
    private static let plain = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func isSource(_ url: URL) -> Bool {
        url.scheme?.lowercased() == scheme && [host, savedHost].contains(url.host()?.lowercased())
    }

    static func url(for place: ActionTextRef) -> URL? {
        let position: (name: String, value: String) = switch place.position {
        case .canonicalRef(let reference): ("ref", reference)
        case .legacyLine(let line): ("line", String(line))
        }
        guard let work = place.workKey.addingPercentEncoding(withAllowedCharacters: plain),
              let value = position.value.addingPercentEncoding(withAllowedCharacters: plain) else { return nil }
        return URL(string: "\(scheme)://\(host)/\(place.backend.rawValue)?work=\(work)&\(position.name)=\(value)")
    }

    static func isWellFormed(_ url: URL) -> Bool {
        isSource(url) && (url.host()?.lowercased() == savedHost || place(from: url) != nil)
    }

    /// The link comes back through the model, so nothing in it is taken as it is.
    static func place(from url: URL) -> ActionTextRef? {
        guard url.scheme?.lowercased() == scheme, url.host()?.lowercased() == host, url.absoluteString.utf8.count <= 4_096,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil,
              let backend = ActionBackendID(rawValue: String(parts.path.dropFirst())),
              let items = parts.queryItems, items.count == 2, items[0].name == "work",
              let work = items[0].value, !work.isEmpty, work.utf8.count <= 512,
              let value = items[1].value, !value.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        switch items[1].name {
        case "ref": return .init(backend: backend, workKey: work, position: .canonicalRef(value))
        case "line":
            guard let line = Int64(value), line >= 0 else { return nil }
            return .init(backend: backend, workKey: work, position: .legacyLine(line))
        default: return nil
        }
    }

    /// Adds "<name>Link" beside every place in a tool's answer. Beside it and not inside,
    /// because the model sends the same place back to the next tool, whose schema is strict.
    static func addingLinks(to result: HanlinHostExecutionResult, limit: Int) -> HanlinHostExecutionResult {
        guard case .completed(let contents) = result.result.outcome else { return result }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let linked = contents.map { content -> HanlinToolContent in
            guard case .text(let text) = content,
                  let value = try? JSONDecoder().decode(ActionJSON.self, from: Data(text.utf8)) else { return content }
            var room = limit - text.utf8.count
            guard let bytes = try? encoder.encode(addingLinks(to: value, room: &room)), bytes.count <= limit else {
                return content
            }
            return .text(String(decoding: bytes, as: UTF8.self))
        }
        let original = result.result
        return .init(result: .init(invocationID: original.invocationID, logicalToolID: original.logicalToolID,
                outcome: .completed(linked), startedAt: original.startedAt, completedAt: original.completedAt),
            effectState: result.effectState, context: result.context,
            reconciliationReference: result.reconciliationReference)
    }

    /// `room` keeps a long page whole: its later places stay without a link.
    private static func addingLinks(to value: ActionJSON, room: inout Int) -> ActionJSON {
        switch value {
        case .array(let values):
            return .array(values.map { addingLinks(to: $0, room: &room) })
        case .object(let fields):
            var linked = fields
            for name in fields.keys.sorted() {
                guard let field = fields[name] else { continue }
                if case .object(let inner) = field, inner["workKey"] != nil, inner["position"] != nil,
                   let place = try? field.decoded(as: ActionTextRef.self), let url = url(for: place) {
                    let key = name + "Link", cost = key.utf8.count + url.absoluteString.utf8.count + 6
                    if fields[key] == nil, cost <= room {
                        linked[key] = .string(url.absoluteString)
                        room -= cost
                    }
                } else {
                    linked[name] = addingLinks(to: field, room: &room)
                }
            }
            return .object(linked)
        default: return value
        }
    }
}

/// The app's own reading tools for Navon's screen. Access stays with the existing
/// authority behind `library`; this only refuses changes outright and adds the links.
struct MaayanotNavonBookHost: HanlinHostIntegration {
    let library: any HanlinHostIntegration
    var apiVersion: HanlinAPIVersion { library.apiVersion }

    func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        try await library.context(for: session)
    }

    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        try await library.catalog(for: context)
    }

    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        guard invocation.writeGuarantee == .readOnly else { throw HanlinHostError.denied }
        let result = try await library.execute(invocation, progress: progress)
        return MaayanotNavonSource.addingLinks(to: result, limit: invocation.request.limits.maximumOutputBytes)
    }

    func cancel(_ invocation: HanlinToolInvocationID) async { await library.cancel(invocation) }

    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        try await library.open(destination)
    }
}

/// Adds the app's instructions to the SDK's own. `addingHost` adds tools only, so without
/// this the model has the tools but does not know which book is open or how to cite it.
struct MaayanotNavonInstructions: HanlinHostAgentProfileSource {
    let original: (any HanlinHostCapabilitySource)?
    let instructions: [String]

    func prepareStep(_ step: Int, session: HanlinHostSession) async throws -> HanlinHostStepPreparation {
        let prepared = try await original?.prepareStep(step, session: session)
        return .init(activeAliases: prepared?.activeAliases ?? [], skillIDs: prepared?.skillIDs ?? [],
                     instructions: (prepared?.instructions ?? []) + instructions)
    }

    func prepareAgentProfile(_ profile: HanlinAgentProfile, session: HanlinHostSession) async throws -> HanlinAgentToolScope {
        guard let source = original as? any HanlinHostAgentProfileSource else {
            throw HanlinHostError.unsupportedProviderCapability
        }
        return try await source.prepareAgentProfile(profile, session: session)
    }

    static func text(for book: OtzariaHanlinCurrentWorkReadScope?) throws -> [String] {
        let citing = "When you rely on a place in the library, cite it as a Markdown link: its name as the text, and the value of the matching field that ends with \"Link\" in the tool's result, copied exactly. Never invent such a link."
        return [MaayanotHanlinNames.identityRule] + (try book.map { ["The open book is \"\($0.title)\". " + (try $0.modelInstructions())] } ?? []) + [citing]
    }

    @MainActor
    static func services(_ original: HanlinApplicationHostServices, library: any HanlinHostIntegration,
                         session: HanlinHostSession, book: OtzariaHanlinCurrentWorkReadScope?) throws
        -> HanlinApplicationHostServices {
        HanlinApplicationHostServices(host: original.host,
            capabilities: MaayanotNavonInstructions(original: original.capabilities, instructions: try text(for: book)),
            interactions: original.interactions, onHostResult: original.onHostResult,
            onHostProgress: original.onHostProgress, onRunCompletion: original.onRunCompletion,
            onSessionInvalidated: original.onSessionInvalidated)
            .addingHost(MaayanotNavonBookHost(library: library), session: session, onHostResult: { _ in })
    }
}
#endif
