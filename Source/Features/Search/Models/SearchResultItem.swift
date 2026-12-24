//
//  SearchResultItem.swift
//  Maktabah
//

import Foundation

struct SnippetResult: Sendable {
    let text: String
    let remainingCount: Int
}

/// Resolved snippet and chapter of one legacy hit. It lives beside the item so
/// extension targets that share the row view do not need the app's resolver.
final class CachedSearchHit: Sendable {
    nonisolated(unsafe) let snippet: NSAttributedString
    let chapterTitle: String
    let remainingCount: Int

    init(snippet: NSAttributedString, chapterTitle: String, remainingCount: Int = 0) {
        self.snippet = snippet
        self.chapterTitle = chapterTitle
        self.remainingCount = remainingCount
    }
}

struct SearchHit: Sendable, Identifiable, Hashable {
    let archive: String
    let tableName: String
    let rowId: Int
    let page: Int
    let part: Int

    var id: String { "\(archive)_\(tableName)_\(rowId)" }
}

struct SearchResultItem: Codable, CopyableResult, Hashable, Sendable, Identifiable {
    let archive: String
    let tableName: String
    let bookId: Int
    let bookTitle: String
    let page: Int
    let part: Int
    let backendLocator: TextLocator?
    let locationDisplayText: String?
    let highlightTerms: [String]?
    let versionTitle: String?
    let resultLanguage: String?
    /// Whether the text is a translation, as its source says; nil when it does not say.
    let isTranslation: Bool?
    let backendHitID: String?
    let chapterTitle: String?
    private nonisolated(unsafe) let rawAttributedText: NSAttributedString?

    var attributedText: NSAttributedString {
        rawAttributedText ?? NSAttributedString(string: "")
    }

    var hasResolvedSnippet: Bool {
        rawAttributedText != nil
    }

    /// Derived once at construction: list diffing and hashing read it constantly.
    let id: String
    var stableID: String { id }
    var uniqueId: String { id }

    private static func makeID(
        archive: String, tableName: String, bookId: Int, page: Int, part: Int,
        backendLocator: TextLocator?, versionTitle: String?, resultLanguage: String?, backendHitID: String?
    ) -> String {
        if let backendHitID { return backendHitID }
        let locator = backendLocator?.persistenceKey
            ?? "legacy:\(archive):\(tableName):\(bookId):\(part):\(page)"
        return "\(locator)|\(versionTitle ?? "")|\(resultLanguage ?? "")"
    }

    /// Only rows of the original numeric archives have content and chapters in
    /// the legacy SQLite store. Backend hits must never be looked up there.
    var usesLegacyStore: Bool {
        backendLocator == nil && Int(archive) != nil
    }

    /// Identity of the work this hit belongs to, used for per-book grouping.
    /// Never derived from the title alone: distinct works can share a title.
    var bookGroupKey: String {
        var fields = [archive]
        if let backendLocator {
            fields += [backendLocator.backend.rawValue, backendLocator.workKey]
            // Zayit carries a stronger book key than its numeric locator.
            if archive == "Zayit" { fields.append(tableName) }
            // Otzaria maps an unrecognized file path to book 0.
            if backendLocator.workKey == "book:0" { fields.append(bookTitle) }
        } else {
            fields.append(tableName)
        }
        return fields.map { "\($0.utf8.count):\($0)" }.joined(separator: "|")
    }

    /// Creates a migrated item pointing to `newTableName` while preserving lazy-resolution state
    /// (`nil` stays `nil` rather than turning into an empty attributed string).
    func migratingBook(toTable newTableName: String, bookTitle updatedTitle: String?) -> SearchResultItem {
        replacing(
            tableName: newTableName,
            bookTitle: updatedTitle ?? bookTitle,
            chapterTitle: chapterTitle,
            attributedText: rawAttributedText
        )
    }

    /// Fills in the lazily resolved snippet and chapter, keeping the item's identity.
    func resolved(with hit: CachedSearchHit) -> SearchResultItem {
        replacing(
            tableName: tableName,
            bookTitle: bookTitle,
            chapterTitle: chapterTitle ?? hit.chapterTitle,
            attributedText: rawAttributedText ?? hit.snippet
        )
    }

    private func replacing(
        tableName: String,
        bookTitle: String,
        chapterTitle: String?,
        attributedText: NSAttributedString?
    ) -> SearchResultItem {
        SearchResultItem(
            archive: archive,
            tableName: tableName,
            bookId: bookId,
            bookTitle: bookTitle,
            page: page,
            part: part,
            chapterTitle: chapterTitle,
            attributedText: attributedText,
            backendLocator: backendLocator,
            locationDisplayText: locationDisplayText,
            highlightTerms: highlightTerms,
            versionTitle: versionTitle,
            resultLanguage: resultLanguage,
            isTranslation: isTranslation,
            backendHitID: backendHitID
        )
    }

    enum CodingKeys: String, CodingKey {
        case archive
        case tableName
        case bookId
        case bookTitle
        case page
        case part
        case chapterTitle
        case attributedText
        case backendLocator
        case locationDisplayText
        case highlightTerms
        case versionTitle
        case resultLanguage
        case isTranslation
        case backendHitID
    }

