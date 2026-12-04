import CryptoKit
import Foundation
import Darwin

/// Runs the four complete original production files. No catalog, projection,
/// hash, Foundation, CryptoKit, renderer, or identity implementation is replaced.
@main enum SpotlightCatalogIdentityAcceptance {
    struct Failure: Error, CustomStringConvertible { let description: String }
    struct Check: Codable { let name: String; let status: String; let detail: String? }
    static func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw Failure(description: message) }
    }
    static func bytes(_ value: String) -> Data { Data(value.utf8) }
    static func work(_ key: String, backend: BackendID = .sefaria, title: String = "Same title",
                     position: TextPosition = .canonicalRef("section:1")) -> LibraryCatalogNode {
        let locator = TextLocator(backend: backend, workKey: key, position: position)
        let value = LibraryWork(locator: locator, title: title, heTitle: nil,
                                categories: [], description: "<b>Original</b> &amp; source")
        return .init(id: "occurrence:" + key, kind: .work, title: title, heTitle: nil,
                     work: value, children: [])
    }
    static func category(_ key: String, title: String = "Same category",
                         children: [LibraryCatalogNode] = []) -> LibraryCatalogNode {
        .init(id: key, kind: .category, title: title, heTitle: nil, work: nil, children: children)
    }
    static func project(_ roots: [LibraryCatalogNode], backend: BackendID = .sefaria) throws -> SpotlightCatalogSnapshot {
        try SpotlightCatalogProjection.make(backend: backend, roots: roots, localeIdentifier: "en")
    }
    static func decodeFields(kind: String = "work", backend: String = "sefaria",
                             key: String?, path: [String] = []) throws -> SpotlightLibraryIdentity {
        var fields: [String: Any] = ["kind": kind, "backend": backend, "categoryIDs": path]
        fields["workKey"] = key.map { $0 as Any } ?? NSNull()
        return try JSONDecoder().decode(SpotlightLibraryIdentity.self,
                                        from: JSONSerialization.data(withJSONObject: fields))
    }
    static func main() throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        var checks: [Check] = []
        func check(_ name: String, _ body: () throws -> Void) {
            do { try body(); checks.append(.init(name: name, status: "PASS", detail: nil)) }
            catch { checks.append(.init(name: name, status: "FAIL", detail: String(describing: error))) }
        }

        check("Unicode fixture and existing encoded system IDs remain byte distinct") {
            try require(composed == decomposed && bytes(composed) != bytes(decomposed), "fixture does not exercise canonical equivalence")
            let a = SpotlightLibraryIdentity.work(work(composed).work!.locator)
            let b = SpotlightLibraryIdentity.work(work(decomposed).work!.locator)
            try require(a.searchableIdentifier != b.searchableIdentifier, "wire IDs collapsed")
            for identity in [a, b, .category(backend: .sefaria, path: [composed]),
                             .category(backend: .sefaria, path: [decomposed])] {
                guard let decoded = SpotlightLibraryIdentity(searchableIdentifier: identity.searchableIdentifier)
                else { throw Failure(description: "original system ID did not decode") }
                try require(decoded.workKey.map(bytes) == identity.workKey.map(bytes), "work key changed on decode")
                try require(decoded.categoryIDs.map(bytes) == identity.categoryIDs.map(bytes), "category path changed on decode")
                try require(decoded == identity && Set([decoded, identity]).count == 1, "same-byte equality/hash mismatch")
            }
        }
        for backend in BackendID.allCases {
            check("original \(backend.rawValue) projection retains both opaque work IDs") {
                let result = try project([work(composed, backend: backend), work(decomposed, backend: backend)], backend: backend)
                try require(result.items.count == 2, "original projection dropped a work: \(result.items.count) of 2")
                try require(Set(result.items.compactMap { $0.identity.workKey.map(bytes) }) == Set([bytes(composed), bytes(decomposed)]),
                            "projected work bytes were merged")
                try require(Set(result.items.map(\.id)).count == 2, "projected system IDs were merged")
            }
        }
        check("original category projection retains equivalent-spelling paths with identical metadata") {
            let result = try project([category(composed), category(decomposed)])
            try require(result.items.count == 2, "original projection dropped a category: \(result.items.count) of 2")
            try require(Set(result.items.map { $0.identity.categoryIDs.map(bytes) }) ==
                        Set([[bytes(composed)], [bytes(decomposed)]]), "projected category path bytes were merged")
        }
        check("distinct category IDs with different metadata do not reject the complete snapshot") {
            let result = try project([category(composed, title: "First"), category(decomposed, title: "Second")])
            try require(result.items.count == 2, "distinct categories were not retained")
            try require(Set(result.items.map(\.title)) == Set(["First", "Second"]), "category metadata crossed identities")
        }
        check("original category preview counts and retains both opaque work children") {
            let result = try project([category("parent", children: [work(composed), work(decomposed)])])
            guard let parent = result.items.first(where: { $0.identity.kind == .category }) else {
                throw Failure(description: "parent missing")
            }
            try require(parent.childCount == 2 && parent.children.count == 2,
                        "original preview merged distinct work children: count=\(parent.childCount), preview=\(parent.children.count)")
            try require(Set(parent.children.map(\.id)).count == 2, "child system IDs collapsed")
            try require(result.items.filter { $0.identity.kind == .work }.count == 2, "work rows lost")
        }
        check("original nested category preview retains byte-distinct sibling paths") {
            let result = try project([category("parent", children: [category(composed), category(decomposed)])])
            guard let parent = result.items.first(where: { $0.identity.categoryIDs == ["parent"] }) else {
                throw Failure(description: "parent missing")
            }
            try require(parent.childCount == 2 && parent.children.count == 2, "category children were merged")
            try require(result.items.count == 3, "nested category projection lost a row")
        }
        check("same-byte work repeated across categories still deduplicates and combines paths") {
            let original = work("same-work", title: "Original")
            let result = try project([category("A", title: "Alpha", children: [original]),
                                      category("B", title: "Beta", children: [original])])
            let works = result.items.filter { $0.identity.kind == .work }
            try require(result.items.count == 3 && works.count == 1, "same work gained duplicate rows")
            try require(Set(works[0].categoryTitles) == Set([["Alpha"], ["Beta"]]), "repeated work lost discovery paths")
            try require(works[0].summary == "Original & source", "original plain-text rendering changed")
        }
        check("same-byte work repeated in one preview still has one child and one row") {
            let original = work("same-work")
            let result = try project([category("parent", children: [original, original])])
            guard let parent = result.items.first(where: { $0.identity.kind == .category }) else {
                throw Failure(description: "parent missing")
            }
            try require(parent.childCount == 1 && parent.children.count == 1 && result.items.count == 2,
                        "exact duplicate work was not deduplicated")
        }
        check("same-byte category path with identical contents still deduplicates") {
            let original = category("parent", children: [work("same-work")])
            let result = try project([original, original])
            try require(result.items.count == 2, "identical category or work gained a duplicate row")
        }
        check("same-byte category path with conflicting metadata remains rejected") {
            do {
                _ = try project([category("same", title: "First"), category("same", title: "Second")])
                throw Failure(description: "conflicting same identity was accepted")
            } catch SpotlightLibraryError.invalidIdentity { }
        }
        check("identity keeps backend and kind isolation while ignoring reading position") {
            let first = SpotlightLibraryIdentity.work(work("same", position: .canonicalRef("section:1")).work!.locator)
            let moved = SpotlightLibraryIdentity.work(work("same", position: .legacyLine(9)).work!.locator)
            try require(first == moved && Set([first, moved]).count == 1, "reading position altered work identity")
            let providers = BackendID.allCases.map { SpotlightLibraryIdentity.work(work("same", backend: $0).work!.locator) }
            try require(Set(providers).count == 3, "different providers merged")
            try require(Set([first, .category(backend: .sefaria, path: ["same"])]).count == 2, "work and category merged")
        }
        check("exact category component boundaries and order remain part of identity") {
            let paths = [["a", "bc"], ["ab", "c"], ["bc", "a"], ["a/bc"], ["a", "b", "c"]]
            let values = paths.map { SpotlightLibraryIdentity.category(backend: .sefaria, path: $0) }
            try require(Set(values).count == paths.count, "path boundaries/order were flattened")
            for value in values {
                let decoded = try JSONDecoder().decode(SpotlightLibraryIdentity.self, from: JSONEncoder().encode(value))
                try require(decoded == value && Set([decoded, value]).count == 1, "Codable equality/hash mismatch")
            }
        }
        check("all Codable fields including absent and present work keys participate in equality and hashing") {
            let keys: [String?] = [nil, "", composed, decomposed]
            var values: [SpotlightLibraryIdentity] = []
            for kind in ["work", "category"] {
                for backend in BackendID.allCases {
                    for key in keys {
                        for path in [[], [composed], [decomposed], ["a", "bc"], ["ab", "c"]] {
                            values.append(try decodeFields(kind: kind, backend: backend.rawValue, key: key, path: path))
                        }
                    }
                }
            }
            try require(Set(values).count == values.count, "distinct raw Codable fields collapsed: \(Set(values).count) of \(values.count)")
            for value in values {
                let copy = try JSONDecoder().decode(SpotlightLibraryIdentity.self, from: JSONEncoder().encode(value))
                try require(value == copy && value.hashValue == copy.hashValue, "equal raw field values have inconsistent hash")
            }
        }
        check("unchanged wire encoding and malformed identity rejection") {
            let value = SpotlightLibraryIdentity.work(work("book:1", backend: .otzaria).work!.locator)
            let expectedJSON = #"{"backend":"otzaria","categoryIDs":[],"kind":"work","workKey":"book:1"}"#
            let expected = "maktabah.library.v1." + Data(expectedJSON.utf8).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
            try require(value.searchableIdentifier == expected, "version1 system ID bytes changed")
            for invalid in [try decodeFields(key: nil), try decodeFields(key: ""),
                            try decodeFields(kind: "category", key: nil),
                            try decodeFields(kind: "category", key: "unexpected", path: ["valid"]),
                            try decodeFields(kind: "category", key: nil, path: [""])] {
                try require(!invalid.isValid && SpotlightLibraryIdentity(searchableIdentifier: invalid.searchableIdentifier) == nil,
                            "existing malformed identity guard changed")
            }
        }

        let stable = try project([category("stable-category", title: "Stable", children: [work("stable-work", title: "Original")])])
        let stableRows = try stable.items.map { item in
            ["id": item.id, "payloadBase64": try item.encoded().base64EncodedString(), "sha256": try item.fingerprint()]
        }
        let failures = checks.filter { $0.status == "FAIL" }.count
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let checkData = try encoder.encode(checks)
        let report: [String: Any] = [
            "scope": "complete original Foundation/CryptoKit catalog projection; no OS indexing or app execution",
            "checks": try JSONSerialization.jsonObject(with: checkData),
            "passed": checks.count - failures, "failed": failures,
            "unchangedProjection": stableRows
        ]
        print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self))
        exit(failures == 0 ? 0 : 1)
    }
}
