import Foundation
import OtzariaActionCore
import TorahLibraryKit

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}

private func check(_ value: Bool, _ message: String) throws {
    if !value { throw CheckFailure(description: message) }
}

private func refused(_ expected: MaktabahStudyLinkFailure, _ body: () throws -> Void) throws {
    do { try body() }
    catch let actual as MaktabahStudyLinkFailure {
        try check(actual == expected, "Expected \(expected), got \(actual)")
        return
    }
    throw CheckFailure(description: "Accepted forbidden input: \(expected)")
}

private func link(provider: String = "otzaria", corpus: String = "canonical", generation: String = "default",
                  work: String = "book:47", kind: PositionKind = .line, position: String = "39",
                  version: String? = nil, edition: String? = nil,
                  action: TorahDeepLinkAction = .open, scheme: String = "maktabah",
                  title: String? = "כותרת שהיא תצוגה בלבד", highlight: String? = "אבג 😀", requestID: String? = "sender-id") throws -> URL {
    guard let result = TorahStudyDeepLink(action: action,
        locator: SourceLocator(providerID: provider, corpusID: corpus, corpusGeneration: generation,
            workKey: work, positionKind: kind, positionValue: position, versionID: version, editionID: edition),
        generation: generation, workTitle: title, highlightText: highlight, requestID: requestID).url(scheme: scheme) else {
        throw CheckFailure(description: "Original codec could not encode fixture")
    }
    return result
}

private func decoded(_ url: URL, scheme: String = "maktabah") throws -> MaktabahStudyLinkRequest {
    try MaktabahStudyLinkRequest.decode(url, scheme: scheme)
}

