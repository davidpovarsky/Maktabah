#!/usr/bin/env python3
"""Full original annotation resolver and value models, with explicit memory ports.

No source member is extracted or rewritten. Repository and cross-backend identity
inputs are in-memory boundaries; title metadata endpoints are fail-fast unused
ports. This does not execute a database, original backend diagnostic, Reader UI,
SDK, persistence or an application. Literal source intervals and UTF16 excerpts
are the projection oracle; no fixture normalization/mapping algorithm exists.
"""
import argparse
import datetime
import hashlib
import json
import pathlib
import platform
import subprocess
import sys
import time

PRODUCT = "Source/LibraryBackend/Annotations/Annotation+LibraryResolution.swift"
COMPILED = [PRODUCT, "Source/Features/Annotations/Models/Annotation.swift",
            "Source/LibraryBackend/LibraryBackendModels.swift"]
REFERENCES = ["Source/Features/Reader/ViewModel/Extensions/Reader+Annotation.swift",
              "Source/LibraryBackend/SharedTorahDataDiagnosticRunner.swift",
              "Source/LibraryBackend/LegacyIdentityRegistry.swift"]
RUNNER = "Tests/HQ/annotations/AnnotationNormalizedRangeControls.py"

# name, needle, original text, literal original UTF16 location/length, literal
# original excerpt. None denotes the original NSNotFound/zero-length contract.
RANGES = [
    ("ascii", "b", "abc", 1, 1, "b"),
    ("ascii_case", "B", "aBc", 1, 1, "B"),
    ("ascii_word", "WORLD", "hello World", 6, 5, "World"),
    ("first_occurrence", "x", "x x", 0, 1, "x"),
    ("not_found", "q", "abc", None, 0, None),
    ("empty_needle", "", "abc", None, 0, None),
    ("empty_text", "x", "", None, 0, None),
    ("removed_needle", "\u05b0\u202a", "abc", None, 0, None),
    ("removed_text", "a", "\u05b0\u202a", None, 0, None),
    ("hebrew_phrase", "ברא", "בראשית ברא", 0, 3, "ברא"),
    ("hebrew_internal_mark", "אב", "אָב", 0, 3, "אָב"),
    ("hebrew_leading_mark", "אב", "\u05b0אב", 1, 2, "אב"),
    ("hebrew_trailing_marks", "א", "א\u05b0\u05b8", 0, 3, "א\u05b0\u05b8"),
    ("arabic_marks", "كتب", "كَتَبَ", 0, 6, "كَتَبَ"),
    ("interior_and_trailing_marks", "ab", "a\u0301b\u0300 c", 0, 4, "a\u0301b\u0300"),
    ("directional_leading_and_trailing", "x", "\u202aX\u202c y", 1, 2, "X\u202c"),
    ("directional_internal_and_trailing", "ab", "a\u2066b\u2069 c", 0, 4, "a\u2066b\u2069"),
    ("original_directional_set", "a", "\u202a\u202b\u202c\u202d\u202eA\u2066\u2067\u2068\u2069", 5, 5, "A\u2066\u2067\u2068\u2069"),
    ("lrm_in_original_span", "a\u200eb", "a\u200eb", 0, 3, "a\u200eb"),
    ("joiner_in_original_span", "a\u200db", "a\u200db", 0, 3, "a\u200db"),
    ("expansion_before_tail", "x", "İ X", 2, 1, "X"),
    ("expansion_before_interior", "a", "İ a b", 2, 1, "a"),
    ("expansion_whole_scalar", "İ", "İ X", 0, 1, "İ"),
    ("expansion_only_scalar", "İ", "İ", 0, 1, "İ"),
    ("expansion_adjacent", "x", "İX", 1, 1, "X"),
    ("two_expansions_before_match", "x", "İİX", 2, 1, "X"),
    ("two_expansions_in_match", "İİ", "İİX", 0, 2, "İİ"),
    ("expansion_after_match", "a", "A İ", 0, 1, "A"),
    ("expansion_inside_match", "A İ", "a İ x", 0, 3, "a İ"),
    ("expansion_full_span", "İ X", "İ X", 0, 3, "İ X"),
    ("expansion_removed_mark_span", "İ", "İ\u0301 X", 0, 2, "İ\u0301"),
    ("expansion_removed_control_span", "İ", "İ\u2069 X", 0, 2, "İ\u2069"),
    ("expansion_leading_control", "x", "\u202aİ X", 3, 1, "X"),
    ("expansion_final_removed_span", "x", "İ X\u05b0\u202c", 2, 3, "X\u05b0\u202c"),
    ("expansion_first_occurrence", "x", "İx x", 1, 1, "x"),
    ("expansion_space", " ", "İ x", 1, 1, " "),
    ("non_bmp_before_expansion", "x", "😀İ X", 4, 1, "X"),
    ("non_bmp_match_after_expansion", "😀", "İ 😀 X", 2, 2, "😀"),
    ("non_bmp_after_match", "x", "İ X😀", 2, 1, "X"),
    ("non_bmp_in_expanded_span", "İ😀", "İ😀 X", 0, 3, "İ😀"),
    ("non_bmp_case", "𐐨", "𐐀X", 0, 2, "𐐀"),
    ("non_bmp_case_after_expansion", "𐐨", "İ𐐀 X", 1, 2, "𐐀"),
    ("contextual_final_sigma", "οσ", "ΟΣ", 0, 2, "ΟΣ"),
    ("contextual_sigma_mismatch", "ος", "ΟΣ", None, 0, None),
    ("contextual_nonfinal_sigma", "οσ", "ΟΣΑ", 0, 2, "ΟΣ"),
    ("contextual_sigma_after_expansion", "οσ", "İ ΟΣ", 2, 2, "ΟΣ"),
    ("contextual_sigma_before_expansion", "οσ", "ΟΣ İ", 0, 2, "ΟΣ"),
    ("contextual_sigma_removed_mark", "οσ", "Ο\u0301Σ", 0, 3, "Ο\u0301Σ"),
    ("contextual_sigma_expansion_and_mark", "οσ", "İ Ο\u0301Σ", 2, 3, "Ο\u0301Σ"),
    ("non_bmp_ordinary", "😀", "A😀 B", 1, 2, "😀"),
    ("precomposed_case", "É", "é", 0, 1, "é"),
    ("precomposed_mark_policy", "e", "é", None, 0, None),
]
RESOLVER_NAMES = [
    "nil_locator.exact_values", "nil_locator.only_exact_read", "nil_locator.no_identity_reads",
    "empty_text.exact_values", "empty_text.only_exact_read", "empty_text.no_identity_reads",
    "expanded.values_and_order", "expanded.repository_reads", "expanded.identity_reads",
    "filters.values", "filters.repository_reads", "filters.identity_guard_order",
    "exact_match.values", "exact_match.repository_reads", "exact_match.identity_reads",
    "exact_read_error.values", "exact_read_error.repository_reads",
    "book_read_error.original_sorted_values", "book_read_error.repository_reads",
    "tied_ranges.values_and_id_order", "tied_ranges.repository_reads",
    "first_normalized_match.values", "first_normalized_match.original_excerpt", "first_normalized_match.repository_reads",
    "default_repository.values", "default_repository.reads",
]
PRODUCT_NAMES = ["range." + c[0] for c in RANGES] + ["range.partial_expansion", "range.partial_expansion_non_bmp"] + RESOLVER_NAMES
SETUP_NAMES = ["foundation.expanded_lowercase", "foundation.contextual_lowercase",
               "foundation.partial_reference", "foundation.partial_non_bmp_reference"]

