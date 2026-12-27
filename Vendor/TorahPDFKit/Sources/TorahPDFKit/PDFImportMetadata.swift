import Foundation
import PDFTextModel
#if canImport(PDFKit)
import PDFKit
#endif

enum PDFImportMetadata {
    static func inspect(_ file: URL) throws -> PDFImportStaging.Metadata {
        #if canImport(PDFKit)
        guard let document = PDFDocument(url: file) else { throw PDFImportError.damaged }
        if document.isLocked { return .init(pageCount: 0, locked: true) }
        let attributes = document.documentAttributes
        func string(_ key: PDFDocumentAttribute) -> String? {
            (attributes?[key] ?? attributes?[key.rawValue]) as? String
        }
        return .init(title: string(.titleAttribute), author: string(.authorAttribute),
                     pageCount: document.pageCount, locked: false)
        #else
        return try portableMetadata(file)
        #endif
    }

    #if !canImport(PDFKit)
    // Linux storage fixtures have uncompressed catalogs. Bound inspection independently of book size.
    private static func portableMetadata(_ file: URL) throws -> PDFImportStaging.Metadata {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let window = 256 * 1024
        let size = try handle.seekToEnd()
        try handle.seek(toOffset: 0)
        var data = try handle.read(upToCount: window) ?? Data()
        if size > window {
            try handle.seek(toOffset: max(size - UInt64(window), UInt64(window)))
            data.append(try handle.read(upToCount: window) ?? Data())
        }
        let text = String(decoding: data, as: UTF8.self)
        guard text.contains("%%EOF"), text.contains("startxref") else { throw PDFImportError.damaged }
        if text.contains("/Encrypt ") { return .init(pageCount: 0, locked: true) }
        func match(_ pattern: String) -> String? {
            guard let expression = try? NSRegularExpression(pattern: pattern),
                  let result = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(result.range(at: 1), in: text) else { return nil }
            return String(text[range])
        }
        guard text.contains("/Catalog"), text.contains("/Pages"),
              let count = match(#"/Count\s+(\d+)"#).flatMap(Int.init) else { throw PDFImportError.damaged }
        return .init(title: match(#"/Title\s*\(([^()]*)\)"#),
                     author: match(#"/Author\s*\(([^()]*)\)"#), pageCount: count, locked: false)
    }
    #endif
}
