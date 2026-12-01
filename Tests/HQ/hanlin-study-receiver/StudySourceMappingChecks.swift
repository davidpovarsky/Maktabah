import Foundation
import OtzariaActionCore
import TorahLibraryKit

private struct MappingFailure: Error, CustomStringConvertible { let description: String }
private func check(_ value: Bool, _ message: String) throws {
    if !value { throw MappingFailure(description: message) }
}
private func refused(_ body: () throws -> Void) throws {
    do { try body() }
    catch is MaktabahStudyLinkFailure { return }
    throw MappingFailure(description: "Unproved identity accepted")
}
private func source(work: String = "book:47", version: String? = nil, generation: String = "default") throws -> MaktabahStudyLinkResolution {
    let locator = SourceLocator(providerID: "otzaria", corpusID: "canonical", corpusGeneration: generation,
        workKey: work, positionKind: .line, positionValue: "39", versionID: version)
    let url = TorahStudyDeepLink(locator: locator, generation: generation, workTitle: "Untrusted title", requestID: "sender-authority").url()!
    return try .init(request: MaktabahStudyLinkRequest.decode(url, scheme: "maktabah"))
}

private actor NativePortProbe: ActionResolverDataPort {
    var calls: [(ActionTextRef, ActionPortInvocation)] = []
    let result: ActionTextRef?
    init(result: ActionTextRef? = nil) { self.result = result }
    func catalog(for backend: ActionBackendID, invocation: ActionPortInvocation) async throws -> [ActionCatalogEntry] {
        throw MappingFailure(description: "Unexpected parallel catalog")
    }
    func referenceCandidates(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> {
        throw MappingFailure(description: "The original row was replaced by a title/legacy query")
    }
    func validate(_ ref: ActionTextRef, invocation: ActionPortInvocation) async throws -> ActionTextRef {
        calls.append((ref, invocation))
        return result ?? ref
    }
}

@main private struct StudySourceMappingChecks {
    static func main() async throws {
        var passed = 0, failures: [String] = []
        func run(_ name: String, _ body: () async throws -> Void) async {
            print("RUN \(name)")
            do { try await body(); passed += 1; print("PASS \(name)") }
            catch { failures.append(name); print("FAIL \(name): \(error)") }
        }
        let path = "תורה/מקור/Cafe\u{301}.txt"
        let invocation = ActionPortInvocation(requestId: UUID(), snapshot: .init(backend: .otzaria, generation: 72), deadlineUptimeNanoseconds: 9_000)

        await run("legacy-id-maps-only-to-the-original-returned-catalog-key") {
            let mapping = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:47", resolvedBookID: 47, resolvedWorkKey: path)
            try check(mapping.bookID == 47 && mapping.legacyWorkKey == "book:47", "Original row ID changed")
            try check(mapping.canonicalWorkKey.utf8.elementsEqual(path.utf8), "Stable path bytes changed")
            let projected = try mapping.project(.init(backend: .otzaria, workKey: "book:47", position: .legacyLine(39)), to: path)
            try check(projected.workKey.utf8.elementsEqual(path.utf8) && projected.position == .legacyLine(39), "Wrong source projection")
            try refused { _ = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:47", resolvedBookID: 48, resolvedWorkKey: path) }
        }
        await run("source-row-proof-rejects-title-trim-and-unicode-aliases") {
            for key in ["Untrusted title", " " + path, path + " ", "תורה/מקור/Café.txt"] {
                try refused { _ = try MaktabahOtzariaWorkIdentity(requestedWorkKey: key, resolvedBookID: 47, resolvedWorkKey: path) }
            }
            try refused { _ = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:47", resolvedBookID: 0, resolvedWorkKey: path) }
            try refused { _ = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:47", resolvedBookID: 47, resolvedWorkKey: "") }
        }
        await run("same-row-section-segment-and-adjacency-references-retain-positions") {
            let mapping = try MaktabahOtzariaWorkIdentity(requestedWorkKey: path, resolvedBookID: 47, resolvedWorkKey: path)
            for line in [Int64(0), 38, 39, 40, Int64.max] {
                for originalKey in ["book:47", path] {
                    let original = ActionTextRef(backend: .otzaria, workKey: originalKey, position: .legacyLine(line),
                        catalogRevision: "e\u{301}", dataRevision: "")
                    let projected = try mapping.project(original, to: path)
                    try check(projected.position == original.position, "Position changed")
                    try check(projected.catalogRevision?.utf8.elementsEqual("e\u{301}".utf8) == true, "Revision bytes changed")
                    try check(projected.dataRevision == "", "Empty revision conflated with nil")
                }
            }
        }
        await run("foreign-segment-adjacent-provider-or-target-is-refused") {
            let mapping = try MaktabahOtzariaWorkIdentity(requestedWorkKey: path, resolvedBookID: 47, resolvedWorkKey: path)
            let invalid: [ActionTextRef] = [
                .init(backend: .otzaria, workKey: "book:48", position: .legacyLine(39)),
                .init(backend: .otzaria, workKey: "תורה/מקור/Café.txt", position: .legacyLine(39)),
                .init(backend: .sefaria, workKey: path, position: .legacyLine(39)),
                .init(backend: .otzaria, workKey: path, position: .canonicalRef("chapter 39")),
                .init(backend: .otzaria, workKey: path, position: .legacyLine(-1))]
            for reference in invalid { try refused { _ = try mapping.project(reference, to: path) } }
            try refused { _ = try mapping.project(.init(backend: .otzaria, workKey: path, position: .legacyLine(39)), to: "another.txt") }
        }
        await run("mapped-source-enters-original-validation-with-native-invocation") {
            let requested = try source()
            let mapping = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:47", resolvedBookID: 47, resolvedWorkKey: path)
            let port = NativePortProbe()
            let result = try await requested.resolveOtzaria(using: port, identity: mapping, invocation: invocation)
            let calls = await port.calls
            try check(calls.count == 1 && calls[0].1 == invocation, "Invocation was replaced/imported")
            try check(calls[0].0.workKey.utf8.elementsEqual(path.utf8), "Legacy key bypassed the actual catalog")
            try check(result.workKey.utf8.elementsEqual(path.utf8) && result.position == .legacyLine(39), "Validated source changed")
            try check(requested.request.original.locator.workKey == "book:47", "Original imported identity was overwritten")
        }
        await run("another-row-mapping-is-refused-before-the-provider-call") {
            let mapping = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:48", resolvedBookID: 48, resolvedWorkKey: path)
            let port = NativePortProbe()
            do {
                _ = try await source().resolveOtzaria(using: port, identity: mapping, invocation: invocation)
                throw MappingFailure(description: "Foreign row was adopted")
            } catch is MaktabahStudyLinkFailure {}
            try check(await port.calls.isEmpty, "Foreign source reached original provider")
        }
        await run("provider-cannot-change-mapped-key-line-backend-or-revisions") {
            let requested = try source()
            let mapping = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:47", resolvedBookID: 47, resolvedWorkKey: path)
            let invalid: [ActionTextRef] = [
                .init(backend: .otzaria, workKey: "תורה/מקור/Café.txt", position: .legacyLine(39)),
                .init(backend: .otzaria, workKey: path, position: .legacyLine(40)),
                .init(backend: .sefaria, workKey: path, position: .legacyLine(39)),
                .init(backend: .otzaria, workKey: path, position: .legacyLine(39), dataRevision: "")]
            for reference in invalid {
                do {
                    _ = try await requested.resolveOtzaria(using: NativePortProbe(result: reference), identity: mapping, invocation: invocation)
                    throw MappingFailure(description: "Changed provider identity accepted")
                } catch is MaktabahStudyLinkFailure {}
            }
        }
        await run("mapped-path-does-not-enable-editions-generations-or-foreign-snapshots") {
            try refused { _ = try source(version: "edition-required") }
            try refused { _ = try source(generation: "another-corpus") }
            let mapping = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:47", resolvedBookID: 47, resolvedWorkKey: path)
            let port = NativePortProbe()
            do {
                _ = try await source().resolveOtzaria(using: port, identity: mapping,
                    invocation: .init(requestId: UUID(), snapshot: .init(backend: .sefaria, generation: 72), deadlineUptimeNanoseconds: 9_000))
                throw MappingFailure(description: "Foreign snapshot accepted")
            } catch is MaktabahStudyLinkFailure {}
            try check(await port.calls.isEmpty, "Foreign snapshot performed a provider call")
        }
        await run("original-catalog-without-file-path-retains-legacy-identity") {
            let mapping = try MaktabahOtzariaWorkIdentity(requestedWorkKey: "book:47", resolvedBookID: 47, resolvedWorkKey: "book:47")
            let port = NativePortProbe()
            let result = try await source().resolveOtzaria(using: port, identity: mapping, invocation: invocation)
            try check(result.workKey == "book:47" && result.position == .legacyLine(39), "Legacy catalog changed")
        }
        print("RESULT passed=\(passed) failed=\(failures.count)")
        if !failures.isEmpty { throw MappingFailure(description: failures.joined(separator: ", ")) }
    }
}