private actor Probe: ActionResolverDataPort {
    var invocations: [(ActionResolveReferenceQuery, ActionPortInvocation)] = []
    let result: ActionResolution<ActionTextRef>
    init(_ result: ActionResolution<ActionTextRef>) { self.result = result }
    func catalog(for backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> [ActionCatalogEntry] {
        throw CheckFailure(description: "Consumer built a second catalog path")
    }
    func validate(_ ref: ActionTextRef, invocation: ActionPortInvocation) async throws -> ActionTextRef {
        throw CheckFailure(description: "Unexpected substitute validation call")
    }
    func referenceCandidates(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        invocations.append((query, invocation))
        return result
    }
}

@main
private struct StudyLinkChecks {
    static func main() async throws {
        var failures: [String] = []
        var passed = 0
        func run(_ name: String, _ body: () async throws -> Void) async {
            print("RUN \(name)")
            do {
                try await body()
                passed += 1
                print("PASS \(name)")
            } catch {
                failures.append(name)
                print("FAIL \(name): \(error)")
            }
        }

        await run("original-codec-release-debug-preserves-complete-identity") {
            let version = "גִרְסָה & / # e\u{301}", edition = "מהדורה 😀 + ?"
            for scheme in ["maktabah", "maktabah-debug"] {
                let url = try link(generation: "corpus/9", version: version, edition: edition, scheme: scheme)
                let request = try decoded(url, scheme: scheme)
                try check(request.originalURL.absoluteString == url.absoluteString, "Original URL discarded")
                try check(request.original.locator.versionID?.utf8.elementsEqual(version.utf8) == true, "Version changed")
                try check(request.original.locator.editionID?.utf8.elementsEqual(edition.utf8) == true, "Edition changed")
                try check(request.original.locator.corpusGeneration == "corpus/9", "Generation lost")
                try check(request.original.workTitle == "כותרת שהיא תצוגה בלבד", "Display metadata lost")
                try check(request.original.highlightText == "אבג 😀", "Highlight metadata lost")
                try check(request.original.requestID == "sender-id", "Original correlation metadata lost")
            }
        }
        await run("route-ownership-preserves-other-app-routes") {
            for value in ["maktabah://action", "maktabah://annotation?id=2", "maktabah://history?bkId=3", "maktabah://miniapps-result", "https://study", "hanlin://study", "maktabah-debug://study"] {
                try check(!MaktabahStudyLinkRequest.recognizes(URL(string: value)!, scheme: "maktabah"), "Consumed another route: \(value)")
            }
            try check(!MaktabahStudyLinkRequest.recognizes(try link(), scheme: "maktabah-debug"), "Debug consumed release scheme")
        }
        await run("duplicate-and-unknown-query-identity-is-rejected") {
            let valid = try link()
            for item in [URLQueryItem(name: "work", value: "book:2"), URLQueryItem(name: "version", value: nil), URLQueryItem(name: "future_edition", value: "x")] {
                var components = URLComponents(url: valid, resolvingAgainstBaseURL: false)!
                components.queryItems!.append(item)
                try refused(.malformed) { _ = try decoded(components.url!) }
            }
        }
        await run("url-authority-path-and-fragment-are-not-ignored") {
            let valid = try link()
            for variant in 0..<5 {
                var components = URLComponents(url: valid, resolvingAgainstBaseURL: false)!
                switch variant {
                case 0: components.user = "other"
                case 1: components.password = "secret"
                case 2: components.port = 9
                case 3: components.path = "/another-source"
                default: components.fragment = "replacement"
                }
                try refused(.malformed) { _ = try decoded(components.url!) }
            }
        }
        await run("version-edition-nil-empty-and-opaque-are-preserved-and-fenced") {
            let absent = try decoded(try link())
            try check(absent.original.locator.versionID == nil && absent.original.locator.editionID == nil, "Legacy optional identity changed")
            for value in ["", "v1", "e\u{301}"] {
                let version = try decoded(try link(version: value))
                try check(version.original.locator.versionID?.utf8.elementsEqual(value.utf8) == true, "Optional version conflated")
                try refused(.unsupportedVersion) { _ = try MaktabahStudyLinkResolution(request: version) }
                let edition = try decoded(try link(edition: value))
                try check(edition.original.locator.editionID?.utf8.elementsEqual(value.utf8) == true, "Optional edition conflated")
                try refused(.unsupportedEdition) { _ = try MaktabahStudyLinkResolution(request: edition) }
            }
        }
        await run("generation-is-not-a-native-profile-or-epoch") {
            var legacy = URLComponents(url: try link(), resolvingAgainstBaseURL: false)!
            legacy.queryItems!.removeAll { $0.name == "generation" }
            _ = try MaktabahStudyLinkResolution(request: decoded(legacy.url!))
            for generation in ["", "1", "Default", "corpus/2026"] {
                let request = try decoded(try link(generation: generation))
                try refused(.unsupportedGeneration) { _ = try MaktabahStudyLinkResolution(request: request) }
                try check(request.original.generation == generation, "Unsupported generation was rewritten")
            }
        }
        await run("otzaria-query-uses-exact-work-line-and-no-display-title") {
            let source = try MaktabahStudyLinkResolution(request: decoded(try link(title: "book:999", requestID: "local-authority-pretence")))
            try check(source.query.backend == .otzaria && source.query.workRef?.workKey == "book:47", "Wrong provider/work query")
            try check(source.query.section == "39" && source.query.text == nil, "Title became a reference query")
            let reference = try source.requireExactReference(.unique(.init(backend: .otzaria, workKey: "book:47", position: .legacyLine(39))))
            try check(reference.workKey == "book:47", "Exact proof changed")
        }
        await run("numeric-source-spelling-has-no-fallback-or-coercion") {
            for work in ["47", "book:0", "book:-1", "book:047", "book:+47", "book:9223372036854775808", "title:47"] {
                try refused(.unsupportedPosition) { _ = try MaktabahStudyLinkResolution(request: decoded(try link(work: work))) }
            }
            for position in ["-1", "+39", "039", "39.0", "3.9e1", "٣٩", "9223372036854775808", " "] {
                try refused(.unsupportedPosition) { _ = try MaktabahStudyLinkResolution(request: decoded(try link(position: position))) }
            }
        }
        await run("resolved-work-line-provider-and-revisions-cannot-drift") {
            let source = try MaktabahStudyLinkResolution(request: decoded(try link()))
            let wrong: [ActionTextRef] = [
                .init(backend: .otzaria, workKey: "book:48", position: .legacyLine(39)),
                .init(backend: .otzaria, workKey: "book:47", position: .legacyLine(40)),
                .init(backend: .sefaria, workKey: "book:47", position: .legacyLine(39)),
                .init(backend: .otzaria, workKey: "book:47", position: .legacyLine(39), catalogRevision: ""),
                .init(backend: .otzaria, workKey: "book:47", position: .legacyLine(39), dataRevision: "v1")]
            for reference in wrong { try refused(.sourceChanged) { _ = try source.requireExactReference(.unique(reference)) } }
        }
        await run("sefaria-original-provider-maps-canonical-source-without-title-guess") {
            let ref = "Genesis 1:3"
            let source = try MaktabahStudyLinkResolution(request: decoded(try link(provider: "sefaria", corpus: "sefaria_canonical", work: ref, kind: .canonicalRef, position: ref, title: "A different book")))
            try check(source.query.backend == .sefaria && source.query.text == ref && source.query.workRef == nil, "Original provider query changed")
            _ = try source.requireExactReference(.unique(.init(backend: .sefaria, workKey: "Genesis", position: .canonicalRef(ref))))
            try refused(.unsupportedPosition) { _ = try MaktabahStudyLinkResolution(request: decoded(try link(provider: "sefaria", corpus: "sefaria_canonical", work: "Genesis", kind: .canonicalRef, position: ref))) }
        }
        await run("canonical-equivalent-reference-is-not-an-identity-proof") {
            let composed = "Café 1:2", decomposed = "Cafe\u{301} 1:2"
            try check(composed == decomposed, "Fixture is not canonically equivalent")
            let source = try MaktabahStudyLinkResolution(request: decoded(try link(provider: "sefaria", corpus: "sefaria_canonical", work: decomposed, kind: .canonicalRef, position: decomposed)))
            _ = try source.requireExactReference(.unique(.init(backend: .sefaria, workKey: "Cafe\u{301}", position: .canonicalRef(decomposed))))
            try refused(.sourceChanged) { _ = try source.requireExactReference(.unique(.init(backend: .sefaria, workKey: "Café", position: .canonicalRef(composed)))) }
            try refused(.unsupportedPosition) { _ = try MaktabahStudyLinkResolution(request: decoded(try link(provider: "sefaria", corpus: "sefaria_canonical", work: composed, kind: .canonicalRef, position: decomposed))) }
        }
        await run("ambiguous-missing-and-unsupported-sources-do-not-open") {
            let source = try MaktabahStudyLinkResolution(request: decoded(try link()))
            try refused(.ambiguousSource) { _ = try source.requireExactReference(.ambiguous([])) }
            try refused(.sourceNotFound) { _ = try source.requireExactReference(.notFound) }
            try refused(.unsupportedProvider) { _ = try MaktabahStudyLinkResolution(request: decoded(try link(provider: "zayit"))) }
            try refused(.unsupportedCorpus) { _ = try MaktabahStudyLinkResolution(request: decoded(try link(corpus: "another"))) }
            try refused(.unsupportedAction) { _ = try MaktabahStudyLinkResolution(request: decoded(try link(action: .lookup))) }
            for kind in [PositionKind.lineRange, .pdfPage, .segment] {
                try refused(.unsupportedPosition) { _ = try MaktabahStudyLinkResolution(request: decoded(try link(kind: kind))) }
            }
        }
        await run("original-source-port-retains-native-invocation-and-one-query") {
            let source = try MaktabahStudyLinkResolution(request: decoded(try link()))
            let proven = ActionTextRef(backend: .otzaria, workKey: "book:47", position: .legacyLine(39))
            let probe = Probe(.unique(proven))
            let invocation = ActionPortInvocation(requestId: UUID(), snapshot: .init(backend: .otzaria, generation: 81), deadlineUptimeNanoseconds: 9_000)
            let result = try await source.resolve(using: probe, invocation: invocation)
            try check(result == proven, "Provider result changed")
            let captured = await probe.invocations
            try check(captured.count == 1 && captured[0].0 == source.query && captured[0].1 == invocation, "Invocation or source query changed")
            let wrong = Probe(.unique(proven))
            do {
                _ = try await source.resolve(using: wrong, invocation: .init(requestId: UUID(), snapshot: .init(backend: .sefaria, generation: 81), deadlineUptimeNanoseconds: 9_000))
                throw CheckFailure(description: "Cross-provider invocation accepted")
            } catch let failure as MaktabahStudyLinkFailure { try check(failure == .sourceChanged, "Wrong cross-provider failure") }
            try check(await wrong.invocations.isEmpty, "Queried a foreign active provider")
        }
        await run("untrusted-input-is-bounded-before-original-decoding") {
            let oversized = try link(highlight: String(repeating: "x", count: 131_073))
            try refused(.malformed) { _ = try decoded(oversized) }
            try refused(.malformed) { _ = try decoded(URL(string: "maktabah://study?action=open")!) }
        }

        print("RESULT passed=\(passed) failed=\(failures.count)")
        if !failures.isEmpty { throw CheckFailure(description: failures.joined(separator: ", ")) }
    }
}
