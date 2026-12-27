import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

package struct UTF16Range: Sendable {
    package let startUTF16: Int
    package let endUTF16: Int

    package init(startUTF16: Int, endUTF16: Int) {
        self.startUTF16 = startUTF16
        self.endUTF16 = endUTF16
    }
}

package struct ReadrPDFTextTarget: Sendable, Equatable {
    package let pageIndex: Int
    package let range: UTF16Range
    package let expectedText: String
    package let pageTextSHA256: String

    package init(pageIndex: Int, range: UTF16Range, expectedText: String, pageTextSHA256: String) {
        self.pageIndex = pageIndex
        self.range = range
        self.expectedText = expectedText
        self.pageTextSHA256 = pageTextSHA256
    }

    package func validatedRange(in pageText: String) -> NSRange? {
        guard pageIndex >= 0, range.startUTF16 >= 0, range.endUTF16 > range.startUTF16,
              !expectedText.isEmpty else { return nil }
        let result = NSRange(location: range.startUTF16, length: range.endUTF16 - range.startUTF16)
        guard let literal = ReadrPDFTextSlice.literal(in: pageText, range: result),
              literal.utf16.elementsEqual(expectedText.utf16),
              ReadrPDFSourceDigest.sha256(pageText) == pageTextSHA256 else { return nil }
        return result
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pageIndex == rhs.pageIndex && lhs.range.startUTF16 == rhs.range.startUTF16
            && lhs.range.endUTF16 == rhs.range.endUTF16
            && lhs.expectedText.utf16.elementsEqual(rhs.expectedText.utf16)
            && lhs.pageTextSHA256 == rhs.pageTextSHA256
    }
}

package enum ReadrPDFTextSlice {
    /// Accept Unicode scalar boundaries, including boundaries beside niqqud
    /// inside a grapheme. Reject half of a surrogate pair before it can be
    /// repaired to a replacement character and mistaken for literal source.
    package static func literal(in text: String, range: NSRange) -> String? {
        let units = text.utf16
        let length = units.count
        guard range.location >= 0, range.location < length, range.length > 0,
              range.length <= length - range.location else { return nil }
        let start = units.index(units.startIndex, offsetBy: range.location)
        let end = units.index(start, offsetBy: range.length)
        return String(units[start..<end])
    }
}

/// PDF page-space values from this reader's actual native document. The
/// ephemeral identity prevents applying an old outline to a replacement PDF.
package struct ReadrPDFDestinationTarget: Sendable, Equatable {
    package let documentIdentity: UUID
    package let pageIndex: Int
    package let point: CGPoint
    package let zoom: CGFloat

    package init(documentIdentity: UUID, pageIndex: Int, point: CGPoint, zoom: CGFloat) {
        self.documentIdentity = documentIdentity
        self.pageIndex = pageIndex
        self.point = point
        self.zoom = zoom
    }
}

package enum ReadrPDFSourceDigest {
    package static func sha256(_ text: String) -> String {
        PDFDigest.hex(Data(text.utf8))
    }
}
