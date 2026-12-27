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
extension AnnotationEvent {
    // A single batch can include both page and group marks. Refresh from
    // the repository so every open window uses its own current rendering.
    var requiresCommentaryRefresh: Bool {
        func needsProjection(_ mark: Annotation) -> Bool {
            let owner = mark.backendLocator ?? LegacyIdentityRegistry.shared.locator(for: mark.contentId)
            return owner?.commentaryPageCandidate != nil
        }
        switch self {
        case .added(let mark), .updated(let mark): return needsProjection(mark)
        case .batchAdded(let marks), .batchUpdated(let marks): return marks.contains(where: needsProjection)
        default: return false
        }
    }
}

enum CrossBackendAnnotationResolver {
    static func annotations(
        forBookID bookID: Int,
        contentID: Int,
        text: String,
        locator: TextLocator?,
        renderModel: LibraryReaderRenderModel? = nil,
        repository: AnnotationRepository = .shared,
        manager: AnnotationManager? = nil
    ) -> [Annotation] {
        let exact: [Annotation]
        let allBookAnnotations: [Annotation]
        if let locator, let renderModel, renderModel.commentaryPage == locator || renderModel.cachedGroup == locator {
            guard renderModel.text.utf8.elementsEqual(text.utf8) else { return [] }
            allBookAnnotations = (try? repository.getAnnotations(bkId: bookID)) ?? []
            exact = allBookAnnotations.compactMap { mark in
                commentaryMark(mark, page: locator, pageID: contentID, model: renderModel,
                    registered: LegacyIdentityRegistry.shared.locator(for: mark.contentId))
            }
        } else {
            let stored = (try? repository.getAnnotations(bkId: bookID, contentId: contentID)) ?? []
            guard !text.isEmpty else { return stored }
            exact = stored.compactMap { placed($0, in: text) }
            guard locator != nil else { return exact }
            allBookAnnotations = (try? repository.getAnnotations(bkId: bookID)) ?? []
        }
        guard let locator else { return exact }

        var byID = Dictionary(uniqueKeysWithValues: exact.compactMap { annotation in
            annotation.id.map { ($0, annotation) }
        })
        let source = text as NSString
        for annotation in allBookAnnotations {
            guard let id = annotation.id, byID[id] == nil,
                  let annotationLocator = annotation.backendLocator,
                  CrossBackendBookIdentityIndex.shared.areEquivalent(annotationLocator, locator),
                  !annotation.context.isEmpty else { continue }
            // An equivalent work has no Sefaria segment to disambiguate repeated words.
            let commentary = renderModel?.commentaryPage == locator || renderModel?.cachedGroup == locator
            let exactMatch = source.range(of: annotation.context)
            let match: NSRange
            if commentary || exactMatch.location == NSNotFound {
                let normalized = normalizedRange(of: annotation.context, in: text, requireUnique: commentary)
                guard normalized.location != NSNotFound else { continue }
                match = exactMatch.location == NSNotFound ? normalized : exactMatch
            } else {
                match = exactMatch
            }
            guard match.location != NSNotFound else { continue }
            var rebased = annotation
            rebased.range = match
            rebased.rangeDiacritics = match
            byID[id] = rebased
        }
        return byID.values.sorted {
            if $0.range.location == $1.range.location { return ($0.id ?? 0) < ($1.id ?? 0) }
            return $0.range.location < $1.range.location
        }
    }

