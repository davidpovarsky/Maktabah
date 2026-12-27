import Foundation

enum OtzariaInspectorDocumentMapper {
    static func studySegment(bookID: Int, lineIndex: Int, heRef: String?, content: String,
                             credit: LibraryTextCredit? = nil) -> LibraryTextSegment {
        LibraryTextSegment(locator: lineLocator(bookID: bookID, lineIndex: lineIndex), heRef: heRef,
                           primaryText: content.otsariaPlainText, translation: nil, sourceCredit: credit)
    }

    static func section(
        from unit: OtzariaReadingUnit,
        previousStartLineIndex: Int?,
        nextStartLineIndex: Int?,
        originalRows: Bool = false
    ) -> LibraryTextSection {
        let locator = lineLocator(bookID: unit.bookId, lineIndex: unit.startLineIndex)
        let allBundled = !originalRows && !unit.lineAnchors.isEmpty && unit.lineAnchors.allSatisfy { $0.originalText != nil }
        return LibraryTextSection(
            locator: locator,
            displayRef: unit.title ?? unit.heRef ?? locator.persistenceKey,
            heRef: unit.heRef,
            segments: unit.lineAnchors.map { anchor in
                LibraryTextSegment(
                    locator: lineLocator(bookID: unit.bookId, lineIndex: anchor.lineIndex),
                    heRef: anchor.heRef,
                    primaryText: originalRows ? (anchor.originalText ?? anchor.text) : anchor.text,
                    translation: nil,
                    sourceCredit: originalRows || anchor.originalText == nil ? nil : MishnahEditionPolicy.bundledCredit
                )
            },
            previous: previousStartLineIndex.map { lineLocator(bookID: unit.bookId, lineIndex: $0) },
            next: nextStartLineIndex.map { lineLocator(bookID: unit.bookId, lineIndex: $0) },
            versions: allBundled ? [MishnahEditionPolicy.bundledMetadata].compactMap { $0 } : [TextVersionMetadata(
                title: "Otzaria local library",
                language: "he",
                actualLanguage: "he",
                sourceURL: nil,
                license: nil,
                notes: nil,
                isPrimary: true
            )],
            links: [],
            origin: .offline
        )
    }

    static func section(
        from unit: OtzariaReadingUnit,
        previous: OtzariaReadingUnitDescriptor?,
        next: OtzariaReadingUnitDescriptor?
    ) -> LibraryTextSection {
        section(
            from: unit,
            previousStartLineIndex: previous?.startLineIndex,
            nextStartLineIndex: next?.startLineIndex
        )
    }

    static func section(
        from unit: OtzariaReadingUnit,
        previous: OtzariaReadingUnit?,
        next: OtzariaReadingUnit?
    ) -> LibraryTextSection {
        section(
            from: unit,
            previousStartLineIndex: previous?.startLineIndex,
            nextStartLineIndex: next?.startLineIndex
        )
    }

    private static func lineLocator(bookID: Int, lineIndex: Int) -> TextLocator {
        TextLocator(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(lineIndex))
    }
}

struct OtzariaInspectorRelationshipsProvider: LibraryStudyRelationshipsProviding, LibraryStudyTextProviding, @unchecked Sendable {
    func studyGraph(for section: LibraryTextSection) async throws -> LibraryStudyGraph {
        #if os(iOS)
        guard section.locator.backend == .otzaria,
              let bookID = Self.bookID(from: section.locator.workKey) else { throw LibraryBackendError.invalidLocator }
        let indexes = try section.segments.map { segment -> Int in
            guard segment.locator.backend == .otzaria, segment.locator.workKey == section.locator.workKey,
                  case .legacyLine(let index) = segment.locator.position else { throw LibraryBackendError.invalidLocator }
            return index
        }
        let task = Task.detached(priority: .userInitiated) {
            let bridge = OtzariaMaayanotBridge.shared
            let generation = bridge.generationSnapshot()
            let rows = try bridge.getAnchoredLinksMetadataForLineIndices(bookID: bookID, sourceLineIndices: indexes)
            try Task.checkCancellation()
            guard bridge.generationSnapshot() == generation else { throw LibraryBackendError.staleRequest }
            return Self.studyGraph(section: section, rows: rows)
        }
        return try await withTaskCancellationHandler {
            let value = try await task.value
            try Task.checkCancellation()
            return value
        } onCancel: { task.cancel() }
        #else
        throw LibraryBackendError.capabilityUnavailable
        #endif
    }

