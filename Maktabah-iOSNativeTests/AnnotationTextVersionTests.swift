import Foundation
import Testing
@testable import Maayanot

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

@Suite("A quote without letters or digits is no quote")
struct AnnotationQuotedTextTests {
    private func note(_ context: String) -> Annotation {
        Annotation(id: 1, bkId: -3, contentId: 1, range: NSRange(location: 0, length: 1),
                   rangeDiacritics: NSRange(location: 0, length: 1), colorHex: "#FFCC00", type: .highlight,
                   note: "Compare with verse 14", createdAt: 0, context: context, page: 1, part: 1)
    }

    @Test("A lone direction mark, a blank or punctuation draws no quote line")
    func noQuote() {
        #expect(note("\u{202B}").quotedText == nil) // as stored for a whole-chapter note
        #expect(note(" ").quotedText == nil)
        #expect(note("").quotedText == nil)
        #expect(note("\u{200F}\u{05C3}").quotedText == nil)
    }

    @Test("Words and numbers are a quote")
    func quote() {
        #expect(note("וַיֹּאמֶר אֱלֹהִים").quotedText == "וַיֹּאמֶר אֱלֹהִים")
        #expect(note("God said").quotedText == "God said")
        #expect(note("12").quotedText == "12")
    }
}

@Suite("Mishnah marks stay on their own line")
struct MishnahMarkTests {
    private let work = "Mishnah Berakhot"

    private func locator(_ line: Int, _ backend: BackendID = .sefaria) -> TextLocator {
        TextLocator(backend: backend, workKey: work, position: .canonicalRef("\(work) 1:\(line)"))
    }

    private func mark(_ context: String, at locator: TextLocator?) -> Annotation {
        let range = NSRange(location: 0, length: context.utf16.count)
        return Annotation(id: 7, bkId: -3, contentId: 3, range: range, rangeDiacritics: range,
                          colorHex: "#FFCC00", type: .highlight, note: "keep", createdAt: 0,
                          context: context, page: 1, part: 1, backendLocator: locator)
    }

    private func line(_ text: String, at location: Int, locator: TextLocator) -> LibraryRenderedSegment {
        let segment = LibraryTextSegment(locator: locator, heRef: nil, primaryText: text, translation: nil)
        return LibraryRenderedSegment(rangeLocation: location, rangeLength: text.utf16.count, segment: segment)
    }

    @Test("Pointing, punctuation, a geresh and one internal spelling difference preserve the original note")
    func projection() throws {
        let prefix = "😀\n\n"
        let text = "אמר רבי דן, קוראין כאן"
        for backend in [BackendID.sefaria, .sefariaEmbedded] {
            let ref = locator(2, backend)
            let saved = mark("ר׳ דָּן קֹרְאִין: כאן", at: ref)
            let result = CrossBackendAnnotationResolver.resolveMishnah(
                [saved], in: prefix + text, renderedSegments: [line(text, at: prefix.utf16.count, locator: ref)]
            )
            let drawn = try #require(result.placed.first)
            #expect(((prefix + text) as NSString).substring(with: drawn.rangeDiacritics) == "רבי דן, קוראין כאן")
            #expect(drawn.range == drawn.rangeDiacritics)
            #expect(drawn.context == saved.context && drawn.note == saved.note)
            #expect(saved.rangeDiacritics.location == 0 && saved.range.location == 0)
            #expect(result.unplaced.isEmpty)
            var edit = drawn
            edit.note = "updated"
            var expected = saved
            expected.note = edit.note
            #expect(CrossBackendAnnotationResolver.preservingCoordinates(of: saved, in: edit) == expected)
        }
    }

    @Test("An exact copy in the next mishnah, a substring or two equivalent candidates cannot take a mark")
    func ambiguity() {
        let first = "רבי דן אמר, ר' דן אמר, ודוד"
        let second = "דוד"
        let segments = [line(first, at: 0, locator: locator(1)),
                        line(second, at: first.utf16.count + 2, locator: locator(2))]
        for saved in [mark("דוד", at: locator(1)), mark("רבי דן אמר", at: locator(1)),
                      mark("דוד", at: nil), mark("דוד", at: locator(3)), mark("דוד", at: locator(2, .sefariaEmbedded))] {
            let result = CrossBackendAnnotationResolver.resolveMishnah(
                [saved], in: first + "\n\n" + second, renderedSegments: segments
            )
            #expect(result.placed.isEmpty)
            #expect(result.unplaced == [saved])
        }
    }

    @Test("A single spelling guess or a quote in the translation cannot establish a match")
    func uncertain() {
        let source = "שלום כיתה"
        let translation = "Hello שלום"
        let segment = LibraryTextSegment(locator: locator(1), heRef: nil, primaryText: source, translation: translation)
        #expect(CrossBackendAnnotationResolver.mishnahRange(of: "שלם", in: source, segment: segment) == nil)
        #expect(CrossBackendAnnotationResolver.mishnahRange(of: "שלום", in: translation, segment: segment) == nil)
        #expect(CrossBackendAnnotationResolver.mishnahRange(of: "Hello", in: translation, segment: segment)?.location == 0)
        let alternatives = LibraryTextSegment(locator: locator(1), heRef: nil, primaryText: "שלום שלם", translation: nil)
        #expect(CrossBackendAnnotationResolver.mishnahRange(of: "שלום", in: "שלום שלם", segment: alternatives) == nil)
    }

    @Test("Only a confirmed Otzaria line can receive the replacement mark")
    func otzariaLine() {
        let address = TextLocator(backend: .otzaria, workKey: "book:7", position: .legacyLine(11))
        let text = "רבי דן"
        var segment = LibraryTextSegment(locator: address, heRef: "משנה ברכות א:ב", primaryText: text, translation: nil)
        func resolve() -> CrossBackendAnnotationResolver.Resolution {
            let row = LibraryRenderedSegment(rangeLocation: 0, rangeLength: text.utf16.count, segment: segment)
            return CrossBackendAnnotationResolver.resolveMishnah([mark("ר' דן", at: address)], in: text, renderedSegments: [row])
        }
        #expect(resolve().placed.isEmpty)
        segment.sourceCredit = MishnahEditionPolicy.bundledCredit
        #expect(resolve().placed.first?.rangeDiacritics == NSRange(location: 0, length: text.utf16.count))
    }

    @Test("No quote preserves legacy offsets, a blank chapter note draws nothing, study records retain their own scope")
    func exclusions() {
        let legacy = mark("", at: nil)
        var study = mark("שלום", at: locator(1))
        study.ckRecordId = "study.segment.v1.bad"
        let result = CrossBackendAnnotationResolver.resolveMishnah(
            [legacy, study, mark("\u{202B} ", at: locator(1))], in: "שלום",
            renderedSegments: [line("שלום", at: 0, locator: locator(1))]
        )
        #expect(result.placed == [legacy])
        #expect(result.unplaced.isEmpty)
    }
}