PORTS = r'''
import Foundation

enum ReadRefusal: Error { case exact, book }

// These are inputs at the original read API boundary, not a repository/store
// implementation. Each invocation and its actual arguments are recorded.
final class AnnotationRepository: @unchecked Sendable {
    static let shared = AnnotationRepository()
    var exact: Result<[Annotation], ReadRefusal> = .success([])
    var book: Result<[Annotation], ReadRefusal> = .success([])
    var requests: [String] = []
    func configure(_ exact: Result<[Annotation], ReadRefusal>, _ book: Result<[Annotation], ReadRefusal>) {
        self.exact = exact; self.book = book; requests = []
    }
    func getAnnotations(bkId: Int, contentId: Int) throws -> [Annotation] {
        requests.append("exact:\(bkId):\(contentId)")
        return try exact.get()
    }
    func getAnnotations(bkId: Int) throws -> [Annotation] {
        requests.append("book:\(bkId)")
        return try book.get()
    }
}

// Explicit configured equivalence response. No canonical-ID registry or
// backend metadata implementation is substituted and then claimed tested.
final class CrossBackendBookIdentityIndex: @unchecked Sendable {
    static let shared = CrossBackendBookIdentityIndex()
    var admittedPairs: Set<String> = []
    var requests: [String] = []
    func configure(_ pairs: [String]) { admittedPairs = Set(pairs); requests = [] }
    func areEquivalent(_ lhs: TextLocator, _ rhs: TextLocator) -> Bool {
        let key = lhs.persistenceKey + " -> " + rhs.persistenceKey
        requests.append(key)
        return admittedPairs.contains(key)
    }
}

// The unchanged original function accepts this optional type but does not use
// it. The following title-only dependencies are unexecuted, fail-fast ports.
final class AnnotationManager {}
final class LegacyIdentityRegistry: @unchecked Sendable {
    static let shared = LegacyIdentityRegistry()
    func locator(for id: Int) -> TextLocator? { fatalError("Unused title metadata locator port") }
    func title(for locator: TextLocator) -> String? { fatalError("Unused title metadata title port") }
}
struct MetadataBook { let book: String }
final class LibraryDataManager: @unchecked Sendable {
    static let shared = LibraryDataManager()
    func getBook(_ ids: [Int]) -> [MetadataBook] { fatalError("Unused title metadata book port") }
}
'''

