# Cold catalog book scope — corrected original search authority

The original first draft is preserved in implementation01. Read-only verification of the genuine pinned Sefaria-Mobile2fd173a5 assets and @sefaria/search0.10.0 found that 3,282 of6,602 original books have different browsing and search paths. Both assets contain6,602 works; there are no missing or ambiguous original search paths in these exact assets. The original draft's browsing-TOC path projection was therefore rejected before any native acceptance.

The catalog adapter is restored byte-for-byte to frozen7e9. The existing coalesced LibraryDataManager.loadData remains solely responsible for preparing BooksData and original stable IDs. UUID, generation, backend, SearchViewModel identity and input-configuration fences guard the new pending action; changing input or canceling retires only this caller. It never cancels the shared original catalog task.

The complete selected set is resolved before the generic first or continuation request. Missing/mismatched/current-generation failures stop the request and clean the corresponding busy flag. Existing native scanning and the legacy Sefaria work-key fallback stay intact.

The downstream-owned Embedded adapter forwards scopeWorkKeys to the existing search.query bridge. That bridge resolves every requested original work key against the current original engine's search_toc before invoking its original execute_query. Nonempty scope takes precedence over stale supplied filters, so it cannot form an expanded union. Missing/ambiguous/malformed scope fails before any engine query. The actual original SearchState text aggregation field supplies filter_fields. Empty scope preserves the prior filters route. Query execution, source-hit evidence, processing, paging, cache, engine and SDK files remain original.

The bridge has no parallel search implementation, response fabrication, new catalog/engine cache or renamed identity. Its mapping is a request adapter over the real search hierarchy, as used by the original FilterNode aggKey contract. The original browsing catalog is not made dependent on search metadata.

Only this isolated Mac1 branch is changed. HQ11's frozen7e9/prepared2bf, bundle, Pod/SwiftPM/npm locks and shared SDK are untouched. A later app source must regenerate its matching original embedded bundle and rebind all changed source/provider trees through the unchanged acceptance gates.

Original read evidence is retained at GCP cold-book-original-filter-read01 and cold-book-original-filter-path-compare01. Original bridge SHA256 b3f67da13b056e83c61263fcb9c7d288d33788e34d9583dcf5c7cf46cb83e3c0; original search.js8e941e161ba8de168d2fcfa2c396f69657b5ffca7d6c591bee167cdce234d55e; search_toc6d90cc6d333333f8f6bd6aeda723a3b3fb8a2733d6b3b518baa808a86c058c05.

Current state: source-only review; no native/provider/UI/App acceptance. Next: focused actual-Mac controller ownership/cancellation controls, initial/page request failure cleanup, whole Embedded adapter through explicit runtime/RPC ports, and genuine original JS engine/filter metadata controls. The already accepted24 book-scope controls are not replayed.

## Initial refusal ownership
A direct original SearchViewModel starter can encounter an unresolved selected set while a prior page owner still exists. The new refusal now calls the existing original stopSearch before resetting pagination and publishing the error. This cancels the old page/search tasks, invalidates the existing ledger and clears both original busy flags. It avoids hand-written partial retirement. No original stopSearch implementation or assertion is changed.
