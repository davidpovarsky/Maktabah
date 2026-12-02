#if !OTZARIA_SHARED_ZAYIT || (os(iOS) && OTZARIA_ORIGINAL_ZAYIT_AVAILABLE)
import Foundation

actor ZayitSearchRepository {
    private let engine = ZayitSearchEngineBridge()
    private(set) var configured = false

    func configure(paths: ZayitSearchDataPaths) throws {
        try engine.open(paths: paths)
        configured = true
    }

    /// Shared consumers enter only after Core acquired the original read lease.
    /// These synchronous actor methods cannot interleave open/query/close with
    /// another operation or retain native handles beyond the caller's lease.
    func validateReadOnly(paths: ZayitSearchDataPaths) throws {
        try Task.checkCancellation()
        defer { reset() }
        try configure(paths: paths)
        try Task.checkCancellation()
    }

    func searchReadOnly(paths: ZayitSearchDataPaths, query: String, near: UInt32,
                        offset: Int, limit: Int, filters: ZayitSearchFilters) throws -> ZayitSearchPage {
        try Task.checkCancellation()
        defer { reset() }
        try configure(paths: paths)
        try Task.checkCancellation()
        let page = try search(query: query, near: near, offset: offset, limit: limit, filters: filters)
        try Task.checkCancellation()
        return page
    }

    func reset() {
        engine.close()
        configured = false
    }

    func search(
        query: String,
        near: UInt32,
        offset: Int,
        limit: Int,
        filters: ZayitSearchFilters
    ) throws -> ZayitSearchPage {
        try engine.search(
            .init(query: query, near: near, limit: limit, offset: offset, filters: filters)
        )
    }
}

#endif