    func studyText(for link: LibraryStudyLink, version: LibraryTextVersionSelection?) async throws -> [LibraryTextSegment] {
        #if os(iOS)
        guard version == nil else { throw LibraryBackendError.capabilityUnavailable }
        guard link.source.locator.backend == .otzaria,
              let bookID = Self.bookID(from: link.source.locator.workKey) else { throw LibraryBackendError.invalidLocator }
        let indexes = try link.targetLocators.map { target -> Int in
            guard target.backend == .otzaria, target.workKey == link.source.locator.workKey,
                  case .legacyLine(let index) = target.position else { throw LibraryBackendError.invalidLocator }
            return index
        }
        let task = Task.detached(priority: .userInitiated) {
            let bridge = OtzariaMaayanotBridge.shared
            let generation = bridge.generationSnapshot()
            let result = try bridge.fetchStudyText(bookID: bookID, lineIndices: indexes).map { row in
                OtzariaInspectorDocumentMapper.studySegment(bookID: bookID, lineIndex: row.lineIndex,
                    heRef: row.heRef, content: row.content, credit: row.credit)
            }
            try Task.checkCancellation()
            guard bridge.generationSnapshot() == generation else { throw LibraryBackendError.staleRequest }
            return result
        }
        return try await withTaskCancellationHandler {
            let value = try await task.value
            try Task.checkCancellation()
            return value
        } onCancel: { task.cancel() }
        #else
        throw LibraryBackendError.capabilityUnavailable
        #endif
    }

    func studyTexts(for links: [LibraryStudyLink]) async throws -> [String: [LibraryTextSegment]] {
        #if os(iOS)
        var linesByBook: [Int: Set<Int>] = [:]
        for link in links {
            guard link.source.locator.backend == .otzaria,
                  let bookID = Self.bookID(from: link.source.locator.workKey) else { throw LibraryBackendError.invalidLocator }
            for target in link.targetLocators {
                guard target.backend == .otzaria, target.workKey == link.source.locator.workKey,
                      case .legacyLine(let index) = target.position else { throw LibraryBackendError.invalidLocator }
                linesByBook[bookID, default: []].insert(index)
            }
        }
        let task = Task.detached(priority: .userInitiated) { [linesByBook] in
            let bridge = OtzariaMaayanotBridge.shared
            let generation = bridge.generationSnapshot()
            var segments: [TextLocator: LibraryTextSegment] = [:]
            for (bookID, lines) in linesByBook {
                for row in try bridge.fetchStudyText(bookID: bookID, lineIndices: Array(lines)) {
                    segments[TextLocator(backend: .otzaria, workKey: "book:\(bookID)", position: .legacyLine(row.lineIndex))] =
                        OtzariaInspectorDocumentMapper.studySegment(bookID: bookID, lineIndex: row.lineIndex,
                            heRef: row.heRef, content: row.content, credit: row.credit)
                }
            }
            try Task.checkCancellation()
            guard bridge.generationSnapshot() == generation else { throw LibraryBackendError.staleRequest }
            // Targets are already in the order of the lines.
            return Dictionary(links.map { ($0.id, $0.targetLocators.compactMap { segments[$0] }) },
                              uniquingKeysWith: { first, _ in first })
        }
        return try await withTaskCancellationHandler {
            let value = try await task.value
            try Task.checkCancellation()
            return value
        } onCancel: { task.cancel() }
        #else
        throw LibraryBackendError.capabilityUnavailable
        #endif
    }

