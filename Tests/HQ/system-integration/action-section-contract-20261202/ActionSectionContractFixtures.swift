import Foundation
import OtzariaActionCore

// Provider/authority ports are explicit fixture boundaries. The complete original
// Core module, LibraryTextSectionWindow, app models and identity bridge execute.
private enum Response: String, Sendable {
    case original, empty, overLimit, emptyDisplay, longDisplay, duplicate
    case foreignSection, foreignSegment, foreignBackend, invalidPosition
    case catalogRevision, dataRevision, overBudget, stale, cancelled
}

private let sourceLines: [Int] = [3, 7, 11]
private func sourceText(_ line: Int) -> String { "מקור \(line) — אותיות ומסורת\nשורה שנייה" }

private actor SectionPort: ActionBackendStatePort, ActionSourceTextPort {
    let response: Response
    let backend: ActionBackendID
    var generation: UInt64 = 1
    private(set) var reads = 0

    init(_ response: Response, backend: ActionBackendID) {
        self.response = response; self.backend = backend
    }
    func snapshot() -> ActionBackendSnapshot { .init(backend: backend, generation: generation, rpcEpoch: backend == .sefariaEmbedded ? 9 : nil) }
    func report(for backend: ActionBackendID) -> ActionBackendReport {
        .init(id: backend, operations: ["reader.getSection": .init(registered: true, supported: true, availableNow: true)])
    }
    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) -> ActionCapabilityAssessment {
        .init(registered: true, supported: true, availableNow: true)
    }

    func section(at requested: ActionTextRef, maximumSegments: Int,
                 invocation: ActionPortInvocation) throws -> ActionSourceTextSection {
        try ActionBackendInvocationGuard.check(invocation, current: snapshot(), target: backend)
        reads += 1
        if response == .cancelled { throw CancellationError() }
        let nativeBackend = ActionAppIdentityBridge.appBackend(backend)
        func locator(_ line: Int) -> TextLocator {
            TextLocator(backend: nativeBackend, workKey: requested.workKey,
                        position: backend == .otzaria ? .legacyLine(line) : .canonicalRef("Genesis 1:\(line)"))
        }
        let native = LibraryTextSection(locator: locator(3), displayRef: "מקור בדיקה",
            heRef: nil, segments: sourceLines.map {
                LibraryTextSegment(locator: locator($0), heRef: nil, primaryText: sourceText($0), translation: "not source")
            }, previous: nil, next: nil, versions: [], links: [], origin: .offline)
        let focus = TextLocator(backend: nativeBackend, workKey: requested.workKey,
                                position: try ActionAppIdentityBridge.appPosition(requested.position))
        let window = try LibraryTextSectionWindow.make(section: native, focus: focus, maximumSegments: maximumSegments)
        func reference(_ locator: TextLocator) throws -> ActionTextRef {
            let original = try ActionAppIdentityBridge.actionRef(locator)
            return .init(backend: original.backend, workKey: original.workKey, position: original.position,
                         catalogRevision: requested.catalogRevision, dataRevision: requested.dataRevision)
        }
        var section = try reference(native.locator)
        var segments = try window.segments.map {
            ActionSourceTextSegment(locator: try reference($0.locator), sourceText: $0.sourceText)
        }
        var display = native.displayRef
        func replacing(_ old: ActionTextRef, backend: ActionBackendID? = nil, work: String? = nil,
                       position: ActionTextPosition? = nil, catalog: String? = nil, data: String? = nil) -> ActionTextRef {
            .init(backend: backend ?? old.backend, workKey: work ?? old.workKey, position: position ?? old.position,
                  catalogRevision: catalog ?? old.catalogRevision, dataRevision: data ?? old.dataRevision)
        }
        switch response {
        case .original: break
        case .empty: segments = []
        case .overLimit:
            segments = try native.segments.map { .init(locator: try reference($0.locator), sourceText: $0.sourceText) }
        case .emptyDisplay: display = ""
        case .longDisplay: display = String(repeating: "א", count: 1_001)
        case .duplicate: segments[1] = segments[0]
        case .foreignSection: section = replacing(section, work: "book:999")
        case .foreignSegment: segments[0] = .init(locator: replacing(segments[0].locator, work: "book:999"), sourceText: segments[0].sourceText)
        case .foreignBackend:
            segments[0] = .init(locator: replacing(segments[0].locator, backend: .sefaria, work: "Genesis", position: .canonicalRef("Genesis 1:3")),
                                sourceText: segments[0].sourceText)
        case .invalidPosition:
            segments[0] = .init(locator: replacing(segments[0].locator, position: .legacyLine(-1)), sourceText: segments[0].sourceText)
        case .catalogRevision:
            segments[0] = .init(locator: replacing(segments[0].locator, catalog: "catalog-other"), sourceText: segments[0].sourceText)
        case .dataRevision:
            section = replacing(section, data: "data-other")
        case .overBudget: segments[0] = .init(locator: segments[0].locator, sourceText: String(repeating: "א", count: 600))
        case .stale: generation += 1
        case .cancelled: preconditionFailure("Cancellation was handled before source access.")
        }
        return .init(sectionLocator: section, displayRef: display, segments: segments, truncated: window.isTruncated)
    }
}

