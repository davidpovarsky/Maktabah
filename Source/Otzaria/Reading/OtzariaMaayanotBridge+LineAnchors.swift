import Foundation

final class OtzariaReadingUnitSideCache: @unchecked Sendable {
    static let shared = OtzariaReadingUnitSideCache()

    private let lock = NSLock()
    private var units: [String: OtzariaReadingUnit] = [:]
    private var costs: [String: Int] = [:]
    private var lruKeys: [String] = []
    private var currentCost: Int = 0
    private var generation: Int = 0
    private let capacity = 50
    private let maxCost = 20 * 1024 * 1024 // Estimated retained payload bytes, not process RSS.

    static func retainedCost(of unit: OtzariaReadingUnit) -> Int {
        // Strings can retain UTF16 storage; account for anchor text/metadata too.
        2 * (unit.plainText.utf16.count + unit.html.utf16.count
            + unit.id.utf16.count + (unit.title?.utf16.count ?? 0) + (unit.heRef?.utf16.count ?? 0)
            + unit.lineAnchors.reduce(0) { $0 + $1.text.utf16.count + ($1.heRef?.utf16.count ?? 0) })
            + MemoryLayout<OtzariaReadingUnit>.stride
            + unit.sourceLineIndices.count * MemoryLayout<Int>.stride
            + unit.lineAnchors.count * MemoryLayout<OtzariaLineAnchor>.stride
    }

    func set(_ unit: OtzariaReadingUnit, mode: OtzariaUnitMode, cost suppliedCost: Int? = nil) {
        guard unit.mode == mode else { return }
        let cost = suppliedCost ?? Self.retainedCost(of: unit)
        // Oversized units still reach the reader; simply do not retain them here.
        guard cost <= maxCost else { return }
        lock.lock()
        defer { lock.unlock() }

        let primaryKey = key(generation: generation, bookId: unit.bookId, contentId: unit.startLineIndex, mode: mode)
        currentCost -= costs[primaryKey] ?? 0
        units[primaryKey] = unit
        costs[primaryKey] = cost
        currentCost += cost
        touch(primaryKey)

        while lruKeys.count > capacity || currentCost > maxCost {
            guard !lruKeys.isEmpty else { break }
            let oldest = lruKeys.removeFirst()
            units.removeValue(forKey: oldest)
            currentCost -= costs.removeValue(forKey: oldest) ?? 0
        }
    }

    func unit(bookId: Int, contentId: Int, mode: OtzariaUnitMode) -> OtzariaReadingUnit? {
        lock.lock()
        defer { lock.unlock() }

        let directKey = key(generation: generation, bookId: bookId, contentId: contentId, mode: mode)
        if let direct = units[directKey], direct.mode == mode {
            touch(directKey)
            return direct
        }

        // Semantic units can have holes or overlapping min/max spans.
        for (k, cached) in units {
            guard cached.bookId == bookId, cached.mode == mode else { continue }
            if cached.sourceLineIndices.contains(contentId) {
                touch(k)
                return cached
            }
        }
        return nil
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        units.removeAll()
        costs.removeAll()
        lruKeys.removeAll()
        currentCost = 0
        generation &+= 1
    }

    private func touch(_ key: String) {
        lruKeys.removeAll { $0 == key }
        lruKeys.append(key)
    }

    private func key(generation: Int, bookId: Int, contentId: Int, mode: OtzariaUnitMode) -> String {
        "\(generation):\(bookId):\(contentId):\(mode.storageValue)"
    }
}

extension OtzariaMaayanotBridge {
    func cachedReadingUnit(bookId: Int, contentId: Int, mode: OtzariaUnitMode? = nil) -> OtzariaReadingUnit? {
        let requestedMode = mode ?? currentReadingUnitMode
        return OtzariaReadingUnitSideCache.shared.unit(bookId: bookId, contentId: contentId, mode: requestedMode)
    }

    func clearReadingUnitCache() {
        OtzariaReadingUnitSideCache.shared.clear()
    }

    private func resolvedLineIndex(from contentId: Int) -> Int {
        if let loc = LegacyIdentityRegistry.shared.locator(for: contentId),
           case .legacyLine(let line) = loc.position {
            return line
        }
        return contentId
    }