    static func studyGraph(section: LibraryTextSection, rows: [OtzariaAnchoredLinkedSource]) -> LibraryStudyGraph {
        let locators = Dictionary(section.segments.map { ($0.locator.position, $0.locator) }, uniquingKeysWith: { first, _ in first })
        var printed = Set<String>()
        var groups: [String: [OtzariaAnchoredLinkedSource]] = [:]
        var order: [String] = []
        for row in rows {
            let source = row.source
            let id = "otzaria|\(source.id)|\(source.matchedSide)|\(source.linkedBookId)|\(source.linkedLineId)"
            if groups[id] == nil { order.append(id) }
            groups[id, default: []].append(row)
        }
        let links = order.compactMap { id -> LibraryStudyLink? in
            guard let members = groups[id], let first = members.first else { return nil }
            let selected = Set(members.map(\.anchorLineIndex))
            let anchors = section.segments.compactMap { segment -> TextLocator? in
                guard case .legacyLine(let index) = segment.locator.position, selected.contains(index) else { return nil }
                return locators[.legacyLine(index)]
            }
            guard !anchors.isEmpty else { return nil }
            let source = map(first.source, currentBookIsBaseBook: first.currentBookIsBaseBook)
            let targets = Array(Set(members.flatMap(\.linkedLineIndices))).sorted().map {
                TextLocator(backend: .otzaria, workKey: source.locator.workKey, position: .legacyLine($0))
            }
            let link = LibraryStudyLink(id: id, sourceLocators: anchors, targetLocators: targets, source: source)
            // A page beside the text prints whole books: a mention in the same
            // commentary would otherwise appear as its comment on this verse.
            guard link.isCommentary || source.type == "מקור" else { return nil }
            // The same comment may be recorded by more than one link.
            let content = (anchors + targets).map(\.persistenceKey).joined(separator: "|")
            return printed.insert(content).inserted ? link : nil
        }
        return .init(sectionLocator: section.locator, links: links, unanchoredSources: [])
    }

    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        #if os(iOS)
        let backgroundTask = Task.detached(priority: .userInitiated) { () -> [LibraryRelatedSource] in
            try Task.checkCancellation()
            guard locator.backend == .otzaria,
                  let bookID = Self.bookID(from: locator.workKey),
                  case .legacyLine(let lineIndex) = locator.position,
                  let unit = OtzariaMaayanotBridge.shared.getReadingUnit(
                    bookId: bookID,
                    containingLineIndex: lineIndex,
                    mode: OtzariaMaayanotBridge.shared.currentReadingUnitMode
                  ),
                  let anchor = unit.lineAnchors.first(where: { $0.lineIndex == lineIndex }) else {
                throw LibraryBackendError.invalidLocator
            }
            try Task.checkCancellation()
            let sources = try OtzariaMaayanotBridge.shared.fetchLinksForLine(anchor).map(Self.map)
            var seen = Set<String>()
            var deduplicated: [LibraryRelatedSource] = []
            for source in sources {
                let key = "\(source.locator.persistenceKey)|\(source.type)|\(source.category)"
                if seen.insert(key).inserted {
                    deduplicated.append(source)
                }
            }
            return deduplicated
        }

