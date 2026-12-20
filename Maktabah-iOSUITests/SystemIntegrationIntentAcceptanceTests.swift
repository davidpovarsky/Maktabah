import AppIntentsTesting
import Foundation
import XCTest

/// Apple's public, out-of-process dispatch, already used by the original UI
/// suite. No app import, direct perform(), provider double or injected result.
class SystemIntegrationIntentAcceptanceTests: SystemIntegrationRuntimeBase {

    @MainActor
    func testBackgroundSystemIntentsFindSearchAndReadOriginalTextWithAppTerminated() async throws {
        let input = try prepareRuntime()
        let passage = try await originalPassage(input, resolvingEntityQueries: true)
        let result = try await runWithTerminatedApp(definitions.intents["GetMaktabahPassageTextIntent"]
            .makeIntent(passage: passage, maximumSegments: 1))
        let text: String = try result.value
        XCTAssertTrue(text.utf8.elementsEqual(input.source.text.utf8),
            "Actual system output must equal independently decoded original source bytes.")
        let output = XCTAttachment(string: text); output.name = "actual-system-intent-source-output"
        output.lifetime = .keepAlways; add(output)
        captureSystemState("background-intent-useful-original-result")
    }

    @MainActor
    func testBackgroundSearchIntentPagesOriginalResultsWithAppTerminated() async throws {
        let input = try prepareRuntime()
        let library = definitions.enums["MaktabahLibrarySource"].makeCase(input.source.backend)
        let mode = definitions.enums["MaktabahBackgroundSearchMode"].makeCase("phrase")
        let search = definitions.intents["SearchMaktabahLibraryIntent"]

        let firstResult = try await runWithTerminatedApp(search.makeIntent(
            library: library, text: input.source.searchQuery, mode: mode, limit: 2, wordDistance: 0))
        let first: [AnyAppEntity] = try firstResult.value
        XCTAssertFalse(first.isEmpty, "Require at least one hit from the original search fixture.")

        let secondResult = try await runWithTerminatedApp(search.makeIntent(
            library: library, text: input.source.searchQuery, mode: mode, limit: 1, wordDistance: 0, offset: 1))
        let second: [AnyAppEntity] = try secondResult.value
        XCTAssertEqual(second.map { $0.identifier.instanceIdentifier },
                       first.dropFirst().map { $0.identifier.instanceIdentifier },
                       "The native page must start after the first original result, even at the end of the search.")
        requireHostTerminated("actual background search pagination")
    }

    @MainActor
    func testBackgroundSystemIntentsListContentsAndReadOriginalTextWithAppTerminated() async throws {
        let input = try prepareRuntime()
        let witness = try XCTUnwrap(input.readActions, "Require genuine original read-action witnesses")
        let passage = try await originalCatalogContentsPassage(input, witness: witness)
        try await verifyReadActionText(passage, expected: witness.contents.read, label: "catalog-contents")
        captureSystemState("background-catalog-contents-original-result")
    }

    @MainActor
    func testBackgroundSystemIntentsResolveRelatedAndReadOriginalTextWithAppTerminated() async throws {
        let input = try prepareRuntime()
        let witness = try XCTUnwrap(input.readActions, "Require genuine original read-action witnesses")
        let passage = try await originalResolvedRelatedPassage(input, witness: witness)
        try await verifyReadActionText(passage, expected: witness.related.read, label: "resolved-related")
        captureSystemState("background-resolved-related-original-result")
    }