    func lineAnchor(bookId: Int, contentId: Int, characterIndex: Int) -> OtzariaLineAnchor? {
        guard !Task.isCancelled else { return nil }
        let generation = generationSnapshot()
        let lineIndex = resolvedLineIndex(from: contentId)
        let mode = currentReadingUnitMode
        let unit = cachedReadingUnit(bookId: bookId, contentId: lineIndex, mode: mode)
            ?? (Thread.isMainThread ? nil : getReadingUnit(bookId: bookId, containingLineIndex: lineIndex, mode: mode))

        guard let unit, !unit.lineAnchors.isEmpty else {
            OtzariaFileLogger.shared.log("[OtzariaMaayanotBridge] lineAnchor missing unit bookId=\(bookId) contentId=\(contentId) lineIndex=\(lineIndex) characterIndex=\(characterIndex)")
            return nil
        }

        guard generation == generationSnapshot(), mode == currentReadingUnitMode else { return nil }
        return lineAnchor(in: unit, characterIndex: characterIndex)
    }

    private func lineAnchor(in unit: OtzariaReadingUnit, characterIndex: Int) -> OtzariaLineAnchor? {
        if let anchor = unit.lineAnchors.first(where: { NSLocationInRange(characterIndex, $0.range) }) {
            return anchor
        }

        let closest = unit.lineAnchors.min { lhs, rhs in
            distance(from: characterIndex, to: lhs.range) < distance(from: characterIndex, to: rhs.range)
        }
        return closest ?? unit.lineAnchors.first
    }

    func lineAnchorAsync(bookId: Int, contentId: Int, characterIndex: Int) async -> OtzariaLineAnchor? {
        guard !Task.isCancelled else { return nil }
        let lineIndex = resolvedLineIndex(from: contentId)
        let mode = currentReadingUnitMode
        let generation = generationSnapshot()
        if let cached = cachedReadingUnit(bookId: bookId, contentId: lineIndex, mode: mode) {
            guard generation == generationSnapshot(), mode == currentReadingUnitMode else { return nil }
            return lineAnchor(in: cached, characterIndex: characterIndex)
        }
        let worker = Task.detached(priority: .userInitiated) { [weak self] () -> (OtzariaReadingUnit, UInt64)? in
            guard !Task.isCancelled, let self,
                  let generation = try? self.withDatabase({ _ in self.generationSnapshot() }),
                  let unit = self.getReadingUnit(bookId: bookId, containingLineIndex: lineIndex, mode: mode) else { return nil }
            return (unit, generation)
        }
        let result = await withTaskCancellationHandler(operation: {
            await worker.value
        }, onCancel: { worker.cancel() })
        guard !Task.isCancelled, currentReadingUnitMode == mode,
              let (unit, loadedGeneration) = result, loadedGeneration == generation,
              generation == generationSnapshot() else { return nil }
        return lineAnchor(in: unit, characterIndex: characterIndex)
    }

    private func distance(from index: Int, to range: NSRange) -> Int {
        if NSLocationInRange(index, range) { return 0 }
        if index < range.location { return range.location - index }
        return index - (range.location + range.length)
    }
}

// MARK: - A typed place ("בראשית ג ה", "ברכות ב א")

