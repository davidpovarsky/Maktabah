import Foundation
import Darwin

struct CaseResults {
    var rows: [[String: Any]] = []
    mutating func check(_ name: String, _ condition: Bool, _ detail: String = "") {
        rows.append(["name": name, "passed": condition, "detail": detail])
    }
}

@main
struct SearchResultIdentityChecks {
    static func hit(_ locator: TextLocator? = nil, language: String? = nil,
                    version: String? = nil, backendID: String? = nil,
                    page: Int = 7, part: Int = 1, snippet: String? = nil) -> SearchResultItem {
        SearchResultItem(
            archive: locator == nil ? "Legacy" : "Sefaria", tableName: "Book42",
            bookId: 42, bookTitle: "בראשית", page: page, part: part,
            attributedText: snippet.map(NSAttributedString.init(string:)),
            backendLocator: locator, versionTitle: version,
            resultLanguage: language, backendHitID: backendID)
    }

    static func main() throws {
        var results = CaseResults()
        let locator = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:1"))
        let hebrew = hit(locator, language: "he", version: "Shared edition")
        let english = hit(locator, language: "en", version: "Shared edition")
        results.check("language_variants_have_distinct_public_ids", hebrew.id != english.id,
                      "he=\(hebrew.id); en=\(english.id)")
        results.check("public_unique_and_hash_identity_agree",
                      hebrew.id == hebrew.stableID && hebrew.id == hebrew.uniqueId
                      && english.id == english.stableID)
        results.check("existing_language_hash_identity_is_preserved",
                      hebrew != english && Set([hebrew, english]).count == 2)
        results.check("edition_identity_remains_distinct",
                      hebrew.id != hit(locator, language: "he", version: "Another edition").id)
        let otherWork = TextLocator(backend: .sefaria, workKey: "Exodus", position: .canonicalRef("Genesis 1:1"))
        let otherPosition = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:2"))
        let otherBackend = TextLocator(backend: .sefariaEmbedded, workKey: "Genesis", position: .canonicalRef("Genesis 1:1"))
        results.check("exact_source_components_remain_distinct",
                      Set([hebrew, hit(otherWork, language: "he", version: "Shared edition"),
                           hit(otherPosition, language: "he", version: "Shared edition"),
                           hit(otherBackend, language: "he", version: "Shared edition")].map(\.id)).count == 4)

        let explicit = hit(locator, language: "he", version: "A", backendID: "provider:original:7")
        let repeated = hit(otherWork, language: "en", version: "B", backendID: "provider:original:7")
        results.check("authoritative_backend_id_is_unchanged",
                      explicit.id == "provider:original:7" && explicit.id == explicit.stableID
                      && explicit == repeated && Set([explicit, repeated]).count == 1)
        results.check("different_authoritative_ids_remain_distinct",
                      explicit.id != hit(locator, backendID: "provider:original:8").id)

        let legacyData = Data(#"{"archive":"Legacy","tableName":"Book42","bookId":42,"bookTitle":"בראשית","page":7,"part":1}"#.utf8)
        let legacy = try JSONDecoder().decode(SearchResultItem.self, from: legacyData)
        results.check("old_payload_decodes_without_new_keys",
                      legacy.backendLocator == nil && legacy.backendHitID == nil
                      && legacy.versionTitle == nil && legacy.resultLanguage == nil
                      && legacy.stableID == "legacy:Legacy:Book42:42:1:7||")
        results.check("legacy_page_and_part_identity_remain_distinct",
                      Set([legacy, hit(page: 8), hit(part: 2)].map(\.id)).count == 3)

        let encoded = try JSONEncoder().encode([hebrew, english])
        let decoded = try JSONDecoder().decode([SearchResultItem].self, from: encoded)
        results.check("language_ids_survive_actual_codable_roundtrip",
                      decoded == [hebrew, english] && Set(decoded.map(\.id)).count == 2)
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as! [String: Any]
        results.check("public_ids_do_not_change_persisted_schema",
                      Set(object.keys) == ["archive", "tableName", "bookId", "bookTitle", "page", "part"])
        let hydrated = hit(locator, language: "he", version: "Shared edition", snippet: "בְּרֵאשִׁית — In the beginning")
        results.check("snippet_hydration_retains_same_result_identity",
                      hydrated.id == hebrew.id && hydrated == hebrew
                      && hydrated.stableID == hebrew.stableID)

        var pages: [[SearchResultItem]] = [[], [], []]
        for index in 0..<125 {
            let source = TextLocator(backend: .sefaria, workKey: "Genesis",
                position: .canonicalRef("Genesis 1:\(index / 2 + 1)"))
            pages[index / 50].append(hit(source, language: index.isMultiple(of: 2) ? "he" : "en",
                                        version: "Shared edition"))
        }
        let accumulated = pages.flatMap { $0 }
        results.check("125_model_hits_keep_unique_public_ids_across_pages",
                      pages.map(\.count) == [50, 50, 25] && Set(accumulated.map(\.id)).count == 125
                      && Set(accumulated).count == 125,
                      "public_ids=\(Set(accumulated.map(\.id)).count); stable_values=\(Set(accumulated).count)")
        let failed = results.rows.filter { ($0["passed"] as? Bool) != true }.count
        let payload: [String: Any] = [
            "scope": "ACTUAL_ORIGINAL_MODEL_COMPONENT_ONLY",
            "cases": results.rows, "passed": results.rows.count - failed, "failed": failed,
            "app_or_grouped_ui_acceptance": false, "engine_pagination_acceptance": false
        ]
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys, .prettyPrinted])
        print(String(decoding: data, as: UTF8.self))
        exit(failed == 0 ? 0 : 1)
    }
}