    @MainActor
    func testBackgroundSystemNoteCreatesOneOriginalDurableRowWithoutOpeningApp() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        let before = try store.counts(), passage = try await originalPassage(input)
        let note = "System intent " + UUID().uuidString + " — שָׁלוֹם / عَرَبِيّ / e\u{301}"
        let result = try await runWithTerminatedApp(definitions.intents["AddMaktabahNoteIntent"]
            .makeIntent(passage: passage, note: note))
        let record: String = try result.value
        let row = try XCTUnwrap(store.note(exactText: note))
        XCTAssertEqual(row.recordID, record)
        store.assertSelection(row, witness: nil)
        let after = try store.counts()
        XCTAssertEqual(after.annotations, before.annotations + 1)
        XCTAssertEqual(after.receipts, before.receipts + 1)
        requireHostTerminated("actual background intent transaction")
        try verifyOriginalAppNote(row, input: input)
    }

    @MainActor
    func testBackgroundInvalidReadEntityFailsWithoutOriginalStoreMutation() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        let before = try store.counts()
        let invalid = definitions.entities["MaktabahBackgroundLocationEntity"]
            .makeReference(identifier: "not-a-canonical-background-location-" + UUID().uuidString)
        var refused = false
        do {
            _ = try await runWithTerminatedApp(definitions.intents["GetMaktabahPassageTextIntent"]
                .makeIntent(passage: invalid, maximumSegments: 1))
        } catch { refused = true; attachError(error, name: "actual-system-invalid-entity-error") }
        XCTAssertTrue(refused)
        XCTAssertEqual(try store.counts(), before)
        requireHostTerminated("invalid read request")
    }

    @MainActor
    func testBackgroundInvalidNoteFailsWithoutOriginalStoreMutation() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        let before = try store.counts()
        let passage = try await originalPassage(input)
        var refused = false
        do {
            _ = try await runWithTerminatedApp(definitions.intents["AddMaktabahNoteIntent"]
                .makeIntent(passage: passage, note: "  \n  "))
        } catch { refused = true; attachError(error, name: "actual-system-invalid-note-error") }
        XCTAssertTrue(refused)
        XCTAssertEqual(try store.counts(), before)
        requireHostTerminated("invalid system requests")
    }

    @MainActor
    func testBackgroundFavoriteAddsAndRemovesThroughOriginalOwnerWithoutOpeningApp() async throws {
        let input = try prepareRuntime(), store = SystemIntegrationOriginalStore(input: input)
        XCTAssertFalse(try store.favorite(), "Use an initially un-favorited isolated test passage.")
        let passage = try await originalPassage(input)
        let added = try await runWithTerminatedApp(definitions.intents["SetMaktabahPassageFavoriteIntent"]
            .makeIntent(passage: passage, favorite: true))
        let addedValue: Bool = try added.value
        XCTAssertTrue(addedValue); XCTAssertTrue(try store.favorite())
        let removed = try await runWithTerminatedApp(definitions.intents["SetMaktabahPassageFavoriteIntent"]
            .makeIntent(passage: passage, favorite: false))
        let removedValue: Bool = try removed.value
        XCTAssertFalse(removedValue); XCTAssertFalse(try store.favorite())
        requireHostTerminated("both original favorite transactions")
    }
}

extension SystemIntegrationRuntimeBase {
    var definitions: IntentDefinitions {
        IntentDefinitions(bundleIdentifier: "com.davidpovarsky.chavrusatext")
    }

    @MainActor
    func restoreOriginalFavorite(_ input: SystemIntegrationRuntimeInput, favorite: Bool) async throws {
        let passage = try await originalPassage(input)
        let result = try await runWithTerminatedApp(definitions.intents["SetMaktabahPassageFavoriteIntent"]
            .makeIntent(passage: passage, favorite: favorite))
        let actual: Bool = try result.value
        XCTAssertEqual(actual, favorite)
        requireHostTerminated("original favorite fixture restoration")
    }

    @MainActor
    func originalPassage(_ input: SystemIntegrationRuntimeInput,
                         resolvingEntityQueries: Bool = false) async throws -> AnyAppEntity {
        let library = definitions.enums["MaktabahLibrarySource"].makeCase(input.source.backend)
        let found = try await runWithTerminatedApp(definitions.intents["FindMaktabahBooksIntent"]
            .makeIntent(library: library, query: input.source.title))
        let books: [AnyAppEntity] = try found.value
        let exactBooks = try books.filter {
            let identity = try sourceIdentity($0, prefix: "maktabah-work-v1.")
            return identity.backend == input.source.backend && identity.workKey == input.source.workKey
        }
        XCTAssertEqual(exactBooks.count, 1, "Real system catalog results must contain one original work identity.")
        var book = try XCTUnwrap(exactBooks.first)
        if resolvingEntityQueries {
            book = try await resolveOriginalEntity(book, type: "MaktabahBackgroundBookEntity",
                prefix: "maktabah-work-v1.", input: input, expectedLocator: nil)
        }
        let searched = try await runWithTerminatedApp(definitions.intents["SearchMaktabahLibraryIntent"]
            .makeIntent(library: library, text: input.source.searchQuery,
                mode: definitions.enums["MaktabahBackgroundSearchMode"].makeCase("phrase"),
                limit: 25, wordDistance: 0, book: book))
        let passages: [AnyAppEntity] = try searched.value
        let exactPassages = try passages.filter {
            try sourceIdentity($0, prefix: "maktabah-location-v1.").locator == input.source.locator
        }
        XCTAssertEqual(exactPassages.count, 1,
            "Actual original engine must find the independent source row; no fabricated entity reference.")
        let passage = try XCTUnwrap(exactPassages.first)
        guard resolvingEntityQueries else { return passage }
        return try await resolveOriginalEntity(passage, type: "MaktabahBackgroundLocationEntity",
            prefix: "maktabah-location-v1.", input: input, expectedLocator: input.source.locator)
    }