        return try await withTaskCancellationHandler(
            operation: { try await backgroundTask.value },
            onCancel: { backgroundTask.cancel() }
        )
        #else
        throw LibraryBackendError.capabilityUnavailable
        #endif
    }

    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] {
        guard locator.backend == .otzaria else { throw LibraryBackendError.invalidLocator }
        return []
    }

    static func map(_ source: OtzariaLinkedSource) -> LibraryRelatedSource {
        map(source, currentBookIsBaseBook: true)
    }

    /// The panel's list: commentaries first, then references shelf by shelf
    /// (the rows already arrive in catalogue order), every line of a book once.
    static func panelSources(_ rows: [OtzariaLinkedSource]) -> [LibraryRelatedSource] {
        let ranked = rows.map(Self.map).enumerated().map { index, source in
            let isCommentary = OtzariaRelationshipClassifier.classify(category: source.category, type: source.type)
                .relationshipKind == .commentary
            return (rank: isCommentary ? -1 : OtzariaRelationshipClassifier.shelfRank(ofCategory: source.category),
                    index: index, source: source)
        }.sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
        var seen = Set<String>()
        return ranked.map(\.source).filter { seen.insert($0.locator.persistenceKey).inserted }
    }

    private static func map(_ source: OtzariaLinkedSource, currentBookIsBaseBook: Bool) -> LibraryRelatedSource {
        let classification = OtzariaRelationshipClassifier.classify(
            rawConnectionType: source.rawConnectionType,
            matchedSide: source.matchedSide,
            currentBookId: source.matchedSide == 0 ? source.sourceBookId : source.targetBookId,
            currentBookIsBaseBook: currentBookIsBaseBook,
            linkedBookId: source.linkedBookId,
            linkedBookTitle: source.bookTitle,
            linkedBookIsBaseBook: source.linkedBookIsBaseBook,
            linkedBookDependenceType: source.linkedBookDependenceType,
            linkedCategoryPath: source.linkedCategoryPath,
            relation: source.relation
        )
        let resolved = OtzariaCommentatorResolver.resolve(
            bookID: source.linkedBookId,
            bookTitle: source.bookTitle,
            heRef: source.heRef
        )
        let edition = MishnahEditionPolicy.otzariaLine(title: source.bookTitle, heRef: source.heRef, original: source.content)
        return LibraryRelatedSource(
            locator: TextLocator(
                backend: .otzaria,
                workKey: "book:\(source.linkedBookId)",
                position: .legacyLine(source.linkedLineIndex)
            ),
            displayRef: source.bookTitle,
            heRef: source.heRef,
            category: classification.displayCategory,
            type: classification.displayType,
            collectiveTitle: resolved.collectiveTitle,
            heCollectiveTitle: resolved.hebrewCollectiveTitle,
            primaryText: edition?.text ?? source.text,
            translation: nil,
            versionTitle: edition?.credit.title,
            heVersionTitle: edition?.credit.heTitle,
            license: edition?.credit.rawLicense,
            anchorRefs: [source.heRef].compactMap { $0 }
        )
    }

    private static func bookID(from workKey: String) -> Int? {
        guard workKey.hasPrefix("book:") else { return nil }
        return Int(workKey.dropFirst("book:".count))
    }
}

struct OtzariaCommentatorIdentity: Sendable, Equatable {
    let commentatorID: String
    let commentatorName: String
    let hebrewCommentatorName: String?
    let workTitle: String
    let hebrewWorkTitle: String?
    let collectiveTitle: String
    let hebrewCollectiveTitle: String?

    init(
        commentatorID: String,
        commentatorName: String,
        hebrewCommentatorName: String? = nil,
        workTitle: String,
        hebrewWorkTitle: String? = nil,
        collectiveTitle: String,
        hebrewCollectiveTitle: String? = nil
    ) {
        self.commentatorID = commentatorID
        self.commentatorName = commentatorName
        self.hebrewCommentatorName = hebrewCommentatorName
        self.workTitle = workTitle
        self.hebrewWorkTitle = hebrewWorkTitle
        self.collectiveTitle = collectiveTitle
        self.hebrewCollectiveTitle = hebrewCollectiveTitle
    }
}

