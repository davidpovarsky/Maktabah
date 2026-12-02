import Foundation

/// A bounded view into one source-owned section. The requested segment remains
/// in the window even when it is far beyond the section's first segments.
struct LibraryTextSectionWindow: Sendable {
    let segments: [LibraryTextSegment]
    let totalSegments: Int
    let sourceStartIndex: Int
    let isTruncated: Bool

    static func make(section: LibraryTextSection, focus: TextLocator,
                     maximumSegments: Int) throws -> LibraryTextSectionWindow {
        guard (1...100).contains(maximumSegments) else { throw LibraryBackendError.invalidResponse("Invalid maximum segment count.") }
        guard !section.segments.isEmpty, section.locator.backend == focus.backend,
              section.locator.workKey == focus.workKey,
              section.segments.allSatisfy({ $0.locator.backend == focus.backend && $0.locator.workKey == focus.workKey }) else {
            throw LibraryBackendError.invalidLocator
        }
        let start: Int
        if focus == section.locator {
            start = section.segments.startIndex
        } else if let exact = section.segments.firstIndex(where: { $0.locator == focus }) {
            start = exact
        } else {
            throw LibraryBackendError.invalidLocator
        }
        let end = start + min(maximumSegments, section.segments.endIndex - start)
        return .init(segments: Array(section.segments[start..<end]), totalSegments: section.segments.count,
                     sourceStartIndex: start, isTruncated: start > section.segments.startIndex || end < section.segments.endIndex)
    }
}
