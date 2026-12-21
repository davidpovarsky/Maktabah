#if targetEnvironment(simulator) || os(macOS)
import Foundation
import CryptoKit

/// A read-only internal snapshot. Use an independently pinned digest at mount time.
public struct WikiReader: Sendable {
    public enum Failure: Error { case invalidDigest, invalidSnapshot }

    public struct Address: Hashable, Sendable {
        public let work, edition, sha256: String

        public init(work: String, edition: String, sha256: String) {
            self.work = work
            self.edition = edition
            self.sha256 = sha256
        }
    }

    public struct Paragraph: Decodable, Sendable {
        public let ref, text: String
    }

    public struct Citation: Decodable, Sendable {
        public let work, edition, sha256, ref, source_scope: String
        public let labels: [String]
        public var address: Address { Address(work: work, edition: edition, sha256: sha256) }
    }

    public struct Page: Decodable, Sendable {
        public let work, edition, sha256, title, attribution, license, rights, source, revision: String
        public let paragraphs: [Paragraph]
        public let citations: [Citation]
        public var address: Address { Address(work: work, edition: edition, sha256: sha256) }
    }

    public struct Verse: Decodable, Sendable {
        public let work, edition, sha256, attribution, license, source, revision, ref, text: String
        public var address: Address { Address(work: work, edition: edition, sha256: sha256) }
    }

    private struct Snapshot: Decodable {
        let navigation, corpus, scope: String
        let pages: [Page]
        let verses: [Verse]
    }

    private struct Key: Hashable {
        let address: Address
        let ref: String
    }

    public let pages: [Page]
    private let byPage: [Address: Int]
    private let byVerse: [Key: Verse]
    private let reverse: [Key: [Int]]

    public init(file: URL, expectedSHA256: String) throws {
        guard file.isFileURL else { throw Failure.invalidSnapshot }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let limit = 8 * 1024 * 1024
        guard let bytes = try handle.read(upToCount: limit + 1), bytes.count <= limit,
              SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == expectedSHA256
        else { throw Failure.invalidDigest }
        let doc = try JSONDecoder().decode(Snapshot.self, from: bytes)
        guard doc.scope == "INTERNAL_ONLY",
              doc.navigation == "4c8a433b1d5f8e4d87df134fb10b40ebe098783e2bc8fbbd5f2abc9e9a683836",
              doc.corpus == "bd30d0812bf4cad9ca14fa2274cc094eac735c32a2fc0e9378da7657a621254b",
              doc.pages.count == 1453, doc.verses.count == 833
        else { throw Failure.invalidSnapshot }
        var pageIndex = [Address: Int]()
        var verseIndex = [Key: Verse]()
        var backlinks = [Key: [Int]]()
        for verse in doc.verses {
            let key = Key(address: verse.address, ref: verse.ref)
            guard !verse.text.isEmpty, !verse.attribution.isEmpty, !verse.license.isEmpty,
                  verse.work.hasPrefix("sefaria:"), verse.edition.hasPrefix(verse.work + ":"),
                  verseIndex.updateValue(verse, forKey: key) == nil else { throw Failure.invalidSnapshot }
        }
        for (id, page) in doc.pages.enumerated() {
            guard page.work.hasPrefix("he-wiki:"), page.edition.hasPrefix(page.work + ":"),
                  !page.attribution.isEmpty, page.license == "CC-BY-SA",
                  page.rights == "https://creativecommons.org/licenses/by-sa/4.0/",
                  page.source.hasPrefix("https://he.wikisource.org/w/index.php?oldid="),
                  !page.paragraphs.isEmpty, page.paragraphs.allSatisfy({ !$0.text.isEmpty }),
                  Set(page.paragraphs.map(\.ref)).count == page.paragraphs.count,
                  pageIndex.updateValue(id, forKey: page.address) == nil else { throw Failure.invalidSnapshot }
            var seen = Set<Key>()
            for cite in page.citations {
                let key = Key(address: cite.address, ref: cite.ref)
                guard cite.source_scope == "page", !cite.labels.isEmpty,
                      verseIndex[key] != nil, seen.insert(key).inserted else { throw Failure.invalidSnapshot }
                backlinks[key, default: []].append(id)
            }
        }
        guard backlinks.count == verseIndex.count, backlinks.values.reduce(0, { $0 + $1.count }) == 986
        else { throw Failure.invalidSnapshot }
        self.pages = doc.pages
        self.byPage = pageIndex
        self.byVerse = verseIndex
        self.reverse = backlinks
    }

    /// Citations remain attached to the page even when opened at a particular paragraph.
    public func page(_ address: Address, containing paragraph: String? = nil) -> Page? {
        guard let id = byPage[address] else { return nil }
        let page = pages[id]
        if let paragraph, !page.paragraphs.contains(where: { $0.ref == paragraph }) { return nil }
        return page
    }

    public func verse(_ address: Address, ref: String) -> Verse? {
        byVerse[Key(address: address, ref: ref)]
    }

    public func referringPages(_ address: Address, ref: String) -> [Page] {
        (reverse[Key(address: address, ref: ref)] ?? []).map { pages[$0] }
    }
}
#endif
