//
//  SavedResultsItem.swift
//  Maktabah
//

import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct SavedResultsItem {
    let archive: String
    let tableName: String
    let query: String
    let bookId: Int
    let bookTitle: String
    var searchMode: Int = 0
    var nearDistance: Int = 10
    /// Set for results of the locator-based libraries; nil for numeric archives.
    var passage: SavedSearchPassage? = nil
}

/// One saved result of Otzaria or Sefaria. It is kept as a token inside the
/// existing comma-separated `contentId` column: no schema change in SQLite or
/// CloudKit, and older versions skip tokens that are not numbers. Numeric
/// surrogate ids are not stored, because they differ between devices.
struct SavedSearchPassage: Codable, Sendable {
    /// Position in the saved list; rows are stored per book.
    let order: Int
    let locator: TextLocator
    let title: String
    let reference: String?
    let snippet: String
    /// UTF-16 location and length of every highlighted range of the snippet.
    let marks: [[Int]]
    let terms: [String]?
    let version: String?
    let language: String?
    /// nil in results saved before it was kept.
    let isTranslation: Bool?

    private static let tokenPrefix = "loc1:"

    /// Base64 has no commas, so the column's existing splitting and merging hold.
    var token: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)).map { Self.tokenPrefix + $0.base64EncodedString() }
    }

    init?(token: String) {
        guard token.hasPrefix(Self.tokenPrefix),
              let data = Data(base64Encoded: String(token.dropFirst(Self.tokenPrefix.count))),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return nil }
        self = value
    }

    init?(_ item: SearchResultItem, order: Int) {
        guard let locator = item.backendLocator else { return nil }
        let text = item.attributedText
        var marks: [[Int]] = []
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, range, _ in
            // The card's own rule: on iOS found words have a background, not a text colour, and looking only
            // for a text colour lost them in saved results.
            #if canImport(UIKit)
            let isFound = SearchMatchStyle.isMark(attributes)
            #else
            let isFound = attributes[.foregroundColor] != nil
            #endif
            if isFound { marks.append([range.location, range.length]) }
        }
        self.order = order
        self.locator = locator
        title = item.bookTitle
        reference = item.locationDisplayText
        snippet = text.string
        self.marks = marks
        terms = item.highlightTerms
        version = item.versionTitle
        language = item.resultLanguage
        isTranslation = item.isTranslation
    }

    /// A stable row key per work. Always negative and far from the registry's
    /// small surrogates, so it never meets a real book id.
    func rowKey(part: Int) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(locator.backend.rawValue)|\(locator.workKey)|\(part)".utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3
        }
        return Int(truncatingIfNeeded: hash | (1 << 63))
    }

    @MainActor
    func searchResult() -> SearchResultItem? {
        let text = NSMutableAttributedString(string: snippet)
        let highlight = MaktabahSearchSnippetFormatter.attributes(isBold: true, isItalic: false)
        for mark in marks where mark.count == 2 && mark[0] >= 0 && mark[1] > 0 && mark[1] <= text.length - mark[0] {
            text.addAttributes(highlight, range: NSRange(location: mark[0], length: mark[1]))
        }
        let archive: String, table: String, bookId: Int, page: Int
        if locator.backend == .otzaria {
            guard locator.workKey.hasPrefix("book:"), let id = Int(locator.workKey.dropFirst("book:".count)) else { return nil }
            archive = "Otzaria"
            table = "otzaria:\(id)"
            bookId = id
            if case .legacyLine(let line) = locator.position { page = line } else { page = 0 }
        } else {
            let work = TextLocator(backend: locator.backend, workKey: locator.workKey,
                                   position: .canonicalRef(locator.workKey))
            guard let workID = CrossBackendBookIdentityIndex.shared.canonicalID(for: work)
                    ?? (try? LegacyIdentityRegistry.shared.id(for: work)),
                  let id = try? LegacyIdentityRegistry.shared.id(for: locator) else { return nil }
            archive = locator.backend.displayName
            table = "qualified:\(workID)"
            bookId = id
            page = 0
        }
        return SearchResultItem(
            archive: archive, tableName: table, bookId: bookId, bookTitle: title, page: page, part: 0,
            attributedText: text, backendLocator: locator, locationDisplayText: reference,
            highlightTerms: terms, versionTitle: version, resultLanguage: language,
            isTranslation: isTranslation
        )
    }
}
