import Foundation

enum LibraryStudyLayoutMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case book, integrated, page, parallel

    var id: String { rawValue }
    var title: String { title(locale: .current) }
    func title(locale: Locale) -> String {
        let hebrew = locale.language.languageCode?.identifier == "he"
        switch self {
        case .book: return hebrew ? "ספר" : "Book"
        case .integrated: return hebrew ? "מקראות גדולות" : "Text and Commentaries"
        case .page: return hebrew ? "צורת הדף" : "Page Layout"
        case .parallel: return hebrew ? "מקביל" : "Parallel"
        }
    }
    var symbol: String {
        switch self {
        case .book: return "book"
        case .integrated: return "text.alignright"
        case .page: return "rectangle.split.3x1"
        case .parallel: return "rectangle.split.2x1"
        }
    }
}

/// Optional additive state in the original reader/tab snapshots. Canonical
/// identities include the backend; display titles never become storage keys.
struct LibraryStudyLayoutPreferences: Codable, Equatable, Sendable {
    static let currentVersion = 1
    var mode: LibraryStudyLayoutMode
    /// nil means the default selection; [] is an intentional empty selection.
    var selectedGroupIDs: [String]?
    var rightGroupID: String?
    var leftGroupID: String?
    var commentaryFontSize: Double
    /// Zero means automatic; otherwise a requested count in 1...3.
    var columns: Int
    var sideFraction: Double
    var syncEnabled: Bool
    var activeSourceLocator: TextLocator?
    var collapsedSourceIDs: Set<String>
    /// Captured only when switching from the original TextKit surface. It is
    /// transient because raw character indices cannot outlive a text revision.
    var entrySourceCharacterIndex: Int?

    init(
        mode: LibraryStudyLayoutMode = .book,
        selectedGroupIDs: [String]? = nil,
        rightGroupID: String? = nil,
        leftGroupID: String? = nil,
        commentaryFontSize: Double = 20,
        columns: Int = 0,
        sideFraction: Double = 0.23,
        syncEnabled: Bool = true,
        activeSourceLocator: TextLocator? = nil,
        collapsedSourceIDs: Set<String> = [],
        entrySourceCharacterIndex: Int? = nil
    ) {
        self.mode = mode
        self.selectedGroupIDs = selectedGroupIDs
        self.rightGroupID = rightGroupID
        self.leftGroupID = leftGroupID
        self.commentaryFontSize = commentaryFontSize
        self.columns = columns
        self.sideFraction = sideFraction
        self.syncEnabled = syncEnabled
        self.activeSourceLocator = activeSourceLocator
        self.collapsedSourceIDs = collapsedSourceIDs
        self.entrySourceCharacterIndex = entrySourceCharacterIndex
        self = normalized()
    }

    private enum CodingKeys: String, CodingKey {
        case version, mode, selectedGroupIDs, rightGroupID, leftGroupID
        case commentaryFontSize, columns, sideFraction, syncEnabled
        case activeSourceLocator, collapsedSourceIDs
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // A missing field is a v1/default value, not a reason to discard the
        // entire original reader session. Unknown mode names return to Book.
        mode = (try values.decodeIfPresent(String.self, forKey: .mode))
            .flatMap(LibraryStudyLayoutMode.init(rawValue:)) ?? .book
        selectedGroupIDs = try values.decodeIfPresent([String].self, forKey: .selectedGroupIDs)
        rightGroupID = try values.decodeIfPresent(String.self, forKey: .rightGroupID)
        leftGroupID = try values.decodeIfPresent(String.self, forKey: .leftGroupID)
        commentaryFontSize = try values.decodeIfPresent(Double.self, forKey: .commentaryFontSize) ?? 20
        columns = try values.decodeIfPresent(Int.self, forKey: .columns) ?? 0
        sideFraction = try values.decodeIfPresent(Double.self, forKey: .sideFraction) ?? 0.23
        syncEnabled = try values.decodeIfPresent(Bool.self, forKey: .syncEnabled) ?? true
        activeSourceLocator = try values.decodeIfPresent(TextLocator.self, forKey: .activeSourceLocator)
        collapsedSourceIDs = Set(try values.decodeIfPresent([String].self, forKey: .collapsedSourceIDs) ?? [])
        entrySourceCharacterIndex = nil
        self = normalized()
    }

    func encode(to encoder: Encoder) throws {
        let value = normalized()
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(Self.currentVersion, forKey: .version)
        try values.encode(value.mode.rawValue, forKey: .mode)
        try values.encodeIfPresent(value.selectedGroupIDs, forKey: .selectedGroupIDs)
        try values.encodeIfPresent(value.rightGroupID, forKey: .rightGroupID)
        try values.encodeIfPresent(value.leftGroupID, forKey: .leftGroupID)
        try values.encode(value.commentaryFontSize, forKey: .commentaryFontSize)
        try values.encode(value.columns, forKey: .columns)
        try values.encode(value.sideFraction, forKey: .sideFraction)
        try values.encode(value.syncEnabled, forKey: .syncEnabled)
        try values.encodeIfPresent(value.activeSourceLocator, forKey: .activeSourceLocator)
        try values.encode(value.collapsedSourceIDs.sorted(), forKey: .collapsedSourceIDs)
    }

    func normalized(for work: TextLocator? = nil) -> Self {
        var value = self
        value.commentaryFontSize = commentaryFontSize.isFinite ? min(48, max(12, commentaryFontSize)) : 20
        value.columns = min(3, max(0, columns))
        value.sideFraction = sideFraction.isFinite ? min(0.34, max(0.16, sideFraction)) : 0.23
        value.entrySourceCharacterIndex = entrySourceCharacterIndex.flatMap { $0 >= 0 ? $0 : nil }
        if let ids = selectedGroupIDs {
            var seen = Set<String>()
            value.selectedGroupIDs = Array(ids.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(128))
        }
        value.rightGroupID = rightGroupID.flatMap { $0.isEmpty ? nil : $0 }
        value.leftGroupID = leftGroupID.flatMap { $0.isEmpty ? nil : $0 }
        value.collapsedSourceIDs = Set(collapsedSourceIDs.filter { !$0.isEmpty }.sorted().prefix(2048))
        if let work, let active = value.activeSourceLocator,
           active.backend != work.backend || active.workKey != work.workKey {
            value.activeSourceLocator = nil
            value.entrySourceCharacterIndex = nil
        }
        return value
    }

    /// Reusable presets never carry a position or collapsed source paragraphs.
    /// Category/global presets contain visual choices; work presets may also
    /// retain this work's exact commentary identities.
    func preset(includingGroups: Bool) -> Self {
        var value = normalized()
        value.activeSourceLocator = nil
        value.entrySourceCharacterIndex = nil
        value.collapsedSourceIDs = []
        if !includingGroups {
            value.selectedGroupIDs = nil
            value.rightGroupID = nil
            value.leftGroupID = nil
        }
        return value
    }
}

