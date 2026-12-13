import Foundation
import CoreGraphics

@main
struct SnapshotFixture {
    typealias Snapshot = OtzariaReaderStudySnapshot
    typealias Failure = Snapshot.ValidationError
    enum VersionChoice { case fromAnchor, provided(LibraryTextVersionSelection?) }

    static let text = "\u{2067}בְּרֵאשִׁית\u{2069}\n\u{2066}In the beginning 🌍\u{2069}"
    static var passed = 0
    static var failed = 0

    static func anchor(
        text: String = SnapshotFixture.text,
        version: LibraryTextVersionSelection? = nil,
        schema: Int = 1,
        bookID: Int = 42,
        lineID: Int = 531,
        locator: TextLocator? = nil,
        unitMode: String = "paragraph",
        displayedHash: String? = nil,
        lineHash: String? = nil,
        corpus: OtzariaReaderSourceAnchor.Corpus? = nil
    ) -> OtzariaReaderSourceAnchor {
        .init(schemaVersion: schema,
              corpus: corpus ?? .init(repository: "fixture-owner/fixture-corpus",
                profileID: "fixture-production", profileVersion: 1,
                releaseID: 9007199254740997, releaseTag: "v2026.12.13",
                archiveSHA256: String(repeating: "a", count: 64)),
              bookID: bookID, canonicalTitle: "ספר ניסוי — synthetic fixture",
              sourceName: "fixture-source", lineID: lineID,
              locator: locator ?? .init(backend: .otzaria, workKey: "fixture/תורה/ספר.txt",
                                      position: .legacyLine(0)),
              unitMode: unitMode, textVersion: version,
              lineTextSHA256: lineHash ?? OtzariaReaderSourceAnchor.fingerprint("original fixture line"),
              displayedTextSHA256: displayedHash ?? OtzariaReaderSourceAnchor.fingerprint(text))
    }

    static func validate(
        _ source: OtzariaReaderSourceAnchor,
        text: String = SnapshotFixture.text,
        renderText: String? = nil,
        bookID: Int = 42,
        locator: TextLocator? = nil,
        version: VersionChoice = .fromAnchor,
        mode: LibraryReaderTextMode = .source,
        range: NSRange? = nil
    ) throws -> Snapshot {
        let selectedVersion: LibraryTextVersionSelection?
        switch version {
        case .fromAnchor: selectedVersion = source.textVersion
        case .provided(let selected): selectedVersion = selected
        }
        return try Snapshot.validatingDTO(anchor: source, bookID: bookID,
            locator: locator ?? source.locator, contentText: text, renderModelText: renderText ?? text,
            version: selectedVersion, renderMode: mode, selectedRange: range)
    }

    static func rejects(_ expected: Failure, _ operation: () throws -> Snapshot) -> Bool {
        do { _ = try operation(); return false }
        catch let actual as Failure { return actual == expected }
        catch { return false }
    }

    static func check(_ name: String, _ operation: () throws -> Bool) {
        do {
            if try operation() {
                passed += 1
                print("PASS " + name)
            } else {
                failed += 1
                print("FAIL " + name)
            }
        } catch {
            failed += 1
            print("FAIL " + name + " threw " + String(describing: error))
        }
    }

