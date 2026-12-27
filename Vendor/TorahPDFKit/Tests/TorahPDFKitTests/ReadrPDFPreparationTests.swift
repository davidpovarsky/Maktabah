#if canImport(UIKit)
import PDFKit
import Testing
import UIKit
@testable import TorahPDFKit
import PDFTextModel

@MainActor
@Suite("Cold live PDF capture", .serialized)
struct ReadrPDFPreparationTests {
    @Test func coldCaptureSuspendsWhilePageIsIncompleteAndCancellationCannotPublish() async throws {
        let fixture = try ReadrPDFTestColumns(mode: "words")
        let page = try #require(fixture.document.page(at: 0))
        var turns = 0
        var pulse: Task<Void, Never>?
        var slices = 0
        let start = ContinuousClock.now
        var firstPulse: Duration?
        let task = Task { @MainActor in
            try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true }, didSlice: { count in
                #expect(count <= 64)
                slices += 1
                if pulse == nil {
                    pulse = Task { @MainActor in
                        firstPulse = start.duration(to: .now)
                        turns += 1
                    }
                }
            })
        }
        let model = try await task.value
        #expect(slices > 1)
        #expect(turns == 1)
        let delay = try #require(firstPulse)
        #expect(delay < start.duration(to: .now))
        #expect(model.text.contains("ומקור דברי רבינו"))
        var repeatedSlices = 0
        _ = try await ReadrPDFPageGeometry.prepare(page, isCurrent: { true }, didSlice: { _ in repeatedSlices += 1 })
        #expect(repeatedSlices == 0)

        let second = try ReadrPDFTestColumns(mode: "visual")
        let other = try #require(second.document.page(at: 0))
        var cancelledAt = 0
        let cancelled = Task { @MainActor in
            try await ReadrPDFPageGeometry.prepare(other, isCurrent: { true }, didSlice: { _ in
                cancelledAt += 1
                withUnsafeCurrentTask { $0?.cancel() }
            })
        }
        do {
            _ = try await cancelled.value
            Issue.record("Cancelled PDFKit capture published a model")
        } catch is CancellationError {
            #expect(cancelledAt == 1)
            #expect(ReadrPDFPageGeometry.cached(other) == nil)
        }
        withExtendedLifetime((fixture, second)) {}
    }

}
#endif
