import Foundation
import OtzariaActionCore

public enum BackgroundActionFailure: Error, Sendable {
    case invalidIdentity
    case invalidArgument(String)
    case unsupportedAction
    case missingPayload
    case actionFailed(ActionResult)
}

public struct BackgroundResolvedWork: Sendable, Equatable {
    public let reference: ActionWorkRef
    public let title: String?
    public init(reference: ActionWorkRef, title: String?) {
        self.reference = reference; self.title = title
    }
}

public struct BackgroundResolvedLocation: Sendable, Equatable {
    public let reference: ActionTextRef
    public let title: String?
    public init(reference: ActionTextRef, title: String?) {
        self.reference = reference; self.title = title
    }
}

public struct BackgroundPage<Element: Sendable>: Sendable {
    public let values: [Element]
    public let truncated: Bool
    public init(values: [Element], truncated: Bool) {
        self.values = values; self.truncated = truncated
    }
}

/// Read-only process service around the existing execution policy and ports.
/// No scene identifier, navigation scope, UI sink, selection mutation or new store.
public actor BackgroundActionSession {
    private let backend: ActionBackendID
    private let executor: ActionExecutor

    public init(backend: ActionBackendID, state: any ActionBackendStatePort,
                resolver: any ActionResolverPort, search: any ActionSearchPort) throws {
        self.backend = backend
        self.executor = try ActionExecutor(state: state, resolver: resolver, search: search, ui: nil)
    }

    /// The production process service shares one executor with separately
    /// authorized typed mutations; this adapter still admits read actions only.
    public init(backend: ActionBackendID, executor: ActionExecutor) {
        self.backend = backend
        self.executor = executor
    }

    public static let readActions: Set<String> = [
        "system.listBackends", "catalog.resolveWork", "catalog.resolveReference", "catalog.listAuthors",
        "reader.getSection", "reader.getTOC", "reader.getNavigationStructures", "reader.navigationItems",
        "reader.listVersions", "reader.relatedRefs", "reader.relatedTopics", "reader.relatedSources",
        "search.query", "search.countOccurrences", "packages.list", "packages.status", "packages.checkUpdates"
    ]

    public func execute(action: String, arguments: ActionObject = [:]) async throws -> ActionResult {
        guard Self.readActions.contains(action) else { throw BackgroundActionFailure.unsupportedAction }
        try Task.checkCancellation()
        let request = ActionRequest(action: action, arguments: arguments, expectedBackend: backend,
                                    requestedPresentation: .headless, deadlineMs: 15_000)
        let context = ActionExecutionContext(subjectID: "maktabah.local.system-action",
            origin: .appIntent, allowedBackends: [backend], contentRights: [backend],
            scopes: [.discovery, .contentRead], maxActions: 1, maxResultBytes: 262_144)
        let result = await executor.execute(request, context: context)
        // Retire only this trusted invocation. The original executor retains
        // any timed-out worker and its capacity until the worker actually ends.
        await executor.finishNativeInvocation(context)
        try Task.checkCancellation()
        guard result.requestId == request.requestId, result.action == action,
              result.backend == nil || result.backend == backend else {
            throw BackgroundActionFailure.missingPayload
        }
        return result
    }

    public func resolveWorks(query: String? = nil, reference: ActionWorkRef? = nil) async throws -> [BackgroundResolvedWork] {
        var arguments: ActionObject = ["backend": .string(backend.rawValue), "limit": .integer(25)]
        if let query { arguments["query"] = .string(query) }
        if let reference {
            try require(reference.backend)
            arguments["workRef"] = try .encoded(reference)
        }
        let result = try await execute(action: "catalog.resolveWork", arguments: arguments)
        if result.status == .failed, result.error?.code == "not_found" { return [] }
        if result.status == .needsDisambiguation {
            return try (result.candidates ?? []).map {
                let ref = try ActionJSON.object($0.ref).decoded(as: ActionWorkRef.self)
                try require(ref.backend)
                return .init(reference: ref, title: $0.title)
            }
        }
        let ref: ActionWorkRef = try payload(result, field: "workRef")
        return [.init(reference: ref, title: nil)]
    }

    public func resolveReference(_ text: String) async throws -> [BackgroundResolvedLocation] {
        let result = try await execute(action: "catalog.resolveReference",
            arguments: ["backend": .string(backend.rawValue), "text": .string(text)])
        if result.status == .failed, result.error?.code == "not_found" { return [] }
        if result.status == .needsDisambiguation {
            return try (result.candidates ?? []).map {
                let ref = try ActionJSON.object($0.ref).decoded(as: ActionTextRef.self)
                try require(ref.backend)
                return .init(reference: ref, title: $0.title)
            }
        }
        let ref: ActionTextRef = try payload(result, field: "locator")
        return [.init(reference: ref, title: nil)]
    }

    public func section(at locator: ActionTextRef, maximumSegments: Int = 32) async throws -> ActionSourceTextSection {
        try require(locator.backend)
        guard (1...100).contains(maximumSegments) else { throw BackgroundActionFailure.invalidArgument("maximumSegments") }
        let result = try await execute(action: "reader.getSection",
            arguments: ["sectionLocator": try .encoded(locator), "maxSegments": .integer(Int64(maximumSegments))])
        return try payload(result)
    }

    public func tableOfContents(for work: ActionWorkRef, limit: Int = 100) async throws -> BackgroundPage<ActionSourceSectionEntry> {
        try require(work.backend)
        guard (1...100).contains(limit) else { throw BackgroundActionFailure.invalidArgument("limit") }
        let result = try await execute(action: "reader.getTOC",
            arguments: ["workRef": try .encoded(work), "limit": .integer(Int64(limit))])
        return try .init(values: payload(result, field: "entries"), truncated: truncation(result))
    }

    public func search(_ query: ActionSearchQuery) async throws -> ActionSearchPage {
        try require(query.backend)
        guard let arguments = try ActionJSON.encoded(query).object else { throw BackgroundActionFailure.missingPayload }
        return try payload(await execute(action: "search.query", arguments: arguments))
    }

    public func related(to locator: ActionTextRef, limit: Int = 25) async throws -> BackgroundPage<ActionRelatedSource> {
        try require(locator.backend)
        guard (1...100).contains(limit) else { throw BackgroundActionFailure.invalidArgument("limit") }
        let result = try await execute(action: "reader.relatedSources",
            arguments: ["sourceLocator": try .encoded(locator), "limit": .integer(Int64(limit))])
        return try .init(values: payload(result, field: "sources"), truncated: truncation(result))
    }

    private func require(_ candidate: ActionBackendID) throws {
        guard backend == candidate else { throw BackgroundActionFailure.invalidIdentity }
    }

    private func payload<T: Decodable>(_ result: ActionResult, field: String? = nil) throws -> T {
        guard result.status == .completed else { throw BackgroundActionFailure.actionFailed(result) }
        guard let object = result.data else { throw BackgroundActionFailure.missingPayload }
        let value: ActionJSON
        if let field {
            guard let item = object[field] else { throw BackgroundActionFailure.missingPayload }
            value = item
        } else { value = .object(object) }
        return try value.decoded(as: T.self)
    }

    private func truncation(_ result: ActionResult) throws -> Bool {
        guard let value = result.data?["truncated"]?.boolean else { throw BackgroundActionFailure.missingPayload }
        return value
    }
}