private struct UnusedPorts: ActionResolverPort, ActionSearchPort {
    func resolveWork(_ query: ActionResolveWorkQuery, invocation: ActionPortInvocation) throws -> ActionResolution<ActionWorkRef> { throw ActionPortError.notSupported }
    func resolveReference(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) throws -> ActionResolution<ActionTextRef> { throw ActionPortError.notSupported }
    func validateDestination(_ destination: ActionReaderDestination, invocation: ActionPortInvocation) throws -> ActionReaderDestination { throw ActionPortError.notSupported }
    func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) throws -> ActionSearchPage { throw ActionPortError.notSupported }
}

private struct FixtureFailure: Error, CustomStringConvertible {
    let description: String
    init(_ message: String) { description = message }
}
private func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw FixtureFailure(message) }
}

private struct Case: Sendable {
    let name: String
    var response: Response = .original
    var backend: ActionBackendID = .otzaria
    var focus = 3
    var maximum = 32
    var lines: [Int]? = nil
    var truncated: Bool? = nil
    var revisions = false
    var expectedError: String? = nil
    var expectedStatus: ActionStatus? = nil
    var denyWork = false
    var denyRead = false
    var zeroReads = false
}

@main
private struct Controls {
    static func execute(_ spec: Case) async throws {
        let work = spec.backend == .otzaria ? "book:31" : "Genesis"
        let position: ActionTextPosition = spec.backend == .otzaria ? .legacyLine(Int64(spec.focus)) : .canonicalRef("Genesis 1:\(spec.focus)")
        let requested = ActionTextRef(backend: spec.backend, workKey: work, position: position,
                                      catalogRevision: spec.revisions ? "catalog-v1" : nil,
                                      dataRevision: spec.revisions ? "data-v1" : nil)
        let state = SectionPort(spec.response, backend: spec.backend)
        let core = try ActionExecutor(state: state, resolver: UnusedPorts(), search: UnusedPorts())
        let request = ActionRequest(action: "reader.getSection", arguments: [
            "sectionLocator": try .encoded(requested), "maxSegments": .integer(Int64(spec.maximum))
        ])
        let context = ActionExecutionContext(subjectID: "section-contract-control", origin: .internalAI,
            allowedBackends: [spec.backend], contentRights: spec.denyRead ? [] : [spec.backend],
            scopes: [.contentRead], allowedWorkKeys: [spec.backend: [spec.denyWork ? "different-work" : work]],
            maxResultBytes: spec.response == .overBudget ? 1_024 : 65_536)
        let result = await core.execute(request, context: context)
        let reads = await state.reads
        if spec.zeroReads { try require(reads == 0, "Denied action reached source-text port.") }
        else { try require(reads == 1, "Expected exactly one original source-text port invocation, got \(reads).") }
        if let expected = spec.expectedError {
            try require(result.error?.code == expected, "Expected \(expected), got \(result.error?.code ?? result.status.rawValue).")
            try require(result.data == nil, "Refused result exposed partial source text.")
        } else if let expected = spec.expectedStatus {
            try require(result.status == expected, "Expected \(expected), got \(result.status).")
            try require(result.data == nil, "Stale/cancelled result exposed partial source text.")
        } else {
            try require(result.status == .completed, "Expected completed, got \(result.error?.code ?? result.status.rawValue).")
            guard let data = result.data else { throw FixtureFailure("No completed source payload.") }
            let output = try ActionJSON.object(data).decoded(as: ActionSourceTextSection.self)
            let expected = spec.lines ?? sourceLines
            try require(output.segments.count == expected.count, "Source segment count was padded or dropped.")
            try require(output.truncated == (spec.truncated ?? false), "Original Window truncation was rewritten.")
            try require(output.sectionLocator.workKey == work && output.sectionLocator.backend == spec.backend, "Original section identity changed.")
            try require(output.sectionLocator.position == (spec.backend == .otzaria ? .legacyLine(3) : .canonicalRef("Genesis 1:3")), "Original section position changed.")
            for (segment, line) in zip(output.segments, expected) {
                let expectedPosition: ActionTextPosition = spec.backend == .otzaria ? .legacyLine(Int64(line)) : .canonicalRef("Genesis 1:\(line)")
                try require(segment.locator.backend == spec.backend && segment.locator.workKey == work && segment.locator.position == expectedPosition,
                            "Original focused locator/order changed.")
                try require(segment.sourceText.utf8.elementsEqual(sourceText(line).utf8), "Original source bytes changed.")
                try require(segment.locator.catalogRevision == requested.catalogRevision && segment.locator.dataRevision == requested.dataRevision,
                            "Original revisions changed.")
            }
        }
    }

