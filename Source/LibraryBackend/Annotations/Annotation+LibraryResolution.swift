// Existing cross-backend presentation/resolution, separated from the original value model.
import Foundation

// MARK: - Quoted words

extension Annotation {
    /// The marked words, or nil when there are none to show. A note on a whole
    /// chapter stores a blank or a lone direction mark (U+202B); without a letter or
    /// a digit it is no quote, and a row would draw an empty line for it.
    var quotedText: String? {
        Self.hasReadableText(context) ? context : nil
    }

    static func hasReadableText(_ text: String) -> Bool {
        text.unicodeScalars.contains { CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) }
    }
}

// MARK: - Cross-Backend Title Resolution

extension Annotation {
#if !MAKTABAH_EXTENSION
    var resolvedBookTitle: String {
        let locator = backendLocator ?? (bkId < 0 ? LegacyIdentityRegistry.shared.locator(for: bkId) : nil)
        if let locator {
            // Shown in the language of the loaded catalogue, also for notes on
            // books whose stored id is not in it (older Sefaria books).
            if locator.backend != .otzaria,
               let current = LibraryCatalogStore.shared.currentTitle(forWorkKey: locator.workKey, backend: locator.backend) {
                return current
            }
            if let cached = LegacyIdentityRegistry.shared.title(for: locator) {
                return cached
            }
            if locator.backend != .otzaria {
                // Titles are kept for the book, not for each of its passages.
                let book = TextLocator(backend: locator.backend, workKey: locator.workKey, position: .canonicalRef(locator.workKey))
                return LegacyIdentityRegistry.shared.title(for: book) ?? locator.workKey
            }
            if locator.backend == .otzaria {
                let otzariaId = Self.extractOtzariaBookId(from: locator.workKey)
                if let otzariaId, let book = LibraryCatalogStore.shared.getBook([otzariaId]).first {
                    return book.book
                }
            }
        }
        if bkId > 0 {
            if let book = LibraryCatalogStore.shared.getBook([bkId]).first {
                return book.book
            }
            return "ספר #\(bkId)"
        }
        if let loc = LegacyIdentityRegistry.shared.locator(for: bkId) {
            if loc.backend != .otzaria,
               let current = LibraryCatalogStore.shared.currentTitle(forWorkKey: loc.workKey, backend: loc.backend) {
                return current
            }
            if let cached = LegacyIdentityRegistry.shared.title(for: loc) {
                return cached
            }
            if loc.backend != .otzaria { return loc.workKey }
            if let otzariaId = Self.extractOtzariaBookId(from: loc.workKey),
               let book = LibraryCatalogStore.shared.getBook([otzariaId]).first {
                return book.book
            }
        }
        return String(localized: "Unknown Book (\(bkId))")
    }
#endif
}

#if !MAKTABAH_EXTENSION
enum CrossBackendAnnotationResolver {
    static func annotations(
        forBookID bookID: Int,
        contentID: Int,
        text: String,
        locator: TextLocator?,
        repository: AnnotationRepository = .shared,
        manager: AnnotationManager? = nil
    ) -> [Annotation] {
        resolution(forBookID: bookID, contentID: contentID, text: text, locator: locator,
                   renderedSegments: [], repository: repository).placed
    }

    #if os(iOS)
    @MainActor
    static func renderedSegments(for reader: ReaderViewModel) -> [LibraryRenderedSegment] {
        if let model = reader.backendRenderModel {
            return model.text.utf8.elementsEqual(reader.contentText.utf8) ? model.renderedSegments : []
        }
        guard BackendCoordinator.shared.activeBackendID == .otzaria, let book = reader.currentBook,
              let unit = OtzariaMaayanotBridge.shared.cachedReadingUnit(bookId: book.id, contentId: reader.currentContentId),
              unit.plainText.utf8.elementsEqual(reader.contentText.utf8) else { return [] }
        return unit.lineAnchors.map { anchor in
            let locator = TextLocator(backend: .otzaria, workKey: book.backendLocator?.workKey ?? "book:\(book.id)",
                                      position: .legacyLine(anchor.lineIndex))
            let segment = LibraryTextSegment(locator: locator, heRef: anchor.heRef, primaryText: anchor.text,
                translation: nil, sourceCredit: anchor.originalText == nil ? nil : MishnahEditionPolicy.bundledCredit)
            return LibraryRenderedSegment(rangeLocation: anchor.range.location, rangeLength: anchor.range.length, segment: segment)
        }
    }
    #endif