    @MainActor
    func originalCatalogContentsPassage(_ input: SystemIntegrationRuntimeInput,
        witness: SystemIntegrationRuntimeInput.ReadActions) async throws -> AnyAppEntity {
        let library = definitions.enums["MaktabahLibrarySource"].makeCase(input.source.backend)
        let result = try await runWithTerminatedApp(definitions.intents["ListMaktabahBooksIntent"]
            .makeIntent(library: library, limit: witness.catalog.limit, offset: witness.catalog.offset))
        let books: [AnyAppEntity] = try result.value
        try assertReadActionIdentities(books, expected: witness.catalog.entries, books: true)
        let secondResult = try await runWithTerminatedApp(definitions.intents["ListMaktabahBooksIntent"]
            .makeIntent(library: library, limit: 1, offset: witness.catalog.offset + 1))
        let second: [AnyAppEntity] = try secondResult.value
        try assertReadActionIdentities(second, expected: Array(witness.catalog.entries.suffix(1)), books: true)
        let repeatedResult = try await runWithTerminatedApp(definitions.intents["ListMaktabahBooksIntent"]
            .makeIntent(library: library, limit: witness.catalog.limit, offset: witness.catalog.offset))
        let repeated: [AnyAppEntity] = try repeatedResult.value
        XCTAssertEqual(repeated.map { $0.identifier.instanceIdentifier }, books.map { $0.identifier.instanceIdentifier },
                       "The original source must retain its stable catalog identifiers across pages")
        let matches = try books.filter {
            let actual = try sourceIdentity($0, prefix: "maktabah-work-v1.")
            return actual.backend == input.source.backend && actual.workKey == witness.catalog.workKey
        }
        XCTAssertEqual(matches.count, 1)
        let book = try XCTUnwrap(matches.first)
        let contentsResult = try await runWithTerminatedApp(definitions.intents["GetMaktabahContentsIntent"]
            .makeIntent(book: book, limit: witness.contents.limit))
        let contents: [AnyAppEntity] = try contentsResult.value
        try assertReadActionIdentities(contents, expected: witness.contents.entries, books: false)
        return try XCTUnwrap(contents.first, "Actual original TOC result must be useful to the following intent")
    }

    @MainActor
    func originalResolvedRelatedPassage(_ input: SystemIntegrationRuntimeInput,
        witness: SystemIntegrationRuntimeInput.ReadActions) async throws -> AnyAppEntity {
        let library = definitions.enums["MaktabahLibrarySource"].makeCase(input.source.backend)
        let resolvedResult = try await runWithTerminatedApp(definitions.intents["ResolveMaktabahReferenceIntent"]
            .makeIntent(library: library, reference: witness.reference.input))
        let resolved: [AnyAppEntity] = try resolvedResult.value
        try assertReadActionIdentities(resolved, expected: [witness.reference.expected], books: false)
        let source = try XCTUnwrap(resolved.first)
        let relatedResult = try await runWithTerminatedApp(definitions.intents["GetMaktabahRelatedSourcesIntent"]
            .makeIntent(passage: source, limit: witness.related.limit))
        let related: [AnyAppEntity] = try relatedResult.value
        try assertReadActionIdentities(related, expected: witness.related.entries, books: false)
        return try XCTUnwrap(related.first, "Actual original related result must be useful to the following intent")
    }