    static func main() async throws {
        let cases: [Case] = [
            .init(name: "focused middle suffix below requested maximum", focus: 7, lines: [7, 11], truncated: true),
            .init(name: "focused final suffix below requested maximum", focus: 11, lines: [11], truncated: true),
            .init(name: "whole original section shorter than requested maximum", lines: [3, 7, 11], truncated: false),
            .init(name: "focused maximum-one window preserves source truncation", focus: 7, maximum: 1, lines: [7], truncated: true),
            .init(name: "leading bounded prefix preserves source truncation", maximum: 2, lines: [3, 7], truncated: true),
            .init(name: "Sefaria focused suffix preserves canonical identities", backend: .sefaria, focus: 7, lines: [7, 11], truncated: true),
            .init(name: "Embedded focused suffix preserves canonical identities", backend: .sefariaEmbedded, focus: 11, lines: [11], truncated: true),
            .init(name: "matching catalog and data revisions survive", revisions: true),
            .init(name: "empty provider section remains refused", response: .empty, expectedError: "invalid_backend_response"),
            .init(name: "provider segment count above requested maximum remains refused", response: .overLimit, maximum: 2, expectedError: "invalid_backend_response"),
            .init(name: "empty display reference remains refused", response: .emptyDisplay, expectedError: "invalid_backend_response"),
            .init(name: "oversized display reference remains refused", response: .longDisplay, expectedError: "invalid_backend_response"),
            .init(name: "duplicate segment locator remains refused", response: .duplicate, expectedError: "invalid_backend_response"),
            .init(name: "foreign section work remains refused", response: .foreignSection, expectedError: "invalid_backend_response"),
            .init(name: "foreign segment work remains refused", response: .foreignSegment, expectedError: "invalid_backend_response"),
            .init(name: "foreign segment backend remains refused", response: .foreignBackend, expectedError: "invalid_backend_response"),
            .init(name: "negative source position remains refused", response: .invalidPosition, expectedError: "invalid_backend_response"),
            .init(name: "changed catalog revision remains refused", response: .catalogRevision, revisions: true, expectedError: "invalid_backend_response"),
            .init(name: "changed data revision remains refused", response: .dataRevision, revisions: true, expectedError: "invalid_backend_response"),
            .init(name: "UTF8 source budget refuses partial text", response: .overBudget, expectedError: "result_budget_exceeded"),
            .init(name: "generation change after source read remains stale", response: .stale, expectedStatus: .staleState),
            .init(name: "source cancellation returns no partial text", response: .cancelled, expectedStatus: .cancelled),
            .init(name: "work restriction refuses source access", expectedError: "permission_denied", denyWork: true, zeroReads: true),
            .init(name: "missing content rights refuses source access", expectedError: "content_rights_required", denyRead: true, zeroReads: true)
        ]
        let selected = Set(CommandLine.arguments.dropFirst())
        try require(selected.isSubset(of: Set(cases.map(\.name))), "Unknown focused control selection.")
        var results: [[String: String]] = []
        for test in cases where selected.isEmpty || selected.contains(test.name) {
            do { try await execute(test); results.append(["name": test.name, "status": "PASS"]) }
            catch { results.append(["name": test.name, "status": "FAIL", "error": String(describing: error)]) }
        }
        let failed = results.filter { $0["status"] == "FAIL" }.count
        let result: [String: Any] = ["controls": results, "passed": results.count - failed, "failed": failed,
            "native_executions": 0, "scope": "Original complete Core public execute + original Window/models/identity bridge; fixture provider/authority ports"]
        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        if failed > 0 { exit(1) }
    }
}