DRIVER = r'''
import Foundation

struct Check: Codable {
    let name: String
    let passed: Bool
    let expectedJSON: String
    let actualJSON: String
}
struct RangeObservation: Codable, Equatable {
    let location: Int
    let length: Int
    let selectedUTF16: [UInt16]?
    let valid: Bool
}
struct AnnotationSnapshot: Codable, Equatable {
    let id: Int64?
    let book: Int
    let content: Int
    let range: [Int]
    let diacritics: [Int]
    let color: [UInt16]
    let mode: Int
    let note: [UInt16]?
    let created: Int64
    let context: [UInt16]
    let page: Int
    let part: Int
    let pageLabel: [UInt16]?
    let partLabel: [UInt16]?
    let tags: [[UInt16]]
    let cloudID: [UInt16]?
    let modified: Int64?
    let locator: [UInt16]?
    init(_ a: Annotation) {
        id = a.id; book = a.bkId; content = a.contentId
        range = [a.range.location, a.range.length]
        diacritics = [a.rangeDiacritics.location, a.rangeDiacritics.length]
        color = Array(a.colorHex.utf16); mode = a.type.rawValue
        note = a.note.map { Array($0.utf16) }; created = a.createdAt
        context = Array(a.context.utf16); page = a.page; part = a.part
        pageLabel = a.pageArb.map { Array($0.utf16) }; partLabel = a.partArb.map { Array($0.utf16) }
        tags = a.tags.map { Array($0.utf16) }; cloudID = a.ckRecordId.map { Array($0.utf16) }
        modified = a.lastModified; locator = a.backendLocator.map { Array($0.persistenceKey.utf16) }
    }
}
struct Evidence: Codable {
    var product: [Check] = []
    var qualification: [Check] = []
    var foundationReferences: [String: [Int]] = [:]
}

@main struct Controls {
    static func encoded<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return String(data: try! encoder.encode(value), encoding: .utf8)!
    }
    static func check<T: Equatable & Encodable>(_ name: String, _ actual: T, _ expected: T, _ rows: inout [Check]) {
        rows.append(Check(name: name, passed: actual == expected,
                          expectedJSON: encoded(expected), actualJSON: encoded(actual)))
    }
    static func observed(_ range: NSRange, _ source: String) -> RangeObservation {
        let text = source as NSString
        if range.location == NSNotFound {
            return .init(location: range.location, length: range.length, selectedUTF16: nil, valid: range.length == 0)
        }
        guard range.location >= 0, range.length >= 0,
              range.location <= text.length, range.length <= text.length - range.location else {
            return .init(location: range.location, length: range.length, selectedUTF16: nil, valid: false)
        }
        return .init(location: range.location, length: range.length,
                     selectedUTF16: Array(text.substring(with: range).utf16), valid: true)
    }
    static func rangeCase(_ name: String, _ needle: String, _ source: String,
                          _ location: Int, _ length: Int, _ literalExcerpt: String?, _ e: inout Evidence) {
        let result = CrossBackendAnnotationResolver.normalizedRange(of: needle, in: source)
        let expected = RangeObservation(location: location, length: length,
                                        selectedUTF16: literalExcerpt.map { Array($0.utf16) }, valid: true)
        check("range." + name, observed(result, source), expected, &e.product)
    }
    static func annotation(_ id: Int64?, _ context: String, _ locator: TextLocator?) -> Annotation {
        Annotation(id: id, bkId: 41, contentId: 7, range: .init(location: 70, length: 3),
                   rangeDiacritics: .init(location: 80, length: 4), colorHex: "#05acff", type: .underline,
                   note: "retained note / טיוטה 📝", createdAt: 1234, context: context, page: 2, part: 1,
                   pageArb: "II", partArb: "I", tags: ["kept", "תָּג"], ckRecordId: "stable-record-\(id ?? -1)",
                   lastModified: 4567, backendLocator: locator)
    }
    static func projected(_ a: Annotation, _ location: Int, _ length: Int) -> Annotation {
        var expected = a
        // Independent literal original interval supplied by each fixture.
        expected.range = NSRange(location: location, length: length)
        expected.rangeDiacritics = NSRange(location: location, length: length)
        return expected
    }
    static func snapshots(_ rows: [Annotation]) -> [AnnotationSnapshot] { rows.map(AnnotationSnapshot.init) }

    static func main() {
        var e = Evidence()
        check("foundation.expanded_lowercase", Array("\u{130}".lowercased().utf16), [UInt16(105), 775], &e.qualification)
        check("foundation.contextual_lowercase", Array("ΟΣ".lowercased().utf16), [UInt16(959), 963], &e.qualification)
        // __LITERAL_RANGE_CASES__

        // Foundation is the preserved search policy. The reference haystacks,
        // search-range alternatives and projected source intervals are literal.
        // If this Foundation declines a partial expansion, the product must
        // also decline it; no partial-match acceptance is then claimed.
        let partial = ("i\u{307}x" as NSString).range(of: "i")
        let partialPair = [partial.location, partial.length]
        e.foundationReferences["partial_expansion"] = partialPair
        let partialKnown = partialPair == [0, 1] || partialPair == [0, 2] || partialPair == [NSNotFound, 0]
        check("foundation.partial_reference", partialKnown, true, &e.qualification)
        if partialPair == [0, 1] || partialPair == [0, 2] {
            rangeCase("partial_expansion", "i", "İX", 0, 1, "İ", &e)
        } else {
            rangeCase("partial_expansion", "i", "İX", NSNotFound, 0, nil, &e)
        }
        let partialNonBMP = ("😀i\u{307}x" as NSString).range(of: "i")
        let partialNonBMPPair = [partialNonBMP.location, partialNonBMP.length]
        e.foundationReferences["partial_expansion_non_bmp"] = partialNonBMPPair
        let partialNonBMPKnown = partialNonBMPPair == [2, 1] || partialNonBMPPair == [2, 2] || partialNonBMPPair == [NSNotFound, 0]
        check("foundation.partial_non_bmp_reference", partialNonBMPKnown, true, &e.qualification)
        if partialNonBMPPair == [2, 1] || partialNonBMPPair == [2, 2] {
            rangeCase("partial_expansion_non_bmp", "i", "😀İX", 2, 1, "İ", &e)
        } else {
            rangeCase("partial_expansion_non_bmp", "i", "😀İX", NSNotFound, 0, nil, &e)
        }

        let destination = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(2))
        let foreign = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:1"))
        let unrelated = TextLocator(backend: .sefaria, workKey: "Exodus", position: .canonicalRef("Exodus 1:1"))
        let pair = "sefaria|Genesis|ref:Genesis 1:1 -> otzaria|book:1|line:2"
        let unrelatedPair = "sefaria|Exodus|ref:Exodus 1:1 -> otzaria|book:1|line:2"
        let reads = ["exact:41:9", "book:41"]
        let repository = AnnotationRepository()
        let identity = CrossBackendBookIdentityIndex.shared
        func resolve(_ text: String, locator: TextLocator? = TextLocator(backend: .otzaria, workKey: "book:1", position: .legacyLine(2))) -> [Annotation] {
            CrossBackendAnnotationResolver.annotations(forBookID: 41, contentID: 9,
                text: text, locator: locator, repository: repository)
        }
        var retained = annotation(5, "prior exact context", destination)
        retained.range = .init(location: 1, length: 1)
        retained.rangeDiacritics = .init(location: 50, length: 2)
        let unsaved = annotation(nil, "original exact row", nil)

        repository.configure(.success([retained, unsaved]), .success([])); identity.configure([pair])
        check("nil_locator.exact_values", snapshots(resolve("İ X", locator: nil)), snapshots([retained, unsaved]), &e.product)
        check("nil_locator.only_exact_read", repository.requests, ["exact:41:9"], &e.product)
        check("nil_locator.no_identity_reads", identity.requests, [], &e.product)

        repository.configure(.success([retained, unsaved]), .success([])); identity.configure([pair])
        check("empty_text.exact_values", snapshots(resolve("")), snapshots([retained, unsaved]), &e.product)
        check("empty_text.only_exact_read", repository.requests, ["exact:41:9"], &e.product)
        check("empty_text.no_identity_reads", identity.requests, [], &e.product)

        let x = annotation(10, "x", foreign)
        let whole = annotation(20, "İ x", foreign)
        repository.configure(.success([retained]), .success([whole, x, retained])); identity.configure([pair])
        check("expanded.values_and_order", snapshots(resolve("İ X")),
              snapshots([projected(whole, 0, 3), retained, projected(x, 2, 1)]), &e.product)
        check("expanded.repository_reads", repository.requests, reads, &e.product)
        check("expanded.identity_reads", identity.requests, [pair, pair], &e.product)

        let rejected = [annotation(nil, "x", foreign), annotation(21, "x", nil),
                        annotation(22, "x", unrelated), annotation(23, "", foreign),
                        annotation(24, "absent", foreign), annotation(25, "\u{5b0}", foreign), x, retained]
        repository.configure(.success([retained]), .success(rejected)); identity.configure([pair])
        check("filters.values", snapshots(resolve("İ X")), snapshots([retained, projected(x, 2, 1)]), &e.product)
        check("filters.repository_reads", repository.requests, reads, &e.product)
        check("filters.identity_guard_order", identity.requests, [unrelatedPair, pair, pair, pair, pair], &e.product)

        let exactI = annotation(2, "İ", foreign), exactX = annotation(3, "X", foreign)
        repository.configure(.success([]), .success([exactX, exactI])); identity.configure([pair])
        check("exact_match.values", snapshots(resolve("İ X")), snapshots([projected(exactI, 0, 1), projected(exactX, 2, 1)]), &e.product)
        check("exact_match.repository_reads", repository.requests, reads, &e.product)
        check("exact_match.identity_reads", identity.requests, [pair, pair], &e.product)

        repository.configure(.failure(.exact), .success([x])); identity.configure([pair])
        check("exact_read_error.values", snapshots(resolve("İ X")), snapshots([projected(x, 2, 1)]), &e.product)
        check("exact_read_error.repository_reads", repository.requests, reads, &e.product)

        var retainedLater = annotation(6, "retained later", destination)
        retainedLater.range = .init(location: 9, length: 2)
        repository.configure(.success([retainedLater, retained]), .failure(.book)); identity.configure([pair])
        check("book_read_error.original_sorted_values", snapshots(resolve("İ X")), snapshots([retained, retainedLater]), &e.product)
        check("book_read_error.repository_reads", repository.requests, reads, &e.product)

        let tieA = annotation(32, "x", foreign), tieB = annotation(31, "X", foreign)
        repository.configure(.success([]), .success([tieA, tieB])); identity.configure([pair])
        check("tied_ranges.values_and_id_order", snapshots(resolve("İ X")), snapshots([projected(tieB, 2, 1), projected(tieA, 2, 1)]), &e.product)
        check("tied_ranges.repository_reads", repository.requests, reads, &e.product)

        let first = annotation(40, "X", foreign)
        repository.configure(.success([]), .success([first])); identity.configure([pair])
        let firstResult = resolve("İx x")
        check("first_normalized_match.values", snapshots(firstResult), snapshots([projected(first, 1, 1)]), &e.product)
        let selected = firstResult.first.map { observed($0.range, "İx x") }
        check("first_normalized_match.original_excerpt", selected,
              Optional(RangeObservation(location: 1, length: 1, selectedUTF16: [120], valid: true)), &e.product)
        check("first_normalized_match.repository_reads", repository.requests, reads, &e.product)

        AnnotationRepository.shared.configure(.success([]), .success([x])); identity.configure([pair])
        let defaultResult = CrossBackendAnnotationResolver.annotations(forBookID: 41, contentID: 9,
            text: "İ X", locator: destination)
        check("default_repository.values", snapshots(defaultResult), snapshots([projected(x, 2, 1)]), &e.product)
        check("default_repository.reads", AnnotationRepository.shared.requests, reads, &e.product)

        print(encoded(e))
        if e.qualification.contains(where: { !$0.passed }) { exit(2) }
        if e.product.contains(where: { !$0.passed }) { exit(1) }
    }
}
'''


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def swift_string(value):
    if value is None:
        return "nil"
    result = '"'
    for c in value:
        if c == '"': result += '\\"'
        elif c == "\\": result += "\\\\"
        elif c == "\n": result += "\\n"
        elif c == "\r": result += "\\r"
        elif c == "\t": result += "\\t"
        elif 32 <= ord(c) < 127: result += c
        else: result += "\\u{" + format(ord(c), "x") + "}"
    return result + '"'


