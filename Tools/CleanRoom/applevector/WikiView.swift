#if targetEnvironment(simulator) || os(macOS)
import Foundation

struct WikiShelf: Sendable {
    static let pin = "b9d098b70b8f021979d9d77263a02a73bb6cde4eb748c56cc6290e1749ed097d"
    let reader: WikiReader
    private let terms: [[String]]

    static func enabled(_ env: [String: String]) -> Bool {
        env["MAKTABAH_INTERNAL_WIKI_SHA256"] == pin
    }

    init(directory: URL, expected: String) throws {
        guard expected == Self.pin, directory.isFileURL else { throw WikiReader.Failure.invalidDigest }
        let folder = directory.appendingPathComponent("wiki-navigation12", isDirectory: true)
        let url = folder.appendingPathComponent("reader.json")
        for item in [directory, folder, url] {
            let flags = try item.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey])
            guard flags.isSymbolicLink == false, item == url ? flags.isRegularFile == true : flags.isDirectory == true
            else { throw WikiReader.Failure.invalidSnapshot }
        }
        let snapshot = try WikiReader(file: url, expectedSHA256: expected)
        reader = snapshot
        terms = snapshot.pages.map { page in
            ([page.title] + page.paragraphs.map(\.text) +
                page.citations.flatMap { [$0.ref] + $0.labels }).map(Self.fold)
        }
    }

    private static func fold(_ text: String) -> String {
        let scalars = text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !(0x591...0x5c7).contains($0.value) || $0.properties.generalCategory != .nonspacingMark
        }
        return String(scalars).lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    func pages(matching query: String) -> [WikiReader.Page] {
        let key = Self.fold(query)
        if key.isEmpty { return reader.pages }
        return reader.pages.indices.compactMap { i in
            terms[i].contains { $0.contains(key) } ? reader.pages[i] : nil
        }
    }
}
#endif

#if targetEnvironment(simulator) && os(iOS)
import SwiftUI

private enum WikiDestination: Hashable {
    case page(WikiReader.Address)
    case verse(WikiReader.Address, String)
}

struct WikiView: View {
    @State private var shelf: WikiShelf?
    @State private var unavailable = false
    @State private var query = ""

    var body: some View {
        Group {
            if let shelf {
                let rows = shelf.pages(matching: query)
                List {
                    if rows.isEmpty { Text("אין תוצאות") }
                    ForEach(rows, id: \.address) { page in
                        NavigationLink(value: WikiDestination.page(page.address)) {
                            Text(verbatim: page.title)
                        }
                    }
                }
                .searchable(text: $query, prompt: "חיפוש במדרשים")
                .navigationDestination(for: WikiDestination.self) { route in
                    switch route {
                    case .page(let address):
                        if let page = shelf.reader.page(address) {
                            WikiPageView(page: page)
                        } else {
                            Text("הדף אינו זמין")
                        }
                    case .verse(let address, let ref):
                        if let verse = shelf.reader.verse(address, ref: ref) {
                            WikiVerseView(verse: verse, pages: shelf.reader.referringPages(address, ref: ref))
                        } else {
                            Text("הפסוק אינו זמין")
                        }
                    }
                }
            } else if unavailable {
                Text("המדרשים אינם זמינים")
            } else {
                ProgressView()
            }
        }
        .navigationTitle("מדרשי רבה")
        .task {
            guard shelf == nil else { return }
            let env = ProcessInfo.processInfo.environment
            guard ResourceSearchModel.isEnabled, WikiShelf.enabled(env),
                  let pin = env["MAKTABAH_INTERNAL_WIKI_SHA256"] else { unavailable = true; return }
            do {
                let folder = URL.documentsDirectory.appendingPathComponent("MaktabahInternal", isDirectory: true)
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try WikiShelf(directory: folder, expected: pin)
                }.value
                if !Task.isCancelled { shelf = loaded }
            } catch {
                if !Task.isCancelled { unavailable = true }
            }
        }
    }
}

private struct WikiPageView: View {
    let page: WikiReader.Page
    var body: some View {
        List {
            ForEach(page.paragraphs, id: \.ref) { item in
                Text(verbatim: item.text).textSelection(.enabled)
            }
            if !page.citations.isEmpty {
                Section("פסוקים בדף") {
                    ForEach(page.citations, id: \.ref) { cite in
                        NavigationLink(value: WikiDestination.verse(cite.address, cite.ref)) {
                            Text(verbatim: cite.labels.joined(separator: " · "))
                        }
                    }
                }
            }
            Section("ייחוס") {
                Text(verbatim: page.attribution).textSelection(.enabled)
                Text(verbatim: page.source).textSelection(.enabled)
            }
        }
        .navigationTitle(page.title)
    }
}

private struct WikiVerseView: View {
    let verse: WikiReader.Verse
    let pages: [WikiReader.Page]
    var body: some View {
        List {
            Text(verbatim: verse.text).textSelection(.enabled)
            Section("מדרשים") {
                ForEach(pages, id: \.address) { page in
                    NavigationLink(value: WikiDestination.page(page.address)) {
                        Text(verbatim: page.title)
                    }
                }
            }
            Section("ייחוס") {
                Text(verbatim: verse.attribution).textSelection(.enabled)
                Text(verbatim: verse.license)
                Text(verbatim: verse.source).textSelection(.enabled)
            }
        }
        .navigationTitle(verse.ref)
    }
}
#endif
