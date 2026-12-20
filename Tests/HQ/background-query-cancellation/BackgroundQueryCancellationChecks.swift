import Foundation

struct QueryCheck: Codable {
    let name: String
    let passed: Bool
    let outcome: String
    let publishedEntities: Int
    let providerCalls: Int
    let providerReplies: Int
}
enum QueryOutcome {
    case values([String]), cancelled, invalidArgument, invalidIdentity, providerError, other(String)
    var label: String {
        switch self {
        case .values: "values"
        case .cancelled: "cancelled"
        case .invalidArgument: "invalidArgument"
        case .invalidIdentity: "invalidIdentity"
        case .providerError: "providerError"
        case .other(let value): value
        }
    }
    var values: [String] { if case .values(let value) = self { value } else { [] } }
}

@main @MainActor struct BackgroundQueryCancellationChecks {
    typealias Operation = @MainActor @Sendable () async throws -> [String]
    static func result(_ task: Task<[String], Error>) async -> QueryOutcome {
        do { return .values(try await task.value) }
        catch is CancellationError { return .cancelled }
        catch BackgroundActionFailure.invalidArgument(_) { return .invalidArgument }
        catch BackgroundActionFailure.invalidIdentity { return .invalidIdentity }
        catch QueryFixtureProviderError.unavailable { return .providerError }
        catch { return .other(String(describing: error)) }
    }
    static func check(_ name: String, mode: MaktabahBackgroundLibraryService.Mode = .live,
                      preCancelled: Bool = false, cancelAfterSuspension: Bool = false,
                      expected: String, count: Int = 0, calls: Int,
                      extra: @MainActor (QueryOutcome) -> Bool = { _ in true },
                      _ operation: @escaping Operation) async -> QueryCheck {
        let service = MaktabahBackgroundLibraryService.shared
        service.reset(mode)
        let task = Task { @MainActor in try await operation() }
        if preCancelled { task.cancel() }
        if cancelAfterSuspension {
            await service.gate.waitForEntry()
            task.cancel()
            service.gate.resume()
        }
        let outcome = await result(task)
        let passed = outcome.label == expected && outcome.values.count == count
            && service.calls.count == calls && extra(outcome)
            && (!cancelAfterSuspension || service.replies == 1)
        return .init(name: name, passed: passed, outcome: outcome.label,
                     publishedEntities: outcome.values.count,
                     providerCalls: service.calls.count, providerReplies: service.replies)
    }
    static func main() async throws {
        let book = MaktabahBackgroundBookQuery()
        let location = MaktabahBackgroundLocationQuery()
        let workRef = ActionWorkRef(backend: .otzaria, workKey: "fixture-book")
        let textRef = ActionTextRef(backend: .otzaria, workKey: "fixture-book", position: .legacyLine(7))
        let workID = try BackgroundEntityIdentity.work(workRef)
        let textID = try BackgroundEntityIdentity.location(textRef)
        let service = MaktabahBackgroundLibraryService.shared
        var rows: [QueryCheck] = []

        rows.append(await check("cancelled_empty_book_ids", preCancelled: true, expected: "cancelled", calls: 0) { try await book.entities(for: []).map(\.id) })
        rows.append(await check("cancelled_empty_location_ids", preCancelled: true, expected: "cancelled", calls: 0) { try await location.entities(for: []).map(\.id) })
        rows.append(await check("cancelled_location_suggestions", preCancelled: true, expected: "cancelled", calls: 0) { try await location.suggestedEntities().map(\.id) })
        rows.append(await check("cancelled_book_overlimit", preCancelled: true, expected: "cancelled", calls: 0) { try await book.entities(for: Array(repeating: workID, count: 101)).map(\.id) })
        rows.append(await check("cancelled_location_overlimit", preCancelled: true, expected: "cancelled", calls: 0) { try await location.entities(for: Array(repeating: textID, count: 26)).map(\.id) })
        rows.append(await check("cancelled_book_matching_before_service", preCancelled: true, expected: "cancelled", calls: 0) { try await book.entities(matching: "בראשית").map(\.id) })
        rows.append(await check("cancelled_book_suggestions_before_service", preCancelled: true, expected: "cancelled", calls: 0) { try await book.suggestedEntities().map(\.id) })
        rows.append(await check("cancelled_location_matching_before_service", preCancelled: true, expected: "cancelled", calls: 0) { try await location.entities(matching: "Genesis 1:1").map(\.id) })
        rows.append(await check("cancelled_suspended_book_ids_no_publication", mode: .suspended, cancelAfterSuspension: true, expected: "cancelled", calls: 1) { try await book.entities(for: [workID]).map(\.id) })
        rows.append(await check("cancelled_suspended_location_ids_no_publication", mode: .suspended, cancelAfterSuspension: true, expected: "cancelled", calls: 1) { try await location.entities(for: [textID]).map(\.id) })
        rows.append(await check("cancelled_suspended_book_matching_no_publication", mode: .suspended, cancelAfterSuspension: true, expected: "cancelled", calls: 1) { try await book.entities(matching: "בראשית").map(\.id) })
        rows.append(await check("cancelled_suspended_book_suggestions_no_publication", mode: .suspended, cancelAfterSuspension: true, expected: "cancelled", calls: 1) { try await book.suggestedEntities().map(\.id) })
        rows.append(await check("cancelled_suspended_location_matching_no_publication", mode: .suspended, cancelAfterSuspension: true, expected: "cancelled", calls: 1) { try await location.entities(matching: "Genesis 1:1").map(\.id) })

        rows.append(await check("active_empty_book_ids", expected: "values", calls: 0) { try await book.entities(for: []).map(\.id) })
        rows.append(await check("active_empty_location_ids", expected: "values", calls: 0) { try await location.entities(for: []).map(\.id) })
        rows.append(await check("active_location_suggestions", expected: "values", calls: 0) { try await location.suggestedEntities().map(\.id) })
        rows.append(await check("active_book_batch100", expected: "values", count: 100, calls: 100, extra: { $0.values.allSatisfy { $0 == workID } }) { try await book.entities(for: Array(repeating: workID, count: 100)).map(\.id) })
        rows.append(await check("active_book_batch101", expected: "values", count: 101, calls: 101, extra: { $0.values.allSatisfy { $0 == workID } }) { try await book.entities(for: Array(repeating: workID, count: 101)).map(\.id) })
        rows.append(await check("active_location_batch25", expected: "values", count: 25, calls: 25, extra: { $0.values.allSatisfy { $0 == textID } && service.maximumSegments.allSatisfy { $0 == 32 } }) { try await location.entities(for: Array(repeating: textID, count: 25)).map(\.id) })
        rows.append(await check("active_location_batch101", expected: "values", count: 101, calls: 101, extra: { $0.values.allSatisfy { $0 == textID } && service.maximumSegments.allSatisfy { $0 == 32 } }) { try await location.entities(for: Array(repeating: textID, count: 101)).map(\.id) })
        rows.append(await check("active_book_invalid_identifier", expected: "invalidIdentity", calls: 0) { try await book.entities(for: ["not-an-identity"]).map(\.id) })
        rows.append(await check("active_location_invalid_identifier", expected: "invalidIdentity", calls: 0) { try await location.entities(for: ["not-an-identity"]).map(\.id) })
        rows.append(await check("cancelled_nonempty_book_ids", preCancelled: true, expected: "cancelled", calls: 0) { try await book.entities(for: [workID]).map(\.id) })
        rows.append(await check("cancelled_nonempty_location_ids", preCancelled: true, expected: "cancelled", calls: 0) { try await location.entities(for: [textID]).map(\.id) })
        rows.append(await check("active_book_matching_selected_library", expected: "values", count: 1, calls: 1, extra: { value in service.selectedBackends == [.sefaria] && value.values.first == (try? BackgroundEntityIdentity.work(.init(backend: .sefaria, workKey: "fixture-book"))) }) { try await book.entities(matching: "בראשית").map(\.id) })
        rows.append(await check("active_book_suggestions_limit20", expected: "values", count: 2, calls: 1, extra: { _ in service.selectedBackends == [.sefaria] && service.limits == [20] }) { try await book.suggestedEntities().map(\.id) })
        rows.append(await check("active_location_reference_title_fallback", expected: "values", count: 1, calls: 1, extra: { $0.values == ["Genesis 1:1"] && service.selectedBackends == [.sefaria] }) { try await location.entities(matching: "Genesis 1:1").map(\.name) })
        rows.append(await check("active_location_matching_segment", expected: "values", count: 1, calls: 1, extra: { $0.values == ["בְּרֵאשִׁית"] && service.maximumSegments == [32] }) { try await location.entities(for: [textID]).map(\.excerpt) })
        rows.append(await check("active_provider_error_preserved", mode: .providerError, expected: "providerError", calls: 1) { try await book.entities(matching: "בראשית").map(\.id) })
        rows.append(await check("active_provider_cancellation_preserved", mode: .providerCancellation, expected: "cancelled", calls: 1) { try await location.entities(matching: "Genesis 1:1").map(\.id) })
        precondition(rows.count == 30 && Set(rows.map(\.name)).count == 30)
        let data = try JSONEncoder().encode(rows)
        print(String(decoding: data, as: UTF8.self))
        if rows.contains(where: { !$0.passed }) { exit(1) }
    }
}
