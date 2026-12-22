// Existing cross-backend presentation/resolution, separated from the original value model.
import Foundation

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
        let exact = (try? repository.getAnnotations(bkId: bookID, contentId: contentID)) ?? []
        guard let locator, !text.isEmpty else { return exact }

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
        return byID.values.sorted {
            if $0.range.location == $1.range.location { return ($0.id ?? 0) < ($1.id ?? 0) }
            return $0.range.location < $1.range.location
        }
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
