import Foundation

enum LibraryStudyLayoutMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case book, integrated, page, parallel

    var id: String { rawValue }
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
    static let currentVersion = 2
    /// Commentary follows the size of the text until the reader sets its own.
    static let automaticFontSize: Double = 0
    var mode: LibraryStudyLayoutMode
    /// nil means the default selection; [] is an intentional empty selection.
    var selectedGroupIDs: [String]?
    var rightGroupID: String?
    var leftGroupID: String?
    /// Parallel shows one commentator; this shows every chosen one there.
    var showsAllInParallel = false
    var commentaryFontSize: Double
    /// nil follows the app's commentary face.
    var commentaryFontName: String?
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
        commentaryFontSize: Double = Self.automaticFontSize,
        commentaryFontName: String? = nil,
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
        self.commentaryFontName = commentaryFontName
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
        case showsAllInParallel, commentaryFontSize, commentaryFontName, columns, sideFraction, syncEnabled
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
        showsAllInParallel = try values.decodeIfPresent(Bool.self, forKey: .showsAllInParallel) ?? false
        let version = try values.decodeIfPresent(Int.self, forKey: .version) ?? 1
        let savedSize = try values.decodeIfPresent(Double.self, forKey: .commentaryFontSize)
        // Version 1 always stored its default (20), larger than the text itself.
        commentaryFontSize = version < 2 && savedSize == 20 ? Self.automaticFontSize
            : savedSize ?? Self.automaticFontSize
        commentaryFontName = try values.decodeIfPresent(String.self, forKey: .commentaryFontName)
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
        try values.encode(value.showsAllInParallel, forKey: .showsAllInParallel)
        try values.encode(value.commentaryFontSize, forKey: .commentaryFontSize)
        try values.encodeIfPresent(value.commentaryFontName, forKey: .commentaryFontName)
        try values.encode(value.columns, forKey: .columns)
        try values.encode(value.sideFraction, forKey: .sideFraction)
        try values.encode(value.syncEnabled, forKey: .syncEnabled)
        try values.encodeIfPresent(value.activeSourceLocator, forKey: .activeSourceLocator)
        try values.encode(value.collapsedSourceIDs.sorted(), forKey: .collapsedSourceIDs)
    }

    #if os(iOS)
    /// The size on the page: 82% of the text unless the reader chose one.
    @MainActor var commentarySize: Double {
        commentaryFontSize > 0 ? commentaryFontSize
            : max(13, (Double(TextViewState.shared.fontSize) * 0.82).rounded())
    }
    #endif

    func normalized(for work: TextLocator? = nil) -> Self {
        var value = self
        value.commentaryFontSize = commentaryFontSize.isFinite && commentaryFontSize > 0 ? min(48, max(12, commentaryFontSize)) : Self.automaticFontSize
        value.commentaryFontName = commentaryFontName.flatMap { $0.isEmpty ? nil : $0 }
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

/// A small bounded preference store, independent of the reader's session file.
/// Resolution order is explicit: tab > work > category > global > built-in.
@MainActor
final class LibraryStudyLayoutDefaults {
    static let shared = LibraryStudyLayoutDefaults()
    private let defaults: UserDefaults
    private let storageKey: String
    private var cachedSnapshot: Snapshot?

    private struct Record: Codable {
        var key: String
        var preferences: LibraryStudyLayoutPreferences
        var updatedAt: Date
    }
    private struct Snapshot: Codable {
        var version: Int = 1
        var global: LibraryStudyLayoutPreferences?
        var works: [Record] = []
        var categories: [Record] = []
    }

    private struct VersionEnvelope: Decodable {
        let version: Int
    }

    init(defaults: UserDefaults = .standard, storageKey: String = "libraryStudyLayout.defaults.v1") {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    func resolve(tab: LibraryStudyLayoutPreferences? = nil, work: TextLocator?, categoryID: Int?) -> LibraryStudyLayoutPreferences {
        if let tab { return tab.normalized(for: work) }
        let snapshot = read()
        if let work, let saved = snapshot.works.first(where: { $0.key == Self.workKey(work) }) {
            return saved.preferences.normalized(for: work)
        }
        if let work, let categoryID,
           let saved = snapshot.categories.first(where: { $0.key == Self.categoryKey(work.backend, categoryID) }) {
            return saved.preferences.normalized(for: work)
        }
        return (snapshot.global ?? .init()).normalized(for: work)
    }

    @discardableResult
    func saveGlobal(_ preferences: LibraryStudyLayoutPreferences) -> Bool {
        var snapshot = read()
        snapshot.global = preferences.preset(includingGroups: false)
        return write(snapshot)
    }

    @discardableResult
    func saveWork(_ preferences: LibraryStudyLayoutPreferences, work: TextLocator) -> Bool {
        var snapshot = read()
        snapshot.works.removeAll { $0.key == Self.workKey(work) }
        snapshot.works.append(.init(key: Self.workKey(work),
            preferences: preferences.preset(includingGroups: true), updatedAt: Date()))
        snapshot.works = Array(snapshot.works.sorted { $0.updatedAt > $1.updatedAt }.prefix(128))
        return write(snapshot)
    }

    @discardableResult
    func saveCategory(_ preferences: LibraryStudyLayoutPreferences, backend: BackendID, categoryID: Int) -> Bool {
        var snapshot = read()
        let key = Self.categoryKey(backend, categoryID)
        snapshot.categories.removeAll { $0.key == key }
        snapshot.categories.append(.init(key: key,
            preferences: preferences.preset(includingGroups: false), updatedAt: Date()))
        snapshot.categories = Array(snapshot.categories.sorted { $0.updatedAt > $1.updatedAt }.prefix(64))
        return write(snapshot)
    }

    @discardableResult
    func removeWork(_ work: TextLocator) -> Bool {
        var snapshot = read()
        snapshot.works.removeAll { $0.key == Self.workKey(work) }
        return write(snapshot)
    }

    private static func workKey(_ work: TextLocator) -> String { "\(work.backend.rawValue)|\(work.workKey)" }
    private static func categoryKey(_ backend: BackendID, _ categoryID: Int) -> String { "\(backend.rawValue)|category:\(categoryID)" }
    private func read() -> Snapshot {
        if let cachedSnapshot { return cachedSnapshot }
        guard let data = defaults.data(forKey: storageKey),
              let value = try? JSONDecoder().decode(Snapshot.self, from: data), value.version == 1 else {
            let value = Snapshot()
            cachedSnapshot = value
            return value
        }
        cachedSnapshot = value
        return value
    }
    private func write(_ value: Snapshot) -> Bool {
        // Recheck durable data even when read() returned a cached snapshot.
        // A future payload may not decode as Snapshot and must survive intact.
        if let stored = defaults.data(forKey: storageKey),
           let envelope = try? JSONDecoder().decode(VersionEnvelope.self, from: stored),
           envelope.version != 1 {
            return false
        }
        guard let data = try? JSONEncoder().encode(value) else { return false }
        defaults.set(data, forKey: storageKey)
        cachedSnapshot = value
        return true
    }
}