    static func main() {
        let valid = anchor()
        check("valid value snapshot preserves original bytes") {
            let value = try validate(valid)
            return value.anchor == valid && value.renderedText.utf8.elementsEqual(text.utf8)
                && value.selection == nil
        }
        check("render mode is copied without authorizing it") {
            try validate(valid, mode: .both).renderMode == .both
        }
        check("bidi controls remain part of selected quote") {
            let range = NSRange(location: 0, length: (text as NSString).length)
            let value = try validate(valid, range: range)
            return value.selection?.startUTF16 == 0
                && value.selection?.endUTF16 == range.length
                && value.selection?.quoteSHA256 == valid.displayedTextSHA256
        }
        check("canonical Unicode equality is insufficient for render bytes") {
            let composed = "\u{00E9}"
            let decomposed = "e\u{0301}"
            guard composed == decomposed, !composed.utf8.elementsEqual(decomposed.utf8) else { return false }
            return rejects(.renderTextMismatch) {
                try validate(anchor(text: composed), text: composed, renderText: decomposed)
            }
        }
        check("equal display bytes require original content hash") {
            rejects(.displayedTextMismatch) { try validate(valid, text: text + "!") }
        }
        check("canonical equivalent displayed text still changes source hash") {
            let composed = "\u{00E9}", decomposed = "e\u{0301}"
            return rejects(.displayedTextMismatch) {
                try validate(anchor(text: composed), text: decomposed)
            }
        }
        check("original source API is included; exact version bytes are stricter") {
            let original = LibraryTextVersionSelection(title: "\u{00E9}", language: "he")
            let changed = LibraryTextVersionSelection(title: "e\u{0301}", language: "he")
            let source = anchor(version: original)
            guard original == changed, source.verifiesDisplayedText(text, version: changed) else { return false }
            return rejects(.versionMismatch) {
                try validate(source, version: .provided(changed))
            }
        }
        check("version language bytes are exact") {
            let source = anchor(version: .init(title: "v", language: "\u{00E9}"))
            return rejects(.versionMismatch) {
                try validate(source, version: .provided(.init(title: "v", language: "e\u{0301}")))
            }
        }
        check("nil version differs from explicit empty version") {
            rejects(.versionMismatch) {
                try validate(valid, version: .provided(.init(title: "", language: "")))
            }
        }
        check("explicit version cannot become provider default") {
            rejects(.versionMismatch) {
                try validate(anchor(version: .init(title: "v", language: "he")), version: .provided(nil))
            }
        }
        check("matching exact version remains valid") {
            let version = LibraryTextVersionSelection(title: "מַהֲדוּרָה 🌍", language: "he")
            return try validate(anchor(version: version), version: .provided(version)).anchor.textVersion == version
        }
        check("book mismatch is rejected") {
            rejects(.bookMismatch) { try validate(valid, bookID: 43) }
        }
        check("Unicode equivalent work key with different bytes is rejected") {
            let source = anchor(locator: .init(backend: .otzaria, workKey: "e\u{0301}", position: .legacyLine(0)))
            return rejects(.locatorMismatch) {
                try validate(source, locator: .init(backend: .otzaria, workKey: "\u{00E9}", position: .legacyLine(0)))
            }
        }
        check("locator ordinal mismatch is rejected") {
            rejects(.locatorMismatch) {
                try validate(valid, locator: .init(backend: .otzaria, workKey: valid.locator.workKey, position: .legacyLine(1)))
            }
        }
        check("wrong current backend is rejected") {
            rejects(.locatorMismatch) {
                try validate(valid, locator: .init(backend: .sefariaEmbedded, workKey: valid.locator.workKey, position: .legacyLine(0)))
            }
        }
        check("wrong anchor backend is rejected") {
            rejects(.invalidAnchor) {
                try validate(anchor(locator: .init(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1"))))
            }
        }
        check("schema version mismatch is rejected") {
            rejects(.invalidAnchor) { try validate(anchor(schema: 2)) }
        }
        check("global line identity must be positive") {
            rejects(.invalidAnchor) { try validate(anchor(lineID: 0)) }
        }
        check("unknown unit mode is rejected") {
            rejects(.invalidAnchor) { try validate(anchor(unitMode: "unrecognized")) }
        }
        check("noncanonical source hash is rejected") {
            rejects(.invalidAnchor) { try validate(anchor(lineHash: String(repeating: "A", count: 64))) }
        }
        check("incomplete corpus identity is rejected") {
            let corpus = OtzariaReaderSourceAnchor.Corpus(repository: "", profileID: "p",
                profileVersion: 1, releaseID: 1, releaseTag: "v1",
                archiveSHA256: String(repeating: "a", count: 64))
            return rejects(.invalidAnchor) { try validate(anchor(corpus: corpus)) }
        }
        check("negative selection start is rejected") {
            rejects(.invalidSelection) { try validate(valid, range: NSRange(location: -1, length: 1)) }
        }
        check("negative selection length is rejected") {
            rejects(.invalidSelection) { try validate(valid, range: NSRange(location: 0, length: -1)) }
        }
        check("NSNotFound is rejected") {
            rejects(.invalidSelection) { try validate(valid, range: NSRange(location: NSNotFound, length: 0)) }
        }
        check("overflowing selection end is rejected before addition") {
            rejects(.invalidSelection) { try validate(valid, range: NSRange(location: 1, length: Int.max)) }
        }
        check("selection start after content is rejected") {
            rejects(.invalidSelection) { try validate(valid, range: NSRange(location: text.utf16.count + 1, length: 0)) }
        }
        check("selection end after content is rejected") {
            rejects(.invalidSelection) { try validate(valid, range: NSRange(location: 1, length: text.utf16.count)) }
        }
        let emojiText = "A🌍B"
        let emoji = anchor(text: emojiText)
        check("whole emoji uses exact UTF16 offsets and quote hash") {
            let selection = try validate(emoji, text: emojiText, range: NSRange(location: 1, length: 2)).selection
            return selection?.startUTF16 == 1 && selection?.endUTF16 == 3
                && selection?.quoteSHA256 == OtzariaReaderSourceAnchor.fingerprint("🌍")
        }
        check("selection start inside surrogate pair is rejected") {
            rejects(.invalidSelection) { try validate(emoji, text: emojiText, range: NSRange(location: 2, length: 1)) }
        }
        check("selection end inside surrogate pair is rejected") {
            rejects(.invalidSelection) { try validate(emoji, text: emojiText, range: NSRange(location: 1, length: 1)) }
        }
        check("empty selection inside surrogate pair is rejected") {
            rejects(.invalidSelection) { try validate(emoji, text: emojiText, range: NSRange(location: 2, length: 0)) }
        }
        check("combining mark can be selected without normalization") {
            let decomposed = "e\u{0301}"
            let selection = try validate(anchor(text: decomposed), text: decomposed,
                range: NSRange(location: 1, length: 1)).selection
            return selection?.quoteSHA256 == OtzariaReaderSourceAnchor.fingerprint("\u{0301}")
        }
        check("empty content and cursor remain an exact local DTO") {
            let selection = try validate(anchor(text: ""), text: "", range: NSRange(location: 0, length: 0)).selection
            return selection?.endUTF16 == 0
                && selection?.quoteSHA256 == OtzariaReaderSourceAnchor.fingerprint("")
        }
        // One shared 10 MB string checks the actual existing wire offset limit.
        // It does not write a file or create a transfer capability.
        let longText = String(repeating: "x", count: 10_000_001)
        let longAnchor = anchor(text: longText)
        check("exact maximum offset is accepted") {
            let selection = try validate(longAnchor, text: longText,
                range: NSRange(location: 10_000_000, length: 0)).selection
            return selection?.endUTF16 == 10_000_000
        }
        check("content-valid offset beyond contract limit is rejected") {
            rejects(.invalidSelection) {
                try validate(longAnchor, text: longText, range: NSRange(location: 10_000_000, length: 1))
            }
        }
        check("decoded anchor validates data only, never a live witness") {
            let data = try JSONEncoder().encode(valid)
            let decoded = try JSONDecoder().decode(OtzariaReaderSourceAnchor.self, from: data)
            return try validate(decoded).anchor == valid
        }

        print("SUMMARY passed=\(passed) failed=\(failed)")
        if failed != 0 { exit(1) }
    }
}