    /// A projected copy keeps its durable owner. Only a scroll event needs
    /// a temporary page ID, since the text view checks that ID before jumping.
    static func commentaryMark(_ mark: Annotation, page: TextLocator, pageID: Int,
                               model: LibraryReaderRenderModel, registered: TextLocator?) -> Annotation? {
        let samePage = model.commentaryPage == page && mark.contentId == pageID
        let cached = model.cachedGroup == page && mark.contentId == pageID
        guard let anchor = mark.backendLocator ?? registered ?? (samePage || cached ? page : nil),
              (model.commentaryPage == page && anchor.commentaryPageCandidate == page) ||
              (cached && anchor.commentaryGroup == page) else { return nil }
        if let registered, registered != (samePage ? page : anchor.commentaryGroup) { return nil }
        let words = normalized(mark.context).text
        guard mark.context.isEmpty || !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let source = model.text as NSString
        let group = anchor.commentaryGroup
        func projected(_ range: NSRange) -> Annotation {
            var copy = mark
            copy.rangeDiacritics = range
            copy.range = model.text.calculateRangeWithoutHarakat(from: range, in: model.text)
            return copy
        }
        // Offsets include the opening direction marker. A segment anchors
        // the start of a selection, which can continue into the next comment.
        let mapped = samePage
            ? model.pageRange(mark.rangeDiacritics, within: NSRange(location: 0, length: source.length))
            : model.storedGroupRange(mark.rangeDiacritics, group: cached ? page : registered)
        // A page mark does not record which hit was focused when it was
        // saved. Beyond an insertion require unique words, even at a raw match.
        if let range = mapped,
           !samePage || mark.context.isEmpty || (model.focusInsertion?.location ?? source.length) >= NSMaxRange(range),
           let start = model.renderedSegment(at: range.location),
           anchor == page || anchor == start.locator || anchor == start.locator.commentaryGroup,
           mark.context.isEmpty || normalized(source.substring(with: range)).text == words {
            return samePage ? mark : projected(range)
        }
        // If the text moved, never search outside the saved segment or group.
        guard !mark.context.isEmpty, let group else { return nil }
        let scope = anchor == group ? model.groupRange(group, visual: true) :
            model.renderedSegments.first(where: { $0.locator == anchor })?.visualRange
        guard let bounds = scope else { return nil }
        let local = normalizedRange(of: mark.context, in: source.substring(with: bounds), requireUnique: true)
        return model.pageRange(local, within: bounds).map(projected)
    }

    // A refresh can race a render. Check the final displayed words too,
    // without moving a range outside its verified group in the text view.
    static func canDraw(_ mark: Annotation, at range: NSRange, in text: String) -> Bool {
        guard !mark.context.isEmpty,
              (mark.backendLocator ?? LegacyIdentityRegistry.shared.locator(for: mark.contentId))?.commentaryPageCandidate != nil
        else { return true }
        // TextKit receives cleaned text, including removal of section signs.
        let words = normalized(mark.context.cleanedText()).text
        return !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            normalized((text as NSString).substring(with: range)).text == words
    }

    static func scrollTarget(_ mark: Annotation, model: LibraryReaderRenderModel, pageID: Int) -> Annotation? {
        guard let page = model.commentaryPage ?? model.cachedGroup, let copy = commentaryMark(mark, page: page, pageID: pageID,
            model: model, registered: LegacyIdentityRegistry.shared.locator(for: mark.contentId)) else { return nil }
        return Annotation(id: copy.id, bkId: copy.bkId, contentId: pageID, range: copy.range,
            rangeDiacritics: copy.rangeDiacritics, colorHex: copy.colorHex, type: copy.type, note: copy.note,
            createdAt: copy.createdAt, context: copy.context, page: copy.page, part: copy.part,
            pageArb: copy.pageArb, partArb: copy.partArb, tags: copy.tags, ckRecordId: copy.ckRecordId,
            lastModified: copy.lastModified, backendLocator: copy.backendLocator)
    }

    /// Only editable fields come from the draft. A tag or sync update does
    /// not invalidate the draft or turn display ranges into storage ranges.
    static func commentaryEdit(_ edit: Annotation, original: Annotation) -> Annotation? {
        guard let id = original.id, edit.id == id, original.bkId == edit.bkId,
              original.contentId == edit.contentId, original.backendLocator == edit.backendLocator else { return nil }
        var result = original
        result.note = edit.note
        result.tags = edit.tags
        result.colorHex = edit.colorHex
        result.type = edit.type
        return result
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

    static func normalizedRange(of needle: String, in text: String, requireUnique: Bool = false) -> NSRange {
        let normalizedNeedle = normalized(needle).text
        guard !normalizedNeedle.isEmpty else { return NSRange(location: NSNotFound, length: 0) }
        let haystack = normalized(text)
        let match = (haystack.text as NSString).range(of: normalizedNeedle)
        guard match.location != NSNotFound,
              match.location < haystack.offsets.count,
              NSMaxRange(match) <= haystack.offsets.count else {
            return NSRange(location: NSNotFound, length: 0)
        }
        // The last match differs even when two occurrences overlap.
        if requireUnique, match != (haystack.text as NSString).range(of: normalizedNeedle, options: .backwards) {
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
