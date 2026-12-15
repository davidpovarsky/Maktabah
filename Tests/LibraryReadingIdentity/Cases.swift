import Foundation

@main
struct LibraryReadingIdentityCases {
    static func main() {
        var failed = [String]()
        var total = 0

        func check(_ condition: Bool, _ label: String) {
            total += 1
            if !condition { failed.append(label) }
        }

        for backend in BackendID.allCases {
            let other: BackendID = backend == .otzaria ? .sefariaEmbedded : .otzaria
            for (key, alias) in [("ספר/\u{FB2A}", "ספר/\u{05E9}\u{05C1}"),
                                 ("books/Caf\u{E9}", "books/Cafe\u{301}")] {
                precondition(key == alias && !key.utf8.elementsEqual(alias.utf8))
                let root = TextLocator(backend: backend, workKey: key,
                                       position: backend == .otzaria ? .legacyLine(0) : .canonicalRef(alias))
                let toc = ReaderTOCStructureSelection(backend: backend, workKey: key, structureID: "chapters")
                let segment: TextPosition = backend == .otzaria ? .legacyLine(12) : .canonicalRef(key + " 1:2")
                let label = "\(backend.rawValue)/\(key)"
                check(LibraryReadingUnitPolicy.isWorkRoot(root), label + "/canonical-root")
                for (source, candidate, allowed, name) in [(backend, key, true, "exact"),
                                                         (backend, alias, false, "canonical-alias"),
                                                         (backend, "other", false, "foreign-work"),
                                                         (other, key, false, "foreign-provider")] {
                    let recent = TextLocator(backend: source, workKey: candidate, position: segment)
                    let restored = LibraryReadingUnitPolicy.preferringRecent(root, recentLocator: recent)
                    check(restored.persistenceKey.utf8.elementsEqual((allowed ? recent : root).persistenceKey.utf8),
                          label + "/history/" + name)
                    check(toc.normalized(for: recent) == (allowed ? toc : nil), label + "/toc/" + name)
                }
                check(toc.normalized(for: nil) == nil, label + "/missing")
                check(LibraryReadingUnitPolicy.preferringRecent(root, recentLocator: nil) == root,
                      label + "/missing-history")
                let current = TextLocator(backend: backend, workKey: key, position: segment)
                check(LibraryReadingUnitPolicy.preferringRecent(current, recentLocator: root) == current,
                      label + "/explicit-destination")
            }
        }
        print("passed \(total - failed.count)/\(total)")
        for label in failed { print("failed \(label)") }
        exit(failed.isEmpty ? 0 : 1)
    }
}