def generated_driver():
    rows = []
    for name, needle, source, location, length, excerpt in RANGES:
        loc = "NSNotFound" if location is None else str(location)
        rows.append("        rangeCase(" + ", ".join([swift_string(name), swift_string(needle),
                    swift_string(source), loc, str(length), swift_string(excerpt), "&e"]) + ")")
    return DRIVER.replace("        // __LITERAL_RANGE_CASES__", "\n".join(rows))


def run_recorded(kind, command, out, prefix, timeout):
    started = time.monotonic()
    code, stdout, stderr, expired, launch_error = None, b"", b"", False, None
    try:
        result = subprocess.run(command, capture_output=True, timeout=timeout)
        code, stdout, stderr = result.returncode, result.stdout, result.stderr
    except subprocess.TimeoutExpired as error:
        expired = True
        stdout, stderr = error.stdout or b"", error.stderr or b""
    except OSError as error:
        launch_error = repr(error)
    if isinstance(stdout, str): stdout = stdout.encode()
    if isinstance(stderr, str): stderr = stderr.encode()
    (out / (prefix + ".stdout")).write_bytes(stdout)
    (out / (prefix + ".stderr")).write_bytes(stderr)
    return {"kind": kind, "argv": command, "exit": code,
            "seconds": time.monotonic() - started, "timeout": expired,
            "timeout_seconds": timeout, "launch_error": launch_error,
            "stdout_bytes": len(stdout), "stderr_bytes": len(stderr),
            "stdout_sha256": sha(stdout), "stderr_sha256": sha(stderr)}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--source-ref", required=True)
    parser.add_argument("--swiftc")
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    if not args.prepare_only and not args.swiftc:
        parser.error("--swiftc is required for execution")
    root, out = pathlib.Path(args.repo), pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=False)
    started = datetime.datetime.now(datetime.timezone.utc).isoformat()
    manifest = {"schema": "otz-annotation-normalized-range-inputs/1", "source_ref": args.source_ref,
                "inputs": [], "generated": [], "compiler_inputs": [],
                "whole_originals": COMPILED, "read_only_references": REFERENCES,
                "qualification": "Three whole original files. No product instrumentation/extraction/substitution. Memory read/equivalence inputs; fail-fast unused title metadata; no DB/UI/App/SDK execution."}
    errors, commands, cases = [], [], None
    compile_exit = runtime_exit = None
    try:
        for path in COMPILED + REFERENCES:
            data = (root / path).read_bytes()
            target = out / "inputs" / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            manifest["inputs"].append({"path": path, "origin": str(root / path),
                "bytes": len(data), "sha256": sha(data), "blob": git_blob(data),
                "role": "whole-original-compiled" if path in COMPILED else "source-reference-only"})
        data = pathlib.Path(__file__).read_bytes()
        target = out / "inputs" / RUNNER
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        manifest["inputs"].append({"path": RUNNER, "origin": str(pathlib.Path(__file__)),
            "bytes": len(data), "sha256": sha(data), "blob": git_blob(data), "role": "frozen-runner"})
        for name, content in [("MemoryReadPorts.swift", PORTS), ("Controls.swift", generated_driver())]:
            data = content.encode()
            (out / name).write_bytes(data)
            manifest["generated"].append({"path": name, "bytes": len(data), "sha256": sha(data), "blob": git_blob(data)})
        inputs = [str(out / "inputs" / path) for path in COMPILED] + [str(out / "MemoryReadPorts.swift"), str(out / "Controls.swift")]
        manifest["compiler_inputs"] = inputs
        (out / "EXPECTED-INVENTORY.json").write_text(json.dumps({"product": PRODUCT_NAMES, "qualification": SETUP_NAMES}, ensure_ascii=False, indent=2) + "\n")
        if not args.prepare_only:
            version = run_recorded("compiler-version", [args.swiftc, "--version"], out, "compiler-version", 20)
            commands.append(version)
            (out / "compiler-version.txt").write_bytes((out / "compiler-version.stdout").read_bytes() + (out / "compiler-version.stderr").read_bytes())
            if version["exit"] != 0:
                raise RuntimeError("Compiler version command failed")
            command = [args.swiftc, "-j", "1", "-parse-as-library", "-swift-version", "6",
                       "-module-name", "AnnotationNormalizedRangeControls", "-module-cache-path", str(out / "module-cache"),
                       *inputs, "-o", str(out / "controls")]
            result = run_recorded("compile", command, out, "compile", 90)
            compile_exit = result["exit"]
            commands.append(result)
            if compile_exit == 0:
                command = [str(out / "controls")]
                result = run_recorded("runtime", command, out, "runtime", 20)
                runtime_exit = result["exit"]
                commands.append(result)
                if result["timeout"] or result["launch_error"]:
                    errors.append("Runtime timeout/launch failure; partial diagnostics retained")
                try:
                    cases = json.loads((out / "runtime.stdout").read_bytes())
                    (out / "CASES.json").write_text(json.dumps(cases, ensure_ascii=False, indent=2) + "\n")
                    for key, expected in [("product", PRODUCT_NAMES), ("qualification", SETUP_NAMES)]:
                        rows = cases[key]
                        if [r["name"] for r in rows] != expected or len(set(expected)) != len(expected):
                            errors.append("Actual " + key + " inventory mismatch")
                        if any(type(r.get("passed")) is not bool for r in rows):
                            errors.append("Invalid " + key + " check result")
                    failed = any(not r["passed"] for r in cases["product"])
                    setup_failed = any(not r["passed"] for r in cases["qualification"])
                    expected_exit = 2 if setup_failed else 1 if failed else 0
                    if runtime_exit != expected_exit:
                        errors.append("Runtime exit does not match actual check verdicts")
                except Exception as e:
                    errors.append("Missing/invalid runtime evidence: " + repr(e))
            else:
                errors.append("Original component did not compile; no product RED is qualified")
    except Exception as e:
        errors.append(repr(e))
    unchanged = all(pathlib.Path(row["origin"]).is_file() and sha(pathlib.Path(row["origin"]).read_bytes()) == row["sha256"] for row in manifest["inputs"])
    if not unchanged:
        errors.append("Input bytes changed during preparation/execution")
    count = lambda key, verdict: sum(r["passed"] is verdict for r in (cases or {}).get(key, []))
    qualified = (not errors and compile_exit == 0 and cases is not None
                 and count("qualification", False) == 0)
    strict_exit = 0 if args.prepare_only and not errors else (0 if qualified and runtime_exit == 0 else 1)
    result = {"schema": "otz-annotation-normalized-range-result/1", "started_at": started,
              "finished_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "host": platform.node(), "platform": platform.platform(), "prepare_only": args.prepare_only,
              "compile_exit": compile_exit, "runtime_exit": runtime_exit, "strict_wrapper_exit": strict_exit,
              "qualified": qualified, "product_pass": count("product", True), "product_fail": count("product", False),
              "qualification_pass": count("qualification", True), "qualification_fail": count("qualification", False),
              "product_expected": len(PRODUCT_NAMES), "qualification_expected": len(SETUP_NAMES),
              "inputs_unchanged": unchanged, "setup_errors": errors,
              "boundaries": manifest["qualification"]}
    for name, value in [("INPUTS.json", manifest), ("COMMANDS.json", commands), ("RESULT.json", result)]:
        (out / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(result, ensure_ascii=False))
    return strict_exit


if __name__ == "__main__":
    raise SystemExit(main())