    init(
        archive: String,
        tableName: String,
        bookId: Int,
        bookTitle: String,
        page: Int,
        part: Int,
        chapterTitle: String? = nil,
        attributedText: NSAttributedString? = nil,
        backendLocator: TextLocator? = nil,
        locationDisplayText: String? = nil,
        highlightTerms: [String]? = nil,
        versionTitle: String? = nil,
        resultLanguage: String? = nil,
        isTranslation: Bool? = nil,
        backendHitID: String? = nil
    ) {
        self.archive = archive
        self.tableName = tableName
        self.bookId = bookId
        self.bookTitle = bookTitle
        self.page = page
        self.part = part
        self.backendLocator = backendLocator
        self.locationDisplayText = locationDisplayText
        self.highlightTerms = highlightTerms
        self.versionTitle = versionTitle
        self.resultLanguage = resultLanguage
        self.isTranslation = isTranslation
        self.backendHitID = backendHitID
        self.chapterTitle = chapterTitle
        rawAttributedText = attributedText
        id = Self.makeID(
            archive: archive, tableName: tableName, bookId: bookId, page: page, part: part,
            backendLocator: backendLocator, versionTitle: versionTitle,
            resultLanguage: resultLanguage, backendHitID: backendHitID
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(archive, forKey: .archive)
        try container.encode(tableName, forKey: .tableName)
        try container.encode(bookId, forKey: .bookId)
        try container.encode(bookTitle, forKey: .bookTitle)
        try container.encode(page, forKey: .page)
        try container.encode(part, forKey: .part)
        try container.encodeIfPresent(backendLocator, forKey: .backendLocator)
        try container.encodeIfPresent(locationDisplayText, forKey: .locationDisplayText)
        try container.encodeIfPresent(highlightTerms, forKey: .highlightTerms)
        try container.encodeIfPresent(versionTitle, forKey: .versionTitle)
        try container.encodeIfPresent(resultLanguage, forKey: .resultLanguage)
        try container.encodeIfPresent(isTranslation, forKey: .isTranslation)
        try container.encodeIfPresent(backendHitID, forKey: .backendHitID)

        try container.encodeIfPresent(chapterTitle, forKey: .chapterTitle)
        if let rawAttributedText {
            try container.encode(rawAttributedText.archivedData(), forKey: .attributedText)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        archive = try container.decode(String.self, forKey: .archive)
        tableName = try container.decode(String.self, forKey: .tableName)
        bookId = try container.decode(Int.self, forKey: .bookId)
        bookTitle = try container.decode(String.self, forKey: .bookTitle)
        page = try container.decode(Int.self, forKey: .page)
        part = try container.decode(Int.self, forKey: .part)
        backendLocator = try container.decodeIfPresent(TextLocator.self, forKey: .backendLocator)
        locationDisplayText = try container.decodeIfPresent(String.self, forKey: .locationDisplayText)
        highlightTerms = try container.decodeIfPresent([String].self, forKey: .highlightTerms)
        versionTitle = try container.decodeIfPresent(String.self, forKey: .versionTitle)
        resultLanguage = try container.decodeIfPresent(String.self, forKey: .resultLanguage)
        isTranslation = try container.decodeIfPresent(Bool.self, forKey: .isTranslation)
        backendHitID = try container.decodeIfPresent(String.self, forKey: .backendHitID)
        chapterTitle = try container.decodeIfPresent(String.self, forKey: .chapterTitle)
        id = Self.makeID(
            archive: archive, tableName: tableName, bookId: bookId, page: page, part: part,
            backendLocator: backendLocator, versionTitle: versionTitle,
            resultLanguage: resultLanguage, backendHitID: backendHitID
        )

        if let data = try container.decodeIfPresent(Data.self, forKey: .attributedText) {
            rawAttributedText = NSAttributedString.unarchiveSecure(from: data)
        } else {
            rawAttributedText = nil
        }
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(stableID)
    }

    static func == (lhs: SearchResultItem, rhs: SearchResultItem) -> Bool {
        lhs.stableID == rhs.stableID
    }

    func formatForClipboard() -> String {
        let isHebrewBackend = backendLocator != nil || archive == "Otzaria" || archive == "Sefaria"
        if isHebrewBackend {
            if let locationDisplayText, !locationDisplayText.isEmpty {
                return "\(bookTitle) - \(locationDisplayText)\n\(attributedText.string)\n\n"
            }
            var locationParts: [String] = []
            if part > 0 { locationParts.append("כרך: \(part)") }
            if page > 0 { locationParts.append("עמ': \(page)") }
            let location = locationParts.joined(separator: " • ")
            if !location.isEmpty {
                return "\(bookTitle) - \(location)\n\(attributedText.string)\n\n"
            }
            return "\(bookTitle)\n\(attributedText.string)\n\n"
        }
        let pageArab = String(page).convertToArabicDigits()
        let partArab = String(part).convertToArabicDigits()
        let title = chapterTitle.map { "\(bookTitle) — \($0)" } ?? bookTitle
        if page != -1, part != -1 {
            return "\(title) — ج: \(partArab) • ص: \(pageArab)\n\(attributedText.string)\n\n"
        }
        return "\(title)\n\(attributedText.string)\n\n"
    }
}