    typealias Resolution = (placed: [Annotation], unplaced: [Annotation])

    static func resolution(
        forBookID bookID: Int, contentID: Int, text: String, locator: TextLocator?,
        renderedSegments: [LibraryRenderedSegment], repository: AnnotationRepository = .shared
    ) -> Resolution {
        let stored = (try? repository.getAnnotations(bkId: bookID, contentId: contentID)) ?? []
        if usesSegmentMatching(locator, renderedSegments) {
            // Work equivalence alone cannot identify a segment in another backend.
            return resolveSegments(stored, in: text, renderedSegments: renderedSegments)
        }
        guard !text.isEmpty else { return (stored, []) }
        let exact = stored.compactMap { placed($0, in: text) }
        guard let locator else { return (exact, []) }

        var byID = Dictionary(uniqueKeysWithValues: exact.compactMap { annotation in
            annotation.id.map { ($0, annotation) }
        })
        let source = text as NSString
        let allBookAnnotations = (try? repository.getAnnotations(bkId: bookID)) ?? []
        for annotation in allBookAnnotations {
            guard let id = annotation.id, byID[id] == nil,
                  let annotationLocator = annotation.backendLocator,
                  CrossBackendBookIdentityIndex.shared.areEquivalent(annotationLocator, locator),
                  !annotation.context.isEmpty else { continue }
            let exactMatch = source.range(of: annotation.context)
            let match = exactMatch.location == NSNotFound
                ? normalizedRange(of: annotation.context, in: text)
                : exactMatch
            guard match.location != NSNotFound else { continue }
            var rebased = annotation
            rebased.range = match
            rebased.rangeDiacritics = match
            byID[id] = rebased
        }
        let result = byID.values.sorted {
            if $0.range.location == $1.range.location { return ($0.id ?? 0) < ($1.id ?? 0) }
            return $0.range.location < $1.range.location
        }
        return (result, [])
    }

    static func usesSegmentMatching(_ locator: TextLocator?, _ segments: [LibraryRenderedSegment]) -> Bool {
        if let locator = locator ?? segments.first?.locator, locator.backend != .otzaria {
            return MishnahEditionPolicy.preferred(for: locator.workKey) != nil || DefaultEditionPolicy.contains(locator.workKey)
        }
        return segments.contains {
            $0.locator.backend == .otzaria && $0.segment.sourceCredit?.title == MishnahEditionPolicy.edition.title
        }
    }

    static func preservingCoordinates(of stored: Annotation, in edit: Annotation) -> Annotation {
        guard stored.id != nil, stored.id == edit.id, stored.bkId == edit.bkId, stored.contentId == edit.contentId,
              stored.backendLocator == edit.backendLocator, stored.context.utf8.elementsEqual(edit.context.utf8) else {
            return edit
        }
        var value = edit
        value.range = stored.range
        value.rangeDiacritics = stored.rangeDiacritics
        return value
    }

    private static func isSingleSegment(_ line: LibraryRenderedSegment) -> Bool {
        let locator = line.locator
        guard usesSegmentMatching(locator, [line]) else { return false }
        if locator.backend == .otzaria {
            if case .legacyLine = locator.position { return true }
            return false
        }
        guard case .canonicalRef(let ref) = locator.position,
              ref.hasPrefix(locator.workKey + " ") || ref.hasPrefix(locator.workKey + ", ") else { return false }
        if MishnahEditionPolicy.preferred(for: locator.workKey) == nil {
            // The address may include a folio or a named schema node. Only a leaf is a witness.
            guard let address = ref.split(separator: " ").last, !address.contains("-") else { return false }
            return address.last?.isNumber == true
        }
        let parts = ref.dropFirst(locator.workKey.count + 1).split(separator: ":", omittingEmptySubsequences: false)
        return parts.count == 2 && parts.allSatisfy { (Int($0) ?? 0) > 0 }
    }

