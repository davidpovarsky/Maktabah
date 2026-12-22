import Foundation
import Testing
@testable import Maktabah

// Moved from MaktabahTests/AnnotationTreeDiffTests.swift so it runs in the iOS test round; the macOS
// target is not built in the integration rounds.
@Suite("A mark belongs to the text version it was made on")
struct AnnotationTextVersionTests {
    private func mark(_ context: String, at location: Int, length: Int? = nil) -> Annotation {
        let range = NSRange(location: location, length: length ?? (context as NSString).length)
        return Annotation(
            id: 1, bkId: -3, contentId: 1, range: range, rangeDiacritics: range,
            colorHex: "#FFCC00", type: .highlight, note: nil, createdAt: 0, context: context, page: 1, part: 1
        )
    }

    private let hebrew = "בְּרֵאשִׁית בָּרָא אֱלֹהִים אֵת הַשָּׁמַיִם"
    private let english = "When God began to create heaven and earth"

    @Test("A Hebrew mark is drawn on its Hebrew words, with or without vowels")
    func sameVersion() throws {
        let words = "בָּרָא אֱלֹהִים"
        let location = (hebrew as NSString).range(of: words).location
        let drawn = try #require(CrossBackendAnnotationResolver.placed(mark(words, at: location), in: hebrew))
        #expect(drawn.rangeDiacritics == NSRange(location: location, length: (words as NSString).length))
        // Saved while the vowels were hidden: the same letters, so the same place.
        #expect(CrossBackendAnnotationResolver.placed(mark("ברא אלהים", at: location, length: (words as NSString).length), in: hebrew) != nil)
    }

    @Test("A Hebrew mark is not drawn on the English text at the same offsets, nor the other way round")
    func otherVersion() {
        let hebrewMark = mark("בָּרָא אֱלֹהִים", at: 12)
        #expect(CrossBackendAnnotationResolver.placed(hebrewMark, in: english) == nil)
        let englishMark = mark("began to create", at: 9)
        #expect(CrossBackendAnnotationResolver.placed(englishMark, in: english) != nil)
        #expect(CrossBackendAnnotationResolver.placed(englishMark, in: hebrew) == nil)
    }

    @Test("Words found elsewhere in the same text move there; stored notes are not changed")
    func moved() throws {
        let note = mark("began to create", at: 0)
        let shifted = try #require(CrossBackendAnnotationResolver.placed(note, in: english))
        #expect(shifted.rangeDiacritics.location == 9)
        #expect(note.rangeDiacritics.location == 0)
    }

    @Test("A whole-chapter note has no words to mark; a mark without stored words keeps its offsets")
    func noWords() {
        #expect(CrossBackendAnnotationResolver.placed(mark(" ", at: 0), in: hebrew) == nil)
        let legacy = mark("", at: 3, length: 4)
        #expect(CrossBackendAnnotationResolver.placed(legacy, in: english)?.rangeDiacritics == NSRange(location: 3, length: 4))
    }
}
