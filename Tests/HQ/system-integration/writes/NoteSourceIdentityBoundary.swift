import Foundation
import OtzariaActionCore

// The source-selection body and complete original reading service/facade execute.
// App Group activation is redirected to this component boundary; the annotation
// factory only records its entry arguments. No user database or note is written.
struct MaktabahBackgroundNoteDraft {
    let segment: LibraryTextSegment
    let work: LibraryWork
}
@MainActor enum MaktabahBackgroundNoteDraftFactory {
    static var calls = 0
    static func make(segment: LibraryTextSegment, work: LibraryWork, requestID: UUID,
                     note: String?, selectedText: String?, selectedRange: NSRange?,
                     textMode: LibraryReaderTextMode) throws -> MaktabahBackgroundNoteDraft {
        calls += 1
        // Record only. Do not implement or simulate the original factory.
        return .init(segment: segment, work: work)
    }
}
