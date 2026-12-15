"""Compile the original note-admission block with Swift and minimal host doubles."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
models = (root / "Source/LibraryBackend/LibraryBackendModels.swift").read_text()
adapter = (root / "Source/Otzaria/Reading/MaktabahTorahInspectorAdapter.swift").read_text()
start = adapter.index("            let hasMatchingLocator: Bool", adapter.index("return candidateAnnotations.compactMap"))
end = adapter.index("            return TorahInspectorNote(", start)
source = models[:models.index("/// A canonical reader destination")] + r"""
struct Selection {
    let canonicalRef = "Genesis 1"
    let preferredSegmentRef: String? = "Genesis 1:2"
}
struct Note {
    let bkId: Int
    let range = NSRange(location: 10, length: 2)
    let rangeDiacritics = NSRange(location: 20, length: 2)
    let note: String? = "Text"
}
struct Book { let id = 7 }
struct Reader { let currentBook: Book? = Book() }
enum Filter {
    static func reference(for locator: TextLocator) -> String { locator.position.description }
    static func admit(_ annLoc: TextLocator?, _ selectedLocator: TextLocator,
                      inside: Bool, range selectedRange: NSRange?, book: Int) -> String? {
        let selection = Selection()
        let viewModel = Reader()
        let annotation = Note(bkId: book)
        func contains(_ locator: TextLocator, in selection: Selection) -> Bool { inside }
""" + adapter[start:end] + r"""
        return noteBody
    }
}
let key = "caf\u{e9}"
let variant = "cafe\u{301}"
precondition(key == variant && !key.utf8.elementsEqual(variant.utf8))
let target = TextLocator(backend: .sefaria, workKey: key, position: .canonicalRef("Genesis 1:1"))
var failures = 0, cases = 0
@MainActor func check(_ name: String, _ result: Bool, _ expected: Bool) {
    cases += 1
    if result != expected { failures += 1; print("FAIL", name) }
}
for (work, backend, same) in [(key, BackendID.sefaria, true), (variant, .sefaria, false),
                              ("other", .sefaria, false), (key, .sefariaEmbedded, false)] {
    for (ref, inside, range) in [("Genesis 1:1", false, 0), ("Genesis 1:2", false, 0),
                                  ("Genesis 1", false, 0), ("Else", true, 0),
                                  ("Else", false, 10), ("Else", false, 20), ("Else", false, 0)] {
        let candidate = TextLocator(backend: backend, workKey: work, position: .canonicalRef(ref))
        let result = Filter.admit(candidate, target, inside: inside,
                                  range: range == 0 ? nil : NSRange(location: range, length: 1), book: 7)
        check("\(Array(work.utf8)) \(backend) \(ref) \(inside) \(range)", result != nil,
              same && (ref != "Else" || inside || range > 0))
    }
}
for book in [7, 8] {
    let result = Filter.admit(nil, target, inside: false, range: NSRange(location: 10, length: 1), book: book)
    check("legacy \(book)", result != nil, book == 7)
}
print("\(cases - failures)/\(cases) passed")
if failures > 0 { exit(1) }
"""
with tempfile.TemporaryDirectory() as directory:
    swift = Path(directory) / "main.swift"
    swift.write_text(source)
    binary = Path(directory) / "check"
    subprocess.run(["swiftc", "-swift-version", "6", str(swift), "-o", str(binary)], check=True)
    raise SystemExit(subprocess.run([str(binary)]).returncode)
