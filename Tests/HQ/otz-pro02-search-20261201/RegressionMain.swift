import Foundation

@main
struct SearchSnippetRegression {
    struct Check: Codable {
        let name: String
        let passed: Bool
        let detail: String
    }

    @MainActor static func main() async {
        let resolver = SearchHitResolver.shared
        let boundary = LibraryDataManager.shared.boundary
        var checks: [Check] = []
        func check(_ name: String, _ passed: Bool, _ detail: String = "") {
            checks.append(Check(name: name, passed: passed, detail: detail))
        }
        func item(archive: String = "Otzaria", backend: BackendID = .otzaria,
                  work: String = "work", reference: String = "1", version: String? = "original",
                  language: String? = "he", hit: String? = "provider-hit") -> SearchResultItem {
            SearchResultItem(archive: archive, tableName: "B1", bookId: 1,
                bookTitle: "ספר", page: 1, part: 1,
                backendLocator: TextLocator(backend: backend, workKey: work, position: .canonicalRef(reference)),
                versionTitle: version, resultLanguage: language, backendHitID: hit)
        }
        func cached(_ value: SearchResultItem, _ terms: [String], _ mode: SearchMode = .phrase,
                    _ distance: Int = 10) -> NSAttributedString? {
            #if CANDIDATE
            return resolver.cachedSnippet(for: value, keywords: terms, mode: mode, nearDistance: distance)
            #else
            return resolver.cachedSnippet(for: value)
            #endif
        }
        func resolve(_ value: SearchResultItem, _ terms: [String], _ mode: SearchMode = .phrase,
                     _ distance: Int = 10) async -> String? {
            await resolver.resolveSnippet(for: value, keywords: terms, mode: mode, nearDistance: distance)?.string
        }
        func reset(_ value: String? = "body") async {
            resolver.clearCache()
            await boundary.reset(value)
        }
        func bytes(_ value: String?) -> Data? { value.map { Data($0.utf8) } }

        await reset()
        let first = await resolve(item(), ["א"])
        let repeated = await resolve(item(), ["א"])
        let repeatFetches = await boundary.fetchCount
        check("identical_request_reuses_original_cache", first != nil && bytes(first) == bytes(repeated) && repeatFetches == 1)

        await reset()
        let keywordA = await resolve(item(), ["alpha"])
        let keywordB = await resolve(item(), ["beta"])
        check("same_result_new_keywords_gets_new_snippet", keywordA != nil && keywordB?.contains("beta") == true && bytes(keywordA) != bytes(keywordB))

        await reset()
        let phrase = await resolve(item(), ["alpha"], .phrase)
        let near = await resolve(item(), ["alpha"], .near)
        check("same_result_new_mode_gets_new_snippet", phrase?.hasPrefix("around:") == true && near?.hasPrefix("near[10]:") == true)

        await reset()
        _ = await resolve(item(), ["alpha"], .near, 2)
        let distance = await resolve(item(), ["alpha"], .near, 9)
        check("same_result_new_distance_gets_new_snippet", distance?.hasPrefix("near[9]:") == true)

        await reset("first-language")
        _ = await resolve(item(language: "he"), ["alpha"])
        await boundary.setBody("second-language")
        let language = await resolve(item(language: "en"), ["alpha"])
        check("provider_hit_language_is_part_of_identity", language?.contains("second-language") == true)

        await reset("first-source")
        _ = await resolve(item(backend: .sefaria), ["alpha"])
        await boundary.setBody("second-source")
        let provider = await resolve(item(backend: .sefariaEmbedded), ["alpha"])
        check("provider_hit_backend_is_part_of_identity", provider?.contains("second-source") == true)

        await reset("nil-version")
        _ = await resolve(item(version: nil), ["alpha"])
        await boundary.setBody("empty-version")
        let optionalVersion = await resolve(item(version: ""), ["alpha"])
        check("nil_and_empty_version_do_not_alias", optionalVersion?.contains("empty-version") == true)

        await reset("first-reference")
        _ = await resolve(item(work: "a|ref:b", reference: "c"), ["alpha"])
        await boundary.setBody("second-reference")
        let locator = await resolve(item(work: "a", reference: "b|ref:c"), ["alpha"])
        check("locator_fields_do_not_alias_via_delimiters", locator?.contains("second-reference") == true)

        await reset("composed")
        _ = await resolve(item(work: "\u{00E9}"), ["alpha"])
        await boundary.setBody("decomposed")
        let unicode = await resolve(item(work: "e\u{0301}"), ["alpha"])
        check("locator_identity_preserves_exact_unicode_bytes", unicode?.contains("decomposed") == true)

        await reset()
        _ = await resolve(item(), ["a|b", "c"])
        let keywordShape = await resolve(item(), ["a", "b|c"])
        check("keyword_array_boundaries_do_not_alias", keywordShape?.contains("[\"a\",\"b|c\"]") == true)

        await reset("old")
        await boundary.holdNextFetch()
        let old = Task { @MainActor in await resolve(item(), ["alpha"]) }
        await boundary.waitUntilHeld()
        resolver.clearCache()
        await boundary.setBody("fresh")
        let fresh = await resolve(item(), ["alpha"])
        await boundary.releaseHeld()
        let oldResult = await old.value
        let currentCached = cached(item(), ["alpha"])?.string
        check("clear_cache_rejects_late_old_publication", oldResult == nil && fresh?.contains("fresh") == true && bytes(currentCached) == bytes(fresh),
              "old=\(oldResult ?? "nil"); cached=\(currentCached ?? "nil")")

        await reset("cancelled")
        await boundary.holdNextFetch()
        let cancelled = Task { @MainActor in await resolve(item(), ["alpha"]) }
        await boundary.waitUntilHeld()
        cancelled.cancel()
        await boundary.releaseHeld()
        let cancelledResult = await cancelled.value
        let cancellation = await boundary.cancellationObserved
        check("parent_cancellation_reaches_fetch_and_prevents_cache_write",
              cancelledResult == nil && cached(item(), ["alpha"]) == nil && cancellation == [true],
              "childCancellation=\(cancellation); result=\(cancelledResult ?? "nil")")

        await reset("warm")
        let warm = await resolve(item(), ["alpha"])
        let barrier = StartBarrier()
        let preCancelled = Task { @MainActor in
            await barrier.enter()
            return await resolve(item(), ["alpha"])
        }
        await barrier.waitUntilEntered()
        preCancelled.cancel()
        await barrier.release()
        let rejectedWarm = await preCancelled.value
        check("already_cancelled_request_cannot_publish_cache_hit", rejectedWarm == nil && bytes(cached(item(), ["alpha"])?.string) == bytes(warm))

        await reset(nil)
        let missing = await resolve(item(), ["alpha"])
        await boundary.setBody("retry")
        let retried = await resolve(item(), ["alpha"])
        check("missing_content_does_not_poison_retry", missing == nil && retried?.contains("retry") == true)

        #if CANDIDATE
        let originalIdentity = resolver.requestID(for: item(), keywords: ["alpha"], mode: .phrase, nearDistance: 10)
        resolver.clearCache()
        let resetIdentity = resolver.requestID(for: item(), keywords: ["alpha"], mode: .phrase, nearDistance: 10)
        check("row_request_identity_changes_on_cache_reset", originalIdentity != resetIdentity)
        #endif

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(data: try! encoder.encode(checks), encoding: .utf8)!)
        let passed = checks.filter(\.passed).count
        print("SUMMARY passed=\(passed) failed=\(checks.count - passed) total=\(checks.count)")
        if passed != checks.count { exit(1) }
    }
}