    static func resolveSegments(
        _ stored: [Annotation], in text: String, renderedSegments: [LibraryRenderedSegment]
    ) -> Resolution {
        let lines = Dictionary(grouping: renderedSegments, by: \.locator)
        var result: Resolution = ([], [])
        for mark in stored where !LibraryStudyAnnotationScope.isStudyRecord(mark.ckRecordId) {
            if mark.context.isEmpty {
                result.placed.append(mark)
                continue
            }
            guard mark.quotedText != nil else { continue }
            guard let locator = mark.backendLocator, let candidates = lines[locator], candidates.count == 1,
                  let line = candidates.first, isSingleSegment(line),
                  let range = Range(line.range, in: text),
                  let match = segmentRange(of: mark.context, in: String(text[range]), segment: line.segment) else {
                result.unplaced.append(mark)
                continue
            }
            var copy = mark
            copy.range = NSRange(location: line.range.location + match.location, length: match.length)
            copy.rangeDiacritics = copy.range
            result.placed.append(copy)
        }
        result.placed.sort { $0.range.location < $1.range.location }
        return result
    }

    // Keep every word, including numbers and foreign words. Ignoring those could
    // turn a different sentence into a unique-looking match.
    private static let token = try? NSRegularExpression(
        pattern: #"[\p{L}\p{M}\p{Nd}]+(?:['’״"׳][\p{L}\p{M}\p{Nd}]+)*['’׳]?"#
    )

    private static func words(_ text: String, exact: Bool) -> [(key: String, range: NSRange)] {
        let raw = text as NSString
        guard let token else { return [] }
        return token.matches(in: text, range: NSRange(location: 0, length: raw.length)).map { match in
            let value = raw.substring(with: match.range)
            if exact { return (value, match.range) }
            var key = normalized(value).text
            if ["ר'", "ר׳", "ר’", "ור'", "ור׳", "ור’"].contains(key) {
                key = String(key.dropLast()) + "בי"
            }
            return (key, match.range)
        }
    }

    private static func spellingVariant(_ lhs: String, _ rhs: String) -> Bool {
        // Only one internal yod/vav, never a prefix, suffix or arbitrary edit.
        guard abs(lhs.utf16.count - rhs.utf16.count) == 1 else { return false }
        let (long, short) = lhs.count > rhs.count ? (Array(lhs), Array(rhs)) : (Array(rhs), Array(lhs))
        guard short.count >= 3, long.count == short.count + 1, long.first == short.first, long.last == short.last else {
            return false
        }
        return (1..<(long.count - 1)).contains { i in
            (long[i] == "י" || long[i] == "ו") && long[..<i].elementsEqual(short[..<i])
                && long[(i + 1)...].elementsEqual(short[i...])
        }
    }