enum OtzariaCommentatorResolver {
    static func resolve(
        bookID: Int?,
        bookTitle: String,
        heRef: String? = nil,
        authorNameFromDB: String? = nil
    ) -> OtzariaCommentatorIdentity {
        let trimmedTitle = bookTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedAuthor: String? = {
            if let dbAuthor = authorNameFromDB?.trimmingCharacters(in: .whitespacesAndNewlines), !dbAuthor.isEmpty {
                return dbAuthor
            }
            return extractAuthor(from: trimmedTitle)
        }()

        let workTitle = (heRef?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? trimmedTitle
        let heWorkTitle = isHebrewText(workTitle) ? workTitle : nil

        if let author = resolvedAuthor, !author.isEmpty {
            let normalizedAuthor = normalizeAuthorName(author)
            let heName = isHebrewText(normalizedAuthor) ? normalizedAuthor : nil
            return OtzariaCommentatorIdentity(
                commentatorID: "author:\(normalizedAuthor)",
                commentatorName: normalizedAuthor,
                hebrewCommentatorName: heName,
                workTitle: workTitle,
                hebrewWorkTitle: heWorkTitle,
                collectiveTitle: normalizedAuthor,
                hebrewCollectiveTitle: heName
            )
        }

        let fallbackID = bookID.map { "otzaria:book:\($0)" } ?? "title:\(trimmedTitle)"
        let heTitle = isHebrewText(trimmedTitle) ? trimmedTitle : nil
        return OtzariaCommentatorIdentity(
            commentatorID: fallbackID,
            commentatorName: trimmedTitle,
            hebrewCommentatorName: heTitle,
            workTitle: workTitle,
            hebrewWorkTitle: heWorkTitle,
            collectiveTitle: trimmedTitle,
            hebrewCollectiveTitle: heTitle
        )
    }

    static func extractAuthor(from title: String) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Check " על " separator (Hebrew)
        if let range = trimmed.range(of: " על ") {
            let prefix = String(trimmed[..<range.lowerBound])
            let author = normalizeAuthorName(prefix)
            if !author.isEmpty {
                return author
            }
        }

        // Check " on " separator (English)
        if let range = trimmed.range(of: " on ", options: .caseInsensitive) {
            var prefix = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let enPrefixes = ["Commentary of ", "Commentary on ", "Notes on ", "Chiddushei "]
            for p in enPrefixes {
                if prefix.lowercased().hasPrefix(p.lowercased()) {
                    prefix = String(prefix.dropFirst(p.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            if !prefix.isEmpty {
                return prefix
            }
        }

        // Check "חידושי " prefix without " על "
        if trimmed.hasPrefix("חידושי ") {
            let remainder = String(trimmed.dropFirst("חידושי ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if remainder.hasPrefix("אגדות ") {
                let author = String(remainder.dropFirst("אגדות ".count))
                return normalizeAuthorName(author)
            }
            if remainder.hasPrefix("הלכות ") {
                let author = String(remainder.dropFirst("הלכות ".count))
                return normalizeAuthorName(author)
            }
            return normalizeAuthorName(remainder)
        }

        // Check "פירוש " prefix
        if trimmed.hasPrefix("פירוש ") {
            let remainder = String(trimmed.dropFirst("פירוש ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            return normalizeAuthorName(remainder)
        }

        // Check "ביאור " prefix
        if trimmed.hasPrefix("ביאור ") {
            let remainder = String(trimmed.dropFirst("ביאור ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            return normalizeAuthorName(remainder)
        }

        return nil
    }

    static func normalizeAuthorName(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixesToStrip = ["פירוש ", "ביאור ", "חידושי ", "הערות ", "הגהות ", "קונטרס ", "ספר "]
        for prefix in prefixesToStrip {
            // "הערות ומקורות" is one name; only a person's name may follow the word.
            if name.hasPrefix(prefix), !name.dropFirst(prefix.count).hasPrefix("ו") {
                name = String(name.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let hePrefixAcronyms = ["הרמב\"ן", "הריטב\"א", "הרשב\"א", "הר\"ן", "הרא\"ש", "הרמב\"ם", "המהרש\"א", "המהרש\"ל", "הגר\"א"]
        for acronym in hePrefixAcronyms {
            if name == acronym {
                name = String(acronym.dropFirst())
                break
            }
        }
        return name
    }

    private static func isHebrewText(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            if (0x0590...0x05FF).contains(scalar.value) { return true }
        }
        return false
    }
}