/// The normal form under which the library's `line_ref` table stores every
/// line's own reference. It repeats the builder's rules (SeforimLibrary,
/// `RefKey.kt`): any difference is a silent miss.
enum OtzariaRefKey {
    static let locatorWords: Set<String> = [
        "פרק", "פסוק", "פסקה", "סעיף", "סימן", "הלכה", "משנה", "מאמר", "דף", "עמוד", "אות",
    ]
    private static let number = #"(?:\d+|[א-ת]{1,3}(?:["'״׳][א-ת]{1,2})?)"#
    private static let trailingRange = try! NSRegularExpression(
        pattern: #"(?:^|[\s,.:])"# + number + #"[.:]?\s*([-–־])\s*"# + number + #"[.:]?\s*$"#)
    private static let replacements: [(NSRegularExpression, String)] = [
        (#"(?<![א-ת'"״׳])([א-ת]{1,3})\.(?=[,\s]|$)"#, "$1 א"),
        (#"(?<![א-ת'"״׳])([א-ת]{1,3}):(?=[,\s]|$)"#, "$1 ב"),
        (#"[\u05BE\u05C0|]"#, " "),
        (#"[\u0591-\u05C7]"#, ""),
        (#"(?<![א-ת])ע["'״׳]א(?![א-ת])"#, "א"),
        (#"(?<![א-ת])ע["'״׳]ב(?![א-ת])"#, "ב"),
        (#"["'״׳]"#, ""),
        (#"[^a-zA-Z0-9\u0590-\u05FF\s]"#, " "),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    static func tokens(_ reference: String, keepingLocatorWords: Bool = false) -> [String] {
        var text = reference
        let whole = NSRange(text.startIndex..., in: text)
        if let dash = trailingRange.firstMatch(in: text, range: whole).flatMap({ Range($0.range(at: 1), in: text) }),
           dash.lowerBound > text.startIndex {
            text = String(text[..<dash.lowerBound])
        }
        for (pattern, template) in replacements {
            text = pattern.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
        }
        return text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
            .filter { keepingLocatorWords || !locatorWords.contains($0) }
    }

    /// FNV-1a over UTF-8, as stored.
    static func hash(_ key: String) -> Int64 {
        Int64(bitPattern: key.utf8.reduce(14_695_981_039_346_656_037 as UInt64) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 })
    }
}

/// Book titles in normal form, read once for each opened database.
private final class OtzariaBookTitleIndex: @unchecked Sendable {
    static let shared = OtzariaBookTitleIndex()
    private let lock = NSLock()
    private var generation: UInt64?
    private var titles: [String: [Int]] = [:]

    static func key(_ title: String) -> String {
        OtzariaRefKey.tokens(title, keepingLocatorWords: true).joined(separator: " ")
    }

    /// "תהלים" and "תהילים" are one name.
    static func spelling(_ key: String) -> String { "~" + key.filter { $0 != "י" && $0 != "ו" } }

    func titles(in db: SQLiteDatabase, generation: UInt64) throws -> [String: [Int]] {
        if let known = lock.withLock({ self.generation == generation ? titles : nil }) { return known }
        let schema = try OtzariaBookSchemaCompatibility.projection(in: db)
        var result: [String: [Int]] = [:]
        // A base text before a commentary of the same name.
        for (id, title) in try db.fetch(query: """
            SELECT b.id, b.title FROM book b ORDER BY \(schema.isBaseBook) DESC, b.orderIndex, b.id
            """, mapping: { ($0.int(at: 0), $0.string(at: 1) ?? "") }) {
            let key = Self.key(title)
            guard !key.isEmpty else { continue }
            result[key, default: []].append(id)
            result[Self.spelling(key), default: []].append(id)
        }
        lock.withLock { self.generation = generation; titles = result }
        return result
    }
}

struct OtzariaPassage: Sendable {
    let bookID: Int
    let lineIndex: Int
    let heRef: String
    var opening = ""
}

extension OtzariaMaayanotBridge {
    /// Exact places named by a typed text. It runs while the reader types: the
    /// title comes from memory and the line from the reference index, so no
    /// table is scanned. Without that index only the named book is read.
    func passages(named text: String, limit: Int = 8) throws -> [OtzariaPassage] {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count > 1 else { return [] }
        var found = try withDatabase { db -> [OtzariaPassage] in
            let titles = try OtzariaBookTitleIndex.shared.titles(in: db, generation: generationSnapshot())
            let capabilities = try OtzariaDatabaseCapabilities(database: db)
            // The longest name wins: "משנה תורה" is not "משנה".
            for count in stride(from: min(words.count - 1, 12), to: 0, by: -1) {
                try Task.checkCancellation()
                let name = words.prefix(count).joined(separator: " ")
                let address = Self.address(Array(words.dropFirst(count)))
                guard !address.isEmpty else { continue }
                for books in try Self.books(named: name, titles: titles, capabilities: capabilities, in: db) {
                    let places = try Self.lines(at: address, in: Array(books.prefix(limit)), capabilities: capabilities, db: db)
                    // "בראשית ג:" is a verse still being typed; the mark means page two only in a tractate.
                    let accepted = text.hasSuffix(":") ? places.filter { $0.heRef.contains(where: { $0 == "." || $0 == ":" }) } : places
                    if !accepted.isEmpty { return Array(accepted.prefix(limit)) }
                }
            }
            return []
        }
        for index in found.indices.prefix(3) {
            // The place itself is already known; its first words are a courtesy.
            let row = try? fetchStudyText(bookID: found[index].bookID, lineIndices: [found[index].lineIndex]).first
            found[index].opening = (row?.content.otsariaPlainText ?? "").split(whereSeparator: \.isWhitespace).prefix(10).joined(separator: " ")
        }
        return found
    }

    static func address(_ words: [String]) -> [String] {
        // A trailing dot or colon names the amud. The stored-key tokenizer recognizes
        // it only after unquoted numerals, so fold quotes on the input side first.
        let parts = words.map { word -> String in
            let normalized = String(word.map { "“”„‘’".contains($0) ? Character("״") : $0 })
            guard let side = normalized.last, side == "." || side == ":" else { return normalized }
            let numeral = normalized.dropLast().filter { !"\"'״׳".contains($0) }
            guard (1...3).contains(numeral.count), numeral.allSatisfy({ ("א"..."ת").contains($0) }) else {
                return normalized
            }
            return String(numeral) + String(side)
        }
        return OtzariaRefKey.tokens(parts.joined(separator: " ")).map { token in
            guard let number = Int(token), (1...999).contains(number) else { return token }
            return TalmudHebrewAddressFormatter.hebrewDafNumeral(from: number).filter { !"\"'״׳".contains($0) }
        }
    }

    /// Groups of books that answer to a name, the most literal reading first.
    private static func books(named name: String, titles: [String: [Int]], capabilities: OtzariaDatabaseCapabilities,
                              in db: SQLiteDatabase) throws -> [[Int]] {
        let key = OtzariaBookTitleIndex.key(name)
        guard !key.isEmpty else { return [] }
        var groups: [[Int]] = [titles[key] ?? []]
        for (typed, full) in [("מסכת ", ""), ("ירושלמי ", "תלמוד ירושלמי ")] where key.hasPrefix(typed) {
            groups.append(titles[full + key.dropFirst(typed.count)] ?? [])
        }
        if capabilities.hasTable(OtzariaSchema.Table.bookAcronym) {
            groups.append(try db.fetch(query: """
                SELECT DISTINCT a.bookId FROM book_acronym a CROSS JOIN book b ON b.id = a.bookId
                WHERE a.term IN (?, ?) ORDER BY b.orderIndex, b.id LIMIT 8
                """, parameters: [name, key]) { $0.int(at: 0) })
        }
        if key.count > 3 { groups.append(titles[OtzariaBookTitleIndex.spelling(key)] ?? []) }
        return groups.filter { !$0.isEmpty }
    }

    private static func lines(at address: [String], in books: [Int], capabilities: OtzariaDatabaseCapabilities,
                              db: SQLiteDatabase) throws -> [OtzariaPassage] {
        let key = address.joined(separator: " ")
        guard capabilities.hasTable(OtzariaSchema.Table.lineReference) else {
            return try books.prefix(2).compactMap { try firstLine(at: address, in: $0, db: db) }
        }
        // A chapter or a page opens at its first verse or segment. "~" is the
        // index's own key for a place typed without the names of its parts.
        for candidate in [key, key + " א", key + " א א", "~ " + key] {
            try Task.checkCancellation()
            // CROSS JOIN keeps the index first; the file carries no statistics.
            let rows = try db.fetch(query: """
                SELECT r.bookId, r.lineIndex, l.heRef
                FROM line_ref r CROSS JOIN line l ON l.bookId = r.bookId AND l.lineIndex = r.lineIndex
                WHERE r.bookId IN (\(books.map(String.init).joined(separator: ","))) AND r.refKeyHash = ?
                ORDER BY r.lineIndex LIMIT 40
                """, parameters: [OtzariaRefKey.hash(candidate)]) {
                    OtzariaPassage(bookID: $0.int(at: 0), lineIndex: $0.int(at: 1), heRef: $0.string(at: 2) ?? "")
                }
            let first = Dictionary(rows.map { ($0.bookID, $0) }, uniquingKeysWith: { first, _ in first })
            let ordered = books.compactMap { first[$0] }
            if !ordered.isEmpty { return ordered }
        }
        return []
    }

    /// For a database without the reference index: the references of one book.
    private static func firstLine(at address: [String], in bookID: Int, db: SQLiteDatabase) throws -> OtzariaPassage? {
        let title = try db.fetch(query: "SELECT title FROM book WHERE id = ?", parameters: [bookID]) { $0.string(at: 0) ?? "" }.first ?? ""
        let prefix = OtzariaRefKey.tokens(title) + address
        return try db.fetch(query: """
            SELECT lineIndex, heRef FROM line WHERE bookId = ? AND heRef IS NOT NULL ORDER BY lineIndex
            """, parameters: [bookID]) { row in
                try Task.checkCancellation()
                return OtzariaPassage(bookID: bookID, lineIndex: row.int(at: 0), heRef: row.string(at: 1) ?? "")
            }.first { OtzariaRefKey.tokens($0.heRef).starts(with: prefix) }
    }
}

// MARK: - Search inside one book

extension OtzariaMaayanotBridge {
    /// The printed reference of a line; a heading takes that of its first verse.
    func reference(bookID: Int, atOrAfterLine line: Int) -> String? {
        try? withDatabase { db in
            try db.fetch(query: """
                SELECT heRef FROM line WHERE bookId = ? AND lineIndex BETWEEN ? AND ? AND heRef <> ''
                ORDER BY lineIndex LIMIT 1
                """, parameters: [bookID, line, line + 5]) { $0.string(at: 0) }.first ?? nil
        }
    }

    /// Reads the lines of one book. The large search index is an optional
    /// download, while a single book is small enough to read directly.
    func searchLines(ofBook bookID: Int, query: String, mode: SearchMode, nearDistance: Int) throws -> [SearchResultItem] {
        let terms = Self.searchWords(query)
        guard !terms.isEmpty else { return [] }
        return try withDatabase { db in
            let capabilities = try OtzariaDatabaseCapabilities(database: db)
            let decoder = try OtzariaLineContentDecoder(database: db, capabilities: capabilities)
            let content = OtzariaLineContentCompatibility.projection(capabilities: capabilities)
            let title = try db.fetch(query: "SELECT title FROM book WHERE id = ?", parameters: [bookID]) { $0.string(at: 0) ?? "" }.first ?? ""
            let typed = query.removingHebrewNikudAndTaamim()
            var items: [SearchResultItem] = [], next = 0
            // In parts, so that the page being read is not kept waiting for the database.
            while true {
                try Task.checkCancellation()
                let rows = try db.fetch(query: """
                    SELECT l.lineIndex, COALESCE(l.heRef, ''), \(content.expression)
                    FROM line l \(content.join)
                    WHERE l.bookId = ? AND l.lineIndex >= ? ORDER BY l.lineIndex LIMIT 500
                    """, parameters: [bookID, next]) { row in
                        (index: row.int(at: 0), heRef: row.string(at: 1) ?? "", html: try decoder.decode(row: row, at: 2))
                    }
                guard let last = rows.last else { return items }
                next = last.index + 1
                for row in rows {
                    let text = row.html.otsariaPlainText.removingHebrewNikudAndTaamim().replacingOccurrences(of: "\u{05BE}", with: " ")
                    let words = Self.searchWords(text)
                    guard Self.matches(words, terms: terms, mode: mode, distance: nearDistance) else { continue }
                    // Mark the words as they stand in this line, with their prefixes.
                    let keywords = mode == .phrase ? [typed] : typed.split(whereSeparator: \.isWhitespace).map(String.init)
                        + Set(words.filter { word in terms.contains { word != $0 && Self.isWord(word, $0) } }).sorted()
                    let snippet = text.snippetAround(keywords: keywords, contextLength: 60).text
                    items.append(SearchResultItem(
                        archive: "Otzaria", tableName: "otzaria:\(bookID)", bookId: bookID, bookTitle: title,
                        page: row.index, part: 1,
                        attributedText: snippet.highlightedAttributedText(keywords: keywords),
                        backendLocator: TextLocator(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(row.index)),
                        locationDisplayText: row.heRef.isEmpty ? nil : row.heRef,
                        highlightTerms: keywords))
                }
            }
        }
    }

    /// Words without points, accents and the marks inside an abbreviation.
    static func searchWords(_ text: String) -> [String] {
        let plain = text.unicodeScalars.filter { scalar in
            switch scalar {
            case "\"", "'", "״", "׳", "“", "”", "„", "‘", "’": false
            default: !scalar.isHebrewNikudOrTaamim
            }
        }
        return String(String.UnicodeScalarView(plain)).lowercased()
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// The word itself, or with the letters Hebrew writes before it ("ובבית" for "בית").
    private static func isWord(_ word: String, _ term: String) -> Bool {
        word == term || (word.hasSuffix(term) && term.count > 1 && word.count - term.count <= 3
            && word.dropLast(term.count).allSatisfy { "משהוכלב".contains($0) })
    }

    /// A phrase is literal; the other modes accept a word with its prefixes.
    static func matches(_ words: [String], terms: [String], mode: SearchMode, distance: Int) -> Bool {
        switch mode {
        case .phrase:
            guard words.count >= terms.count else { return false }
            return (0...(words.count - terms.count)).contains { start in
                words[start] == terms[0] && words[start..<(start + terms.count)].elementsEqual(terms)
            }
        case .contains:
            return terms.allSatisfy { term in words.contains { isWord($0, term) } }
        case .or:
            return terms.contains { term in words.contains { isWord($0, term) } }
        case .near:
            return nearMatch(words, terms: terms, gap: max(1, distance))
        }
    }

    private static func nearMatch(_ words: [String], terms: [String], gap: Int) -> Bool {
        guard !terms.isEmpty, words.count >= terms.count else { return false }
        // Identical terms need only the last N hits. Avoid searching all permutations
        // of interchangeable slots on a long repeated query.
        if terms.dropFirst().allSatisfy({ $0 == terms[0] }) {
            var hits = Array(repeating: 0, count: terms.count)
            var count = 0
            for index in words.indices where isWord(words[index], terms[0]) {
                hits[count % terms.count] = index
                count += 1
                if count >= terms.count, index - hits[count % terms.count] + 1 - terms.count <= gap { return true }
            }
            return false
        }
        // One slot per query occurrence. A prefixed word can fit several slots, but can fill only one.
        var positions = Array(repeating: -1, count: terms.count)
        for index in words.indices {
            guard let first = terms.indices.first(where: { isWord(words[index], terms[$0]) }) else { continue }
            var target = first
            if positions[first] >= 0 {
                // Follow reassignments to a free slot, or evict the oldest reachable position.
                // A newer position fits every future window that would have kept the older one.
                let incoming = terms.count
                var parent = Array(repeating: -1, count: terms.count)
                var queue = [incoming]
                var cursor = 0
                search: while cursor < queue.count {
                    let source = queue[cursor]
                    cursor += 1
                    let word = words[source == incoming ? index : positions[source]]
                    for slot in terms.indices where parent[slot] == -1 && isWord(word, terms[slot]) {
                        parent[slot] = source
                        if positions[slot] < positions[target] { target = slot }
                        if positions[target] == -1 { break search }
                        queue.append(slot)
                    }
                }
                while parent[target] != incoming {
                    positions[target] = positions[parent[target]]
                    target = parent[target]
                }
            }
            positions[target] = index
            if let start = positions.min(), start >= 0, index - start + 1 - terms.count <= gap { return true }
        }
        return false
    }
}

extension OtzariaMaayanotBridge {
    /// The library itself writes "book 8625" for a line that has no reference of
    /// its own: a line number, which no reader can look up. Such a line is named by
    /// the headings it stands under.
    func readableReference(_ reference: String?, title: String, bookID: Int, lineIndex: Int) -> String? {
        let reference = reference ?? ""
        guard reference.isEmpty || reference == "\(title) \(lineIndex + 1)" else { return reference }
        let headings = (try? withDatabase { db -> [String] in
            guard try OtzariaDatabaseCapabilities(database: db).hasTable(OtzariaSchema.Table.lineTOC) else { return [] }
            return try db.fetch(query: """
                WITH RECURSIVE path(parentId, textId, level) AS (
                    SELECT te.parentId, te.textId, te.level FROM line ln
                    JOIN line_toc lt ON lt.lineId = ln.id JOIN tocEntry te ON te.id = lt.tocEntryId
                    WHERE ln.bookId = ? AND ln.lineIndex = ?
                    UNION ALL
                    SELECT te.parentId, te.textId, te.level FROM tocEntry te JOIN path ON te.id = path.parentId
                )
                SELECT tt.text FROM path JOIN tocText tt ON tt.id = path.textId ORDER BY path.level LIMIT 12
                """, parameters: [bookID, lineIndex]) { ($0.string(at: 0) ?? "").otsariaPlainText }
        }) ?? []
        let names = headings.filter { !$0.isEmpty && $0 != title }
        return names.isEmpty ? (reference.isEmpty ? nil : title) : ([title] + names).joined(separator: ", ")
    }
}
