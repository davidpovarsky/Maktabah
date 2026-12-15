import Foundation

private struct WindowCheckFailure: Error, CustomStringConvertible {
    let description: String
}
private struct WindowCheck: Codable {
    let name: String
    let passed: Bool
    let detail: String?
}

@main
struct LibraryTextSectionWindowAcceptance {
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else { throw WindowCheckFailure(description: message) }
    }

    static func locator(_ backend: BackendID, _ key: String, _ line: Int) -> TextLocator {
        .init(backend: backend, workKey: key, position: .legacyLine(line))
    }

    static func section(_ backend: BackendID = .otzaria, key: String = "book:1",
                        count: Int = 6, foreignKeyAt: Int? = nil,
                        foreignKey: String? = nil, foreignBackendAt: Int? = nil) -> LibraryTextSection {
        let segments: [LibraryTextSegment] = (0..<count).map { index in
            let segmentKey = index == foreignKeyAt ? foreignKey! : key
            let segmentBackend = index == foreignBackendAt ? BackendID.sefariaEmbedded : backend
            return .init(locator: locator(segmentBackend, segmentKey, index + 1), heRef: "מקור \(index + 1)",
                         primaryText: "שָׁלוֹם \(index + 1)", translation: "translation \(index + 1)")
        }
        return .init(locator: locator(backend, key, 0), displayRef: "Original source", heRef: "מקור",
                     segments: segments, previous: locator(backend, key, 0),
                     next: locator(backend, key, count + 1), versions: [], links: [], origin: .offline)
    }

    static func expectInvalidLocator(_ body: () throws -> LibraryTextSectionWindow) throws {
        do {
            _ = try body()
            throw WindowCheckFailure(description: "Foreign or missing source was accepted")
        } catch LibraryBackendError.invalidLocator {}
    }

    static func main() throws {
        var checks: [WindowCheck] = []
        func check(_ name: String, _ body: () throws -> Void) {
            do {
                try body()
                checks.append(.init(name: name, passed: true, detail: nil))
            } catch {
                checks.append(.init(name: name, passed: false, detail: String(describing: error)))
            }
        }

        // Source work keys are opaque identities. Swift String equality also
        // equates canonical Unicode variants, which is useful for readable refs
        // but must not join two independently supplied source work identities.
        let pairs = [
            ("latin", "caf\u{00e9}", "cafe\u{0301}"),
            ("hebrew", "ספר ש\u{05c1}\u{05b8}", "ספר ש\u{05b8}\u{05c1}")
        ]
        for (name, first, second) in pairs {
            check("\(name)/canonical-equivalence-control") {
                try require(first == second, "Fixture must remain canonically equivalent")
                try require(!first.utf8.elementsEqual(second.utf8), "Fixture must contain distinct UTF-8 bytes")
            }
            for backend in BackendID.allCases {
                let prefix = "\(backend.rawValue)/\(name)"
                check("\(prefix)/foreign-section") {
                    let original = section(backend, key: first)
                    try expectInvalidLocator {
                        try LibraryTextSectionWindow.make(section: original,
                            focus: locator(backend, second, 0), maximumSegments: 2)
                    }
                }
                check("\(prefix)/foreign-selected-segment") {
                    let original = section(backend, key: first, foreignKeyAt: 0, foreignKey: second)
                    try expectInvalidLocator {
                        try LibraryTextSectionWindow.make(section: original,
                            focus: locator(backend, first, 0), maximumSegments: 2)
                    }
                }
                check("\(prefix)/foreign-unselected-segment") {
                    let original = section(backend, key: first, count: 150, foreignKeyAt: 149, foreignKey: second)
                    try expectInvalidLocator {
                        try LibraryTextSectionWindow.make(section: original,
                            focus: locator(backend, first, 0), maximumSegments: 2)
                    }
                }
                for (variant, exactKey) in [("first", first), ("second", second)] {
                    check("\(prefix)/same-\(variant)-source") {
                        let original = section(backend, key: exactKey)
                        let window = try LibraryTextSectionWindow.make(section: original,
                            focus: locator(backend, exactKey, 4), maximumSegments: 2)
                        try require(window.segments == Array(original.segments[3..<5]), "Exact source content changed")
                        try require(window.sourceStartIndex == 3 && window.totalSegments == 6 && window.isTruncated,
                                    "Exact source position or count changed")
                        try require(window.segments.allSatisfy { $0.locator.workKey.utf8.elementsEqual(exactKey.utf8) },
                                    "Original source bytes changed")
                    }
                }
            }
        }

        let original = section(count: 240)
        check("original/root-window") {
            let result = try LibraryTextSectionWindow.make(section: original, focus: locator(.otzaria, "book:1", 0), maximumSegments: 12)
            try require(result.segments == Array(original.segments.prefix(12)) &&
                        result.totalSegments == 240 && result.sourceStartIndex == 0 && result.isTruncated,
                        "Root window changed")
        }
        check("original/focus-beyond-100") {
            let result = try LibraryTextSectionWindow.make(section: original, focus: locator(.otzaria, "book:1", 150), maximumSegments: 12)
            try require(result.segments == Array(original.segments[149..<161]) &&
                        result.sourceStartIndex == 149 && result.totalSegments == 240 && result.isTruncated,
                        "Far requested segment did not remain at the window start")
        }
        check("original/end-window") {
            let result = try LibraryTextSectionWindow.make(section: original, focus: locator(.otzaria, "book:1", 240), maximumSegments: 12)
            try require(result.segments == [original.segments[239]] && result.sourceStartIndex == 239 &&
                        result.totalSegments == 240 && result.isTruncated, "End window changed")
        }
        check("original/maximum-100") {
            let result = try LibraryTextSectionWindow.make(section: original, focus: locator(.otzaria, "book:1", 0), maximumSegments: 100)
            try require(result.segments == Array(original.segments.prefix(100)) && result.isTruncated, "Maximum bound changed")
        }
        check("original/complete-section") {
            let complete = section()
            let result = try LibraryTextSectionWindow.make(section: complete, focus: complete.locator, maximumSegments: 100)
            try require(result.segments == complete.segments && !result.isTruncated &&
                        result.totalSegments == complete.segments.count, "Complete source changed")
        }
        check("original/missing-focus") {
            try expectInvalidLocator {
                try LibraryTextSectionWindow.make(section: original, focus: locator(.otzaria, "book:1", 999), maximumSegments: 12)
            }
        }
        check("original/foreign-backend") {
            try expectInvalidLocator {
                try LibraryTextSectionWindow.make(section: original, focus: locator(.sefaria, "book:1", 0), maximumSegments: 12)
            }
        }
        check("original/foreign-segment-backend") {
            let mixed = section(count: 150, foreignBackendAt: 149)
            try expectInvalidLocator {
                try LibraryTextSectionWindow.make(section: mixed, focus: mixed.locator, maximumSegments: 12)
            }
        }
        check("original/empty-section") {
            let empty = section(count: 0)
            try expectInvalidLocator {
                try LibraryTextSectionWindow.make(section: empty, focus: empty.locator, maximumSegments: 12)
            }
        }
        check("original/invalid-limits") {
            for limit in [-1, 0, 101] {
                do {
                    _ = try LibraryTextSectionWindow.make(section: original, focus: original.locator, maximumSegments: limit)
                    throw WindowCheckFailure(description: "Invalid limit \(limit) accepted")
                } catch LibraryBackendError.invalidResponse {}
            }
        }

        // Only source work identity changes. Preserve canonical String matching
        // for Sefaria textual references, including the requested segment.
        for backend in [BackendID.sefaria, .sefariaEmbedded] {
            let root = TextLocator(backend: backend, workKey: "Sefaria original", position: .canonicalRef("caf\u{00e9} 1"))
            let normalizedRoot = TextLocator(backend: backend, workKey: root.workKey, position: .canonicalRef("cafe\u{0301} 1"))
            let exactSegment = TextLocator(backend: backend, workKey: root.workKey, position: .canonicalRef("caf\u{00e9} 1:1"))
            let normalizedSegment = TextLocator(backend: backend, workKey: root.workKey, position: .canonicalRef("cafe\u{0301} 1:1"))
            let native = LibraryTextSection(locator: root, displayRef: "Original ref", heRef: "מקור",
                segments: [.init(locator: exactSegment, heRef: "מקור", primaryText: "טֶקְסְט", translation: nil)],
                previous: nil, next: nil, versions: [], links: [], origin: .remote)
            for (name, focus) in [("root", normalizedRoot), ("segment", normalizedSegment)] {
                check("\(backend.rawValue)/canonical-reference-\(name)") {
                    let result = try LibraryTextSectionWindow.make(section: native, focus: focus, maximumSegments: 12)
                    try require(result.segments == native.segments && result.sourceStartIndex == 0 && !result.isTruncated,
                                "Original canonical reference semantics changed")
                }
            }
        }

        let failed = checks.filter { !$0.passed }.count
        let encoded = try JSONEncoder().encode(checks)
        let report: [String: Any] = [
            "scope": "Complete original section-window/models/display policy with actual Apple Foundation; no app or OS extension execution",
            "checks": try JSONSerialization.jsonObject(with: encoded),
            "passed": checks.count - failed, "failed": failed
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}