    @MainActor
    private func assertReadActionIdentities(_ values: [AnyAppEntity],
        expected: [SystemIntegrationRuntimeInput.ReadActions.Identity], books: Bool) throws {
        XCTAssertEqual(values.count, expected.count, "Actual bounded results differ from the independent original provider")
        for (value, witness) in zip(values, expected) {
            let identity = try sourceIdentity(value, prefix: books ? "maktabah-work-v1." : "maktabah-location-v1.")
            XCTAssertEqual(identity.backend, witness.backend)
            XCTAssertEqual(identity.workKey, witness.workKey)
            if !books { XCTAssertEqual(identity.locator, witness.locator) }
        }
        let data = try JSONSerialization.data(withJSONObject: values.map { $0.identifier.instanceIdentifier },
                                             options: [.sortedKeys])
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.json")
        attachment.name = books ? "actual-system-catalog-entities" : "actual-system-location-entities"
        attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor
    func verifyReadActionText(_ passage: AnyAppEntity,
        expected: SystemIntegrationRuntimeInput.ReadActions.Text, label: String) async throws {
        XCTAssertEqual(try sourceIdentity(passage, prefix: "maktabah-location-v1.").locator, expected.locator)
        let result = try await runWithTerminatedApp(definitions.intents["GetMaktabahPassageTextIntent"]
            .makeIntent(passage: passage, maximumSegments: 1))
        let text: String = try result.value
        XCTAssertTrue(text.utf8.elementsEqual(expected.text.utf8),
                      "The actual returned entity must read the independent original section bytes")
        XCTAssertEqual(SystemIntegrationRuntimeInput.sha256(Data(text.utf8)), expected.sourceSHA256)
        let attachment = XCTAttachment(string: text); attachment.name = "actual-system-" + label + "-text"
        attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor
    private func resolveOriginalEntity(_ entity: AnyAppEntity, type: String, prefix: String,
                                       input: SystemIntegrationRuntimeInput,
                                       expectedLocator: String?) async throws -> AnyAppEntity {
        // Dispatch the public query itself with an actual returned identifier.
        // Passing a populated entity between intents alone does not explicitly
        // exercise successful resolution through both default EntityQueries.
        let identifier = entity.identifier.instanceIdentifier
        let definition = definitions.entities[type]
        let entities = try await runWithTerminatedApp(named: "EntityQuery \(type) / \(identifier)") {
            try await definition.entities(identifiers: [identifier])
        }
        XCTAssertEqual(entities.count, 1, "The actual system query must resolve exactly one original entity.")
        let resolved = try XCTUnwrap(entities.first)
        XCTAssertEqual(resolved.identifier.instanceIdentifier, identifier)
        let identity = try sourceIdentity(resolved, prefix: prefix)
        XCTAssertEqual(identity.backend, input.source.backend)
        XCTAssertEqual(identity.workKey, input.source.workKey)
        XCTAssertEqual(identity.locator, expectedLocator)
        return resolved
    }

    @MainActor
    func runWithTerminatedApp(_ intent: AnyAppIntent) async throws -> ResolvedIntentResult {
        try await runWithTerminatedApp(named: String(describing: intent)) {
            try await intent.run()
        }
    }

    @MainActor
    func runWithTerminatedApp<Value: Sendable>(named operation: String,
        perform: @MainActor () async throws -> Value) async throws -> Value {
        requireHostTerminated("before \(operation)")
        let monitor = Task { @MainActor [app] in
            var observations: [[String: Double]] = []
            repeat {
                observations.append(["uptime": ProcessInfo.processInfo.systemUptime,
                                     "state": Double(app!.state.rawValue)])
                if Task.isCancelled { break }
                try? await Task.sleep(for: .milliseconds(100))
            } while !Task.isCancelled
            observations.append(["uptime": ProcessInfo.processInfo.systemUptime,
                                 "state": Double(app!.state.rawValue)])
            return observations
        }
        do {
            let result = try await perform()
            monitor.cancel()
            try verifyProcessObservations(await monitor.value, operation: operation)
            requireHostTerminated("after \(operation)")
            return result
        } catch {
            monitor.cancel()
            try verifyProcessObservations(await monitor.value, operation: operation)
            requireHostTerminated("failed \(operation)")
            throw error
        }
    }

    private func verifyProcessObservations(_ observations: [[String: Double]], operation: String) throws {
        XCTAssertFalse(observations.isEmpty)
        XCTAssertTrue(observations.allSatisfy { $0["state"] == Double(XCUIApplication.State.notRunning.rawValue) },
            "The containing app must remain terminated, including while OS dispatch is in progress.")
        let evidence: [String: Any] = ["transport": "Apple AppIntentsTesting / actual installed intent or entity query",
            "operation": operation, "samplingIntervalMilliseconds": 100, "observations": observations,
            "scope": "Public XCUIApplication state samples; retain OS process trace alongside xcresult."]
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: evidence, options: [.sortedKeys]),
                                       uniformTypeIdentifier: "public.json")
        attachment.name = "actual-system-intent-containing-app-state"; attachment.lifetime = .keepAlways; add(attachment)
    }

    private struct SourceIdentity: Decodable {
        struct Position: Decodable {
            let kind: String
            let value: Value
            enum Value: Decodable {
                case integer(Int), string(String)
                init(from decoder: Decoder) throws {
                    let container = try decoder.singleValueContainer()
                    if let value = try? container.decode(Int.self) { self = .integer(value) }
                    else { self = .string(try container.decode(String.self)) }
                }
            }
        }
        let backend: String
        let workKey: String
        let position: Position?
        var locator: String? {
            guard let position else { return nil }
            switch (position.kind, position.value) {
            case ("legacyLine", .integer(let value)): return "\(backend)|\(workKey)|line:\(value)"
            case ("canonicalRef", .string(let value)): return "\(backend)|\(workKey)|ref:\(value)"
            default: return nil
            }
        }
    }

    /// Decode transport fields solely to compare returned identity to an
    /// independent SQL/source oracle. This never resolves or creates a provider.
    private func sourceIdentity(_ entity: AnyAppEntity, prefix: String) throws -> SourceIdentity {
        let identifier = entity.identifier.instanceIdentifier
        XCTAssertTrue(identifier.hasPrefix(prefix))
        var payload = String(identifier.dropFirst(prefix.count))
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        return try JSONDecoder().decode(SourceIdentity.self,
            from: XCTUnwrap(Data(base64Encoded: payload)))
    }

    func attachError(_ error: Error, name: String) {
        let attachment = XCTAttachment(string: String(describing: error))
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