    static func segmentRange(of context: String, in line: String, segment: LibraryTextSegment) -> NSRange? {
        // Legacy notes have no column field. The table changes Hebrew/Aramaic
        // sources and English translations. Withhold scriptless or mixed selections.
        let hebrew = context.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) }
        let latin = context.utf8.contains { (65...90).contains($0) || (97...122).contains($0) }
        guard hebrew != latin else { return nil }
        let source = segment.sourceText.readerPlainText
        let translation = segment.translation?.readerPlainText ?? ""
        let visible = hebrew ? source : translation
        let other = hebrew ? translation : source
        guard !visible.isEmpty, let column = columnOffset(of: visible, in: line, source: hebrew) else { return nil }
        let needle = words(context, exact: !hebrew)
        guard !needle.isEmpty else { return nil }
        var match: NSRange?
        for field in [visible, other] where !field.isEmpty {
            let haystack = words(field, exact: !hebrew)
            if needle.count <= haystack.count {
                for start in 0...(haystack.count - needle.count) {
                    var exact = 0
                    let compatible = needle.indices.allSatisfy { i in
                        let lhs = needle[i].key, rhs = haystack[start + i].key
                        if lhs == rhs { exact += 1; return true }
                        return hebrew && spellingVariant(lhs, rhs)
                    }
                    guard compatible else { continue }
                    // A second match in either field is ambiguous. A spelling
                    // change needs two unchanged words of support.
                    guard match == nil, exact >= min(2, needle.count) else { return nil }
                    match = NSUnionRange(haystack[start].range, haystack[start + needle.count - 1].range)
                }
            }
            guard match != nil else { return nil }
        }
        return match.map { NSRange(location: column + $0.location, length: $0.length) }
    }

    private static func columnOffset(of value: String, in line: String, source: Bool) -> Int? {
        // The render model may wrap either column in a directional embedding.
        // Match the complete field at its own edge, never a quote in the other column.
        for prefix in ["", "\u{202A}", "\u{202B}"] {
            let block = prefix + value + (prefix.isEmpty ? "" : "\u{202C}")
            if line.utf8.elementsEqual(block.utf8) { return prefix.utf16.count }
            if source, line.hasPrefix(block + "\n") { return prefix.utf16.count }
            if !source, line.hasSuffix("\n" + block) { return line.utf16.count - block.utf16.count + prefix.utf16.count }
        }
        return nil
    }

    /// Where a stored mark goes in `text`, or nil when `text` is another version.
    ///
    /// A mark belongs to the text it was made on. Its offsets are kept with the
    /// content id, which a translation shares, so a Hebrew mark was drawn on the
    /// same offsets of the English text (and the other way round). The words it was
    /// made on (`context`) decide: at its offsets (vowels and directional marks
    /// aside) it is drawn there; found elsewhere in the same text it moves there;
    /// not found, nothing is drawn. Stored notes do not change. A mark without
    /// stored words keeps its offsets; one whose words are only spaces (a note on a
    /// whole chapter) has nothing to mark.
    static func placed(_ annotation: Annotation, in text: String) -> Annotation? {
        guard !annotation.context.isEmpty else { return annotation }
        let words = normalized(annotation.context).text
        guard !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let source = text as NSString
        let range = annotation.rangeDiacritics
        if range.location != NSNotFound, range.length > 0, NSMaxRange(range) <= source.length,
           normalized(source.substring(with: range)).text == words {
            return annotation
        }
        let exactMatch = source.range(of: annotation.context)
        let match = exactMatch.location == NSNotFound ? normalizedRange(of: annotation.context, in: text) : exactMatch
        guard match.location != NSNotFound, match.length > 0 else { return nil }
        var moved = annotation
        moved.range = match
        moved.rangeDiacritics = match
        return moved
    }

    static func normalizedRange(of needle: String, in text: String) -> NSRange {
        let normalizedNeedle = normalized(needle).text
        guard !normalizedNeedle.isEmpty else { return NSRange(location: NSNotFound, length: 0) }
        let haystack = normalized(text)
        let match = (haystack.text as NSString).range(of: normalizedNeedle)
        guard match.location != NSNotFound,
              match.location < haystack.offsets.count,
              NSMaxRange(match) <= haystack.offsets.count else {
            return NSRange(location: NSNotFound, length: 0)
        }
        let start = haystack.offsets[match.location]
        var endIndex = NSMaxRange(match)
        if match.length > 0 {
            let lastStart = haystack.offsets[endIndex - 1]
            while endIndex < haystack.offsets.count, haystack.offsets[endIndex] == lastStart {
                endIndex += 1
            }
        }
        let end = endIndex == haystack.offsets.count
            ? (text as NSString).length
            : haystack.offsets[endIndex]
        return NSRange(location: start, length: max(0, end - start))
    }

    private static func normalized(_ value: String) -> (text: String, offsets: [Int]) {
        var output = ""
        var offsets: [Int] = []
        var originalOffset = 0
        for scalar in value.unicodeScalars {
            let length = scalar.utf16.count
            let isDirectionalControl = (0x202A...0x202E).contains(Int(scalar.value))
                || (0x2066...0x2069).contains(Int(scalar.value))
            if !CharacterSet.nonBaseCharacters.contains(scalar) && !isDirectionalControl {
                output.unicodeScalars.append(scalar)
                for _ in 0..<length { offsets.append(originalOffset) }
            }
            originalOffset += length
        }
        let lowercased = output.lowercased()
        if lowercased.utf16.elementsEqual(output.utf16) {
            return (lowercased, offsets)
        }

        // Preserve whole-string casing; map each emitted unit to its original scalar.
        var lowercasedOffsets: [Int] = []
        lowercasedOffsets.reserveCapacity(lowercased.utf16.count)
        var outputOffset = 0
        for scalar in output.unicodeScalars {
            let originalStart = offsets[outputOffset]
            for _ in String(scalar).lowercased().utf16 {
                lowercasedOffsets.append(originalStart)
            }
            outputOffset += scalar.utf16.count
        }
        return (lowercased, lowercasedOffsets)
    }
}
#endif
